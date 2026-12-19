# NeoLink, GPO C_Defender (postes de travail)
# A lancer sur SRV-ADMIN, PowerShell en administrateur, compte adm0-nlallier.
# Liee aux OU de service (partie Ordinateur, donc les postes). Les serveurs gardent
# Defender actif avec ses reglages par defaut (regles ASR et acces controle non adaptes aux roles serveur).
# Sources : Microsoft Learn, "Attack surface reduction rules reference" (GUID) et
# "Enable controlled folder access" / "Configure cloud protection" (cles de strategie).

Import-Module GroupPolicy
$Base = "OU=NEOLINK,DC=neolink,DC=internal"
$Services = "Direction","Ressources Humaines","Comptabilite","Commerce","Bureau Etudes","Support Technique","Atelier","Informatique"
$GPO = "C_Defender"
$WD  = "HKLM\SOFTWARE\Policies\Microsoft\Windows Defender"

New-GPO -Name $GPO -Comment "Defender : temps reel, cloud, PUA, regles ASR, acces controle aux dossiers, protection reseau" | Out-Null

# 1. Antivirus actif et non desactivable par l'utilisateur
Set-GPRegistryValue -Name $GPO -Key $WD -ValueName DisableAntiSpyware -Type DWord -Value 0
Set-GPRegistryValue -Name $GPO -Key "$WD\Real-Time Protection" -ValueName DisableRealtimeMonitoring -Type DWord -Value 0
Set-GPRegistryValue -Name $GPO -Key "$WD\Real-Time Protection" -ValueName DisableBehaviorMonitoring -Type DWord -Value 0
Set-GPRegistryValue -Name $GPO -Key "$WD\Real-Time Protection" -ValueName DisableIOAVProtection -Type DWord -Value 0
Set-GPRegistryValue -Name $GPO -Key "$WD\Real-Time Protection" -ValueName DisableScriptScanning -Type DWord -Value 0

# 2. Protection cloud (MAPS avance) et envoi automatique des echantillons surs
Set-GPRegistryValue -Name $GPO -Key "$WD\Spynet" -ValueName SpynetReporting -Type DWord -Value 2
Set-GPRegistryValue -Name $GPO -Key "$WD\Spynet" -ValueName SubmitSamplesConsent -Type DWord -Value 1

# 3. Applications potentiellement indesirables bloquees
Set-GPRegistryValue -Name $GPO -Key $WD -ValueName PUAProtection -Type DWord -Value 1

# 4. Protection reseau (blocage des domaines malveillants connus)
Set-GPRegistryValue -Name $GPO -Key "$WD\Windows Defender Exploit Guard\Network Protection" -ValueName EnableNetworkProtection -Type DWord -Value 1

# 5. Acces controle aux dossiers (anti-rancongiciel). 1 = bloquer, 2 = audit seulement
Set-GPRegistryValue -Name $GPO -Key "$WD\Windows Defender Exploit Guard\Controlled Folder Access" -ValueName EnableControlledFolderAccess -Type DWord -Value 1

# 6. Regles de reduction de la surface d'attaque (ASR). 1 = bloquer, 2 = audit
$ASR = "$WD\Windows Defender Exploit Guard\ASR"
Set-GPRegistryValue -Name $GPO -Key $ASR -ValueName ExploitGuard_ASR_Rules -Type DWord -Value 1
$Regles = [ordered]@{
  "56a863a9-875e-4185-98a7-b882c64b5ce5" = "1"  # Pilotes signes vulnerables
  "9e6c4e1f-7d60-472f-ba1a-a39ef669e4b2" = "1"  # Vol d'identifiants dans LSASS
  "e6db77e5-3df2-4cf1-b95a-636979351e5b" = "1"  # Persistance par abonnement WMI
  "d4f940ab-401b-4efc-aadc-ad5f3c50688a" = "1"  # Office cree des processus enfants
  "3b576869-a4ec-4529-8536-b80a7769e899" = "1"  # Office cree du contenu executable
  "75668c1f-73b5-4cf0-bb93-3ecf5cb7cc84" = "1"  # Office injecte du code
  "26190899-1602-49e8-8b27-eb1d0a1ce869" = "1"  # Outlook cree des processus enfants
  "92e97fa1-2edf-4476-bdd6-9dd0b4dddc7b" = "1"  # Appels Win32 depuis les macros
  "be9ba2d9-53ea-4cdc-84e5-9b1eeee46550" = "1"  # Executables recus par messagerie
  "5beb7efe-fd9a-4556-801d-275e5ffc04cc" = "1"  # Scripts obfusques
  "d3e037e1-3eb8-44c8-a917-57927947596d" = "1"  # JS/VBS lancant un executable telecharge
  "b2b3f03d-6a65-4f7b-a9c7-1c7ef74a9ba4" = "1"  # Executables non signes depuis une cle USB
  "c1db55ab-c21a-4637-bb3f-a12568109d35" = "1"  # Protection avancee anti-rancongiciel
  "33ddedf1-c6e0-47cb-833e-de6133960387" = "1"  # Redemarrage force en mode sans echec
  "01443614-cd74-433a-b99e-2ecdc07bfc25" = "2"  # Executables peu repandus : audit (trop de faux positifs)
  "d1e49aac-8f56-4280-b9ba-993a6d77406c" = "2"  # Processus crees par PsExec/WMI : audit (outils d'admin)
}
foreach ($g in $Regles.Keys) {
  Set-GPRegistryValue -Name $GPO -Key "$ASR\Rules" -ValueName $g -Type String -Value $Regles[$g] | Out-Null
}

# 7. Liaisons (partie Ordinateur : s'applique aux postes ranges sous chaque OU de service)
foreach ($s in $Services) { New-GPLink -Name $GPO -Target "OU=$s,$Base" | Out-Null; "Liee a OU=$s" }

Get-GPOReport -Name $GPO -ReportType Html -Path "$env:USERPROFILE\Desktop\C_Defender.html"
"Rapport : $env:USERPROFILE\Desktop\C_Defender.html"
