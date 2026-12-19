# 03 - Groupes de domaine local AGDLP créés et remplis depuis la matrice (rejouable)
# SRV-ADMIN, compte adm0.
param([string]$Matrice = "C:\Scripts\Matrice-NTFS.csv")

$ou = "OU=Groupes,OU=NEOLINK,DC=neolink,DC=internal"
foreach ($l in Import-Csv $Matrice -Delimiter ';') {
    if (-not (Get-ADGroup -Filter "Name -eq '$($l.DL)'")) {
        New-ADGroup $l.DL -GroupScope DomainLocal -GroupCategory Security -Path $ou -Description "Droit $($l.Droit) sur $($l.Dossier)"
        Write-Output "Créé : $($l.DL)"
    }
    # Ajoute les groupes globaux de la matrice (sans erreur s'ils y sont déjà)
    Add-ADGroupMember $l.DL -Members ($l.Membres -split ',')
}
