# NeoLink, dossiers, ACL NTFS, partages SMB et espace de noms DFS (Livrable 1)
# Rejouable sans risque (idempotent).
# A lancer sur SRV-ADMIN dans une session adm1-nlallier (2e fenetre RDP ou "Run as different user").
# Prerequis : 02a-groupes-dl.ps1 fait (adm0), delegation DFS faite (adm0, voir 02-partages.md).

# ---------- 1. Dossiers, ACL et partages sur les deux serveurs ----------
$bloc = {
  param([bool]$Principal)
  $B = "D:\Partages"
  $D = "NEOLINK"
  # Arborescence
  $dirs = "Commun","Commun\Diffusion_Direction","Commun\Modeles","Commun\Depot",
          "Services","Services\Direction","Services\Ressources_Humaines","Services\Comptabilite","Services\Comptabilite\Echanges_Direction",
          "Services\Commerce","Services\Commerce\Diffusion_Direction","Services\Bureau_Etudes","Services\Bureau_Etudes\Diffusion",
          "Services\Support_Technique","Services\Atelier","Services\Atelier\Retours_BE","Services\Informatique","Utilisateurs"
  # Secours : seulement les 3 racines vides, DFS-R remplira le reste (avec les ACL)
  if (-not $Principal) { $dirs = "Commun","Services","Utilisateurs" }
  New-Item -ItemType Directory -Path $B -Force | Out-Null
  $dirs | ForEach-Object { New-Item -ItemType Directory -Path "$B\$_" -Force | Out-Null }

  # Racine : heritage coupe une fois, SYSTEM / Administrateurs / Tier 1 en controle total partout
  icacls $B /inheritance:r /grant:r "SYSTEM:(OI)(CI)F" "BUILTIN\Administrators:(OI)(CI)F" "$D\GG_ADM_T1_Serveurs:(OI)(CI)F" | Out-Null

  if ($Principal) {
    # (dossier, droits) ; (OI)(CI)M = Modification herite, (OI)(CI)RX = Lecture, (RX) seul = traverse ce dossier seulement
    $acl = @(
      @("Commun",                                  "$D\DL_Commun_T:(RX)"),
      @("Commun\Diffusion_Direction",              "$D\DL_Commun_Diffusion_Direction_RW:(OI)(CI)M", "$D\DL_Commun_Diffusion_Direction_RO:(OI)(CI)RX"),
      @("Commun\Modeles",                          "$D\DL_Commun_Modeles_RW:(OI)(CI)M", "$D\DL_Commun_Modeles_RO:(OI)(CI)RX"),
      @("Commun\Depot",                            "$D\DL_Commun_Depot_RW:(OI)(CI)M"),
      @("Services",                                "$D\DL_Services_T:(RX)"),
      @("Services\Direction",                      "$D\DL_Direction_RW:(OI)(CI)M"),
      @("Services\Ressources_Humaines",            "$D\DL_Ressources_Humaines_RW:(OI)(CI)M"),
      @("Services\Comptabilite",                   "$D\DL_Comptabilite_RW:(OI)(CI)M", "$D\DL_Comptabilite_T:(RX)"),
      @("Services\Comptabilite\Echanges_Direction","$D\DL_Comptabilite_Echanges_Direction_RW:(OI)(CI)M"),
      @("Services\Commerce",                       "$D\DL_Commerce_RW:(OI)(CI)M", "$D\DL_Commerce_T:(RX)"),
      @("Services\Commerce\Diffusion_Direction",   "$D\DL_Commerce_Diffusion_Direction_RW:(OI)(CI)M", "$D\DL_Commerce_Diffusion_Direction_RO:(OI)(CI)RX"),
      @("Services\Bureau_Etudes",                  "$D\DL_Bureau_Etudes_RW:(OI)(CI)M", "$D\DL_Bureau_Etudes_T:(RX)"),
      @("Services\Bureau_Etudes\Diffusion",        "$D\DL_Bureau_Etudes_Diffusion_RW:(OI)(CI)M", "$D\DL_Bureau_Etudes_Diffusion_RO:(OI)(CI)RX"),
      @("Services\Support_Technique",              "$D\DL_Support_Technique_RW:(OI)(CI)M"),
      @("Services\Atelier",                        "$D\DL_Atelier_RW:(OI)(CI)M", "$D\DL_Atelier_T:(RX)"),
      @("Services\Atelier\Retours_BE",             "$D\DL_Atelier_Retours_BE_RW:(OI)(CI)M", "$D\DL_Atelier_Retours_BE_RO:(OI)(CI)RX"),
      @("Services\Informatique",                   "$D\DL_Informatique_RW:(OI)(CI)M"),
      # Dossiers personnels : l'utilisateur cree son dossier (redirection) et n'a Modification que dessus
      @("Utilisateurs",                            "$D\DL_Utilisateurs_Racine:(RX,AD)", "CREATOR OWNER:(OI)(CI)(IO)M")
    )
    foreach ($e in $acl) {
      $grants = $e[1..($e.Count-1)]
      icacls "$B\$($e[0])" /grant:r $grants | Out-Null
    }
  }

  # Partages caches, ABE, chiffrement SMB 3
  $shares = @{ "Commun$" = "$B\Commun"; "Services$" = "$B\Services"; "Users$" = "$B\Utilisateurs" }
  foreach ($s in $shares.Keys) {
    if (-not (Get-SmbShare -Name $s -ErrorAction SilentlyContinue)) {
      New-SmbShare -Name $s -Path $shares[$s] -FolderEnumerationMode AccessBased -EncryptData $true `
        -ChangeAccess "$D\GG_Tous_Utilisateurs" -FullAccess "$D\GG_ADM_T1_Serveurs","BUILTIN\Administrators" | Out-Null
    }
  }
  # Dossier racine de l'espace de noms DFS
  New-Item -ItemType Directory -Path "C:\DFSRoots\Partages" -Force | Out-Null
  if (-not (Get-SmbShare -Name "Partages" -ErrorAction SilentlyContinue)) {
    New-SmbShare -Name "Partages" -Path "C:\DFSRoots\Partages" -ReadAccess "Everyone" -FullAccess "BUILTIN\Administrators" | Out-Null
  }
  Get-SmbShare | Where-Object Name -in "Commun$","Services$","Users$","Partages" | Select-Object PSComputerName, Name, Path, FolderEnumerationMode, EncryptData
}

Invoke-Command -ComputerName SRV-FILES-01 -ScriptBlock $bloc -ArgumentList $true
Invoke-Command -ComputerName SRV-FILES-02 -ScriptBlock $bloc -ArgumentList $false

# ---------- 2. Espace de noms DFS \\neolink.internal\Partages (mode Windows Server 2008, ABE) ----------
Import-Module DFSN
$NS = "\\neolink.internal\Partages"
# Rejouable : chaque element n'est cree que s'il n'existe pas
if (-not (Get-DfsnRoot -Path $NS -ErrorAction SilentlyContinue)) {
  New-DfsnRoot -Path $NS -TargetPath "\\SRV-FILES-01.neolink.internal\Partages" -Type DomainV2 -EnableAccessBasedEnumeration $true -Description "Partages NeoLink" | Out-Null
}
if (-not (Get-DfsnRootTarget -Path $NS | Where-Object TargetPath -like "*SRV-FILES-02*")) {
  New-DfsnRootTarget -Path $NS -TargetPath "\\SRV-FILES-02.neolink.internal\Partages" | Out-Null
}

$liens = @{ "Commun" = "Commun$"; "Services" = "Services$"; "Utilisateurs" = "Users$" }
foreach ($l in $liens.Keys) {
  $t1 = "\\SRV-FILES-01.neolink.internal\$($liens[$l])"
  $t2 = "\\SRV-FILES-02.neolink.internal\$($liens[$l])"
  # SRV-FILES-01 prioritaire ; SRV-FILES-02 ajoute hors ligne, active apres la 1re replication DFS-R
  if (-not (Get-DfsnFolder -Path "$NS\$l" -ErrorAction SilentlyContinue)) {
    New-DfsnFolder -Path "$NS\$l" -TargetPath $t1 -ReferralPriorityClass GlobalHigh | Out-Null
  }
  if (-not (Get-DfsnFolderTarget -Path "$NS\$l" | Where-Object TargetPath -eq $t2)) {
    New-DfsnFolderTarget -Path "$NS\$l" -TargetPath $t2 -State Offline | Out-Null
  }
}
Get-DfsnRootTarget -Path $NS | Select-Object Path, TargetPath, State
Get-DfsnFolder -Path "$NS\*" | Get-DfsnFolderTarget | Select-Object Path, TargetPath, State, ReferralPriorityClass
