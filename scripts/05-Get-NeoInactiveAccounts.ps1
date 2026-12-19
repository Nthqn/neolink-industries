# 05 - Comptes actifs sans connexion depuis 90 jours, rapport CSV à valider avec les services
# SRV-ADMIN, tâche planifiée mensuelle (lecture AD seulement).
param([int]$Jours = 90)

New-Item C:\Scripts\Rapports -ItemType Directory -Force | Out-Null
$fichier = "C:\Scripts\Rapports\inactifs_$(Get-Date -Format yyyyMM).csv"

# Comptes de service exclus : ils ne s'authentifient pas comme un utilisateur
$inactifs = Search-ADAccount -AccountInactive -UsersOnly -TimeSpan "$Jours.00:00:00" -SearchBase "OU=NEOLINK,DC=neolink,DC=internal" |
    Where-Object { $_.Enabled -and $_.DistinguishedName -notlike "*OU=Comptes Service*" } |
    Select-Object SamAccountName, LastLogonDate, DistinguishedName

$inactifs | Export-Csv $fichier -NoTypeInformation -Delimiter ';' -Encoding UTF8
Write-Output "$(@($inactifs).Count) compte(s) inactif(s) depuis $Jours jours, détail dans $fichier"
