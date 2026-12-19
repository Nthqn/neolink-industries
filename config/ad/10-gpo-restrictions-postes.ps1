# NeoLink, GPO U_Restrictions_Postes (utilisateurs metier, hors Informatique)
# A lancer sur SRV-ADMIN, PowerShell en administrateur, compte adm0-nlallier.
# Liee aux OU de service (sauf Informatique) : la partie Utilisateur s'applique aux comptes,
# la partie Ordinateur (pages de Parametres) aux postes de ces services.

Import-Module GroupPolicy
$Base = "OU=NEOLINK,DC=neolink,DC=internal"
$Services = "Direction","Ressources Humaines","Comptabilite","Commerce","Bureau Etudes","Support Technique","Atelier"
$GPO = "U_Restrictions_Postes"

New-GPO -Name $GPO -Comment "Registre, invite de commandes et Panneau de configuration restreints pour les utilisateurs metier" | Out-Null

# 1 et 2. Registre et invite de commandes : a regler dans GPMC (options explicites, la valeur brute
# de DisableCMD est documentee de facon contradictoire selon les sources)
#   User Config > Policies > Admin Templates > System
#   - Prevent access to registry editing tools : Enabled, "Disable regedit from running silently?" = Yes
#   - Prevent access to the command prompt : Enabled, "Disable the command prompt script processing also?" = No

# 3. Panneau de configuration : seuls les elements listes sont affiches
Set-GPRegistryValue -Name $GPO -Key "HKCU\Software\Microsoft\Windows\CurrentVersion\Policies\Explorer" -ValueName RestrictCpl -Type DWord -Value 1
Set-GPRegistryValue -Name $GPO -Key "HKCU\Software\Microsoft\Windows\CurrentVersion\Policies\Explorer\RestrictCpl" -ValueName "1" -Type String -Value "Microsoft.DevicesAndPrinters"
Set-GPRegistryValue -Name $GPO -Key "HKCU\Software\Microsoft\Windows\CurrentVersion\Policies\Explorer\RestrictCpl" -ValueName "2" -Type String -Value "Microsoft.Sound"
Set-GPRegistryValue -Name $GPO -Key "HKCU\Software\Microsoft\Windows\CurrentVersion\Policies\Explorer\RestrictCpl" -ValueName "3" -Type String -Value "Microsoft.Mouse"

# 4. Application Parametres : seules ces pages restent visibles (partie Ordinateur)
Set-GPRegistryValue -Name $GPO -Key "HKLM\Software\Microsoft\Windows\CurrentVersion\Policies\Explorer" -ValueName SettingsPageVisibility -Type String -Value "showonly:display;sound;printers;mousetouchpad;defaultapps;notifications"

# 5. Liaisons
foreach ($s in $Services) { New-GPLink -Name $GPO -Target "OU=$s,$Base" | Out-Null; "Liee a OU=$s" }
