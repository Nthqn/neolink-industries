# NeoLink, groupes de domaine local (AGDLP) pour les partages (Livrable 1, matrice NTFS)
# A lancer sur SRV-ADMIN dans la session adm0 (operation AD).
Import-Module ActiveDirectory
$OU = "OU=Groupes,OU=NEOLINK,DC=neolink,DC=internal"

# Nom du DL => GG membres
$DL = [ordered]@{
  # Racines (traverse, ce dossier seulement)
  "DL_Commun_T"                          = @("GG_Tous_Utilisateurs")
  "DL_Services_T"                        = @("GG_Tous_Utilisateurs")
  "DL_Utilisateurs_Racine"               = @("GG_Tous_Utilisateurs")
  # Commun
  "DL_Commun_Diffusion_Direction_RW"     = @("GG_Direction")
  "DL_Commun_Diffusion_Direction_RO"     = @("GG_Tous_Utilisateurs")
  "DL_Commun_Modeles_RW"                 = @("GG_IT")
  "DL_Commun_Modeles_RO"                 = @("GG_Tous_Utilisateurs")
  "DL_Commun_Depot_RW"                   = @("GG_Tous_Utilisateurs")
  # Services
  "DL_Direction_RW"                      = @("GG_Direction")
  "DL_Ressources_Humaines_RW"            = @("GG_RH")
  "DL_Comptabilite_RW"                   = @("GG_Compta")
  "DL_Comptabilite_T"                    = @("GG_Direction")
  "DL_Comptabilite_Echanges_Direction_RW"= @("GG_Compta","GG_Direction")
  "DL_Commerce_RW"                       = @("GG_Commerce")
  "DL_Commerce_T"                        = @("GG_Direction")
  "DL_Commerce_Diffusion_Direction_RW"   = @("GG_Commerce")
  "DL_Commerce_Diffusion_Direction_RO"   = @("GG_Direction")
  "DL_Bureau_Etudes_RW"                  = @("GG_BE")
  "DL_Bureau_Etudes_T"                   = @("GG_Atelier","GG_ST")
  "DL_Bureau_Etudes_Diffusion_RW"        = @("GG_BE")
  "DL_Bureau_Etudes_Diffusion_RO"        = @("GG_Atelier","GG_ST")
  "DL_Support_Technique_RW"              = @("GG_ST")
  "DL_Atelier_RW"                        = @("GG_Atelier")
  "DL_Atelier_T"                         = @("GG_BE")
  "DL_Atelier_Retours_BE_RW"             = @("GG_Atelier")
  "DL_Atelier_Retours_BE_RO"             = @("GG_BE")
  "DL_Informatique_RW"                   = @("GG_IT")
}

foreach ($name in $DL.Keys) {
  if (-not (Get-ADGroup -Filter "Name -eq '$name'")) {
    New-ADGroup -Name $name -GroupScope DomainLocal -GroupCategory Security -Path $OU -Description "Permission NTFS partages (AGDLP)"
  }
  Add-ADGroupMember -Identity $name -Members $DL[$name]
}
Get-ADGroup -Filter "Name -like 'DL_*'" -SearchBase $OU | Measure-Object | Select-Object Count   # attendu : 27
