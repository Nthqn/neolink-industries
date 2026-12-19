# 02 - Départ d'un salarié : groupes sauvegardés puis retirés, compte désactivé et archivé, certificats révoqués
# SRV-ADMIN, compte adm0 (AD et révocation sur l'AC). Exemple : .\02-Disable-NeoUser.ps1 -Login lea.martin
param([Parameter(Mandatory)][string]$Login)

$user = Get-ADUser $Login -Properties MemberOf
New-Item C:\Scripts\Rapports -ItemType Directory -Force | Out-Null

# 1. Trace des groupes, pour un éventuel retour, puis retrait (accès fichiers et VPN coupés)
$user.MemberOf | Get-ADGroup | Select-Object Name | Export-Csv "C:\Scripts\Rapports\depart_$Login.csv" -NoTypeInformation
$user.MemberOf | ForEach-Object { Remove-ADGroupMember $_ -Members $user -Confirm:$false }

# 2. Désactivation et rangement dans l'OU des départs
Disable-ADAccount $user
Set-ADUser $user -Description "Départ le $(Get-Date -Format dd/MM/yyyy)"
Move-ADObject $user.DistinguishedName -TargetPath "OU=Comptes Desactives,OU=NEOLINK,DC=neolink,DC=internal"

# 3. Révocation de ses certificats (VPN nomade) sur l'AC, puis publication de la CRL
Invoke-Command -ComputerName SRV-SUBCA -ArgumentList $Login -ScriptBlock {
    param($Login)
    $series = certutil -view -restrict "Disposition=20,CommonName=$Login" -out SerialNumber csv |
              Select-Object -Skip 1 | ForEach-Object { $_.Trim('"') }
    foreach ($s in $series) { certutil -revoke $s 5 | Out-Null; "Certificat révoqué : $s" }   # 5 = cessation d'activité
    certutil -CRL | Out-Null
}
Write-Output "Départ de $Login traité."
