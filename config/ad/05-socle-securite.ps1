# NeoLink, GPO C_Socle_Securite [A] (Livrable 1)
# Pare-feu actif sur les 3 profils, LLMNR desactive, SMBv1 serveur desactive.
# Le compte Invite se regle a la main dans GPMC (parametre de securite, voir notes).
# A lancer sur SRV-ADMIN, compte adm0-nlallier.

Import-Module GroupPolicy
$Name = "C_Socle_Securite"
$Domain = "DC=neolink,DC=internal"

$gpo = New-GPO -Name $Name -Comment "Socle de securite, tous les ordinateurs (Livrable 1)"
$gpo.GpoStatus = "UserSettingsDisabled"

# Pare-feu Windows actif (Domaine, Prive, Public)
foreach ($p in "DomainProfile","PrivateProfile","PublicProfile") {
    Set-GPRegistryValue -Name $Name -Key "HKLM\SOFTWARE\Policies\Microsoft\WindowsFirewall\$p" -ValueName EnableFirewall -Type DWord -Value 1 | Out-Null
}

# LLMNR desactive
Set-GPRegistryValue -Name $Name -Key "HKLM\SOFTWARE\Policies\Microsoft\Windows NT\DNSClient" -ValueName EnableMulticast -Type DWord -Value 0 | Out-Null

# SMBv1 cote serveur desactive (deja absent par defaut sur Windows 11 et Server 2019+)
Set-GPRegistryValue -Name $Name -Key "HKLM\SYSTEM\CurrentControlSet\Services\LanmanServer\Parameters" -ValueName SMB1 -Type DWord -Value 0 | Out-Null

# Liaison a la racine du domaine, appliquee (Enforced)
New-GPLink -Name $Name -Target $Domain -LinkEnabled Yes -Enforced Yes | Out-Null

Get-GPRegistryValue -Name $Name -Key "HKLM\SOFTWARE\Policies\Microsoft\WindowsFirewall\DomainProfile"
(Get-GPInheritance -Target $Domain).GpoLinks | Select-Object DisplayName, Enabled, Enforced, Order
