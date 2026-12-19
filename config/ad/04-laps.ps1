# NeoLink, Windows LAPS (GPO C_LAPS du Livrable 1)
# A lancer sur SRV-ADMIN, PowerShell en administrateur, compte adm0-nlallier.
# Update-LapsADSchema exige Schema Admins (voir procedure dans le message / notes).

Import-Module LAPS, ActiveDirectory, GroupPolicy
$Base = "OU=NEOLINK,DC=neolink,DC=internal"
$Services = "Direction","Ressources Humaines","Comptabilite","Commerce","Bureau Etudes","Support Technique","Atelier","Informatique"
$OUPostes  = $Services | ForEach-Object { "OU=Postes,OU=$_,$Base" }
$OUServeurs = "OU=Serveurs,$Base"
$OUT1 = "OU=Tier 1,$OUServeurs"

# 1. Schema (une seule fois pour la foret)
Update-LapsADSchema -Verbose

# 2. Les ordinateurs peuvent ecrire leur propre mot de passe (heritage sur toute l'OU NEOLINK)
Set-LapsADComputerSelfPermission -Identity $Base

# 3. Droits de lecture (Domain Admins les a deja)
$OUPostes | ForEach-Object { Set-LapsADReadPasswordPermission -Identity $_ -AllowedPrincipals "NEOLINK\GG_ADM_T2_Postes" }
Set-LapsADReadPasswordPermission -Identity $OUT1 -AllowedPrincipals "NEOLINK\GG_ADM_T1_Serveurs"

# 4. Controle : qui a l'extended right (doit etre SYSTEM et Domain Admins seulement)
Find-LapsADExtendedRights -Identity $Base

# 5. GPO C_LAPS (les reglages se font ensuite dans l'editeur GPMC)
$gpo = New-GPO -Name "C_LAPS" -Comment "Windows LAPS, mot de passe admin local unique (Livrable 1)"
$gpo.GpoStatus = "UserSettingsDisabled"
($OUPostes + $OUServeurs) | ForEach-Object { New-GPLink -Name "C_LAPS" -Target $_ -LinkEnabled Yes | Out-Null }
(Get-GPOReport -Name "C_LAPS" -ReportType Xml | ForEach-Object { ([xml]$_).GPO.LinksTo }) | Select-Object SOMPath, Enabled
