# NeoLink, GPO C_DC_Audit_Avance et C_Audit_Membres (Livrable 1)
# Cree les GPO, les lie et regle la taille du journal Securite.
# Les sous-categories d'audit avance se reglent ensuite dans GPMC (voir 06-audit.md).
# A lancer sur SRV-ADMIN, compte adm0-nlallier.

Import-Module GroupPolicy
$Domain = "DC=neolink,DC=internal"
$LogKey = "HKLM\SOFTWARE\Policies\Microsoft\Windows\EventLog\Security"

# DC : journal Securite 1 Go
$dc = New-GPO -Name "C_DC_Audit_Avance" -Comment "Audit avance des DC (Livrable 1)"
$dc.GpoStatus = "UserSettingsDisabled"
Set-GPRegistryValue -Name "C_DC_Audit_Avance" -Key $LogKey -ValueName MaxSize -Type DWord -Value 1048576 | Out-Null
New-GPLink -Name "C_DC_Audit_Avance" -Target "OU=Domain Controllers,$Domain" -LinkEnabled Yes | Out-Null

# Postes et serveurs membres : journal Securite 256 Mo
$m = New-GPO -Name "C_Audit_Membres" -Comment "Audit des postes et serveurs (Livrable 1)"
$m.GpoStatus = "UserSettingsDisabled"
Set-GPRegistryValue -Name "C_Audit_Membres" -Key $LogKey -ValueName MaxSize -Type DWord -Value 262144 | Out-Null
New-GPLink -Name "C_Audit_Membres" -Target "OU=NEOLINK,$Domain" -LinkEnabled Yes | Out-Null

"C_DC_Audit_Avance","C_Audit_Membres" | ForEach-Object { ([xml](Get-GPOReport -Name $_ -ReportType Xml)).GPO.LinksTo | Select-Object @{n='GPO';e={$_}}, SOMPath, Enabled }
