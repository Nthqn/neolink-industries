# GPO utilisateurs (Livrable 1) : U_Socle_Utilisateurs, U_Lecteurs_Services, U_Redirection_Dossiers
# Crée les GPO, les lie à OU=NEOLINK, filtre sur GG_Tous_Utilisateurs, règle le verrouillage à 10 min.
# Lecteurs (GPP) et redirection : à finir dans GPMC (06-gpo-utilisateurs.md).
# SRV-ADMIN, session adm0. Idempotent.

Import-Module GroupPolicy
$OU  = "OU=NEOLINK,DC=neolink,DC=internal"
$gpos = @{
  "U_Socle_Utilisateurs"   = "Lecteur P: Commun, verrouillage de session 10 min (Livrable 1)"
  "U_Lecteurs_Services"    = "Lecteur S: du service, ciblage GG_<Service> (Livrable 1)"
  "U_Redirection_Dossiers" = "Documents et Bureau vers Partages\Utilisateurs (Livrable 1)"
}
foreach ($n in $gpos.Keys) {
  $g = Get-GPO -Name $n -ErrorAction SilentlyContinue
  if (-not $g) { $g = New-GPO -Name $n -Comment $gpos[$n] }
  $g.GpoStatus = "ComputerSettingsDisabled"
  if (-not ((Get-GPInheritance -Target $OU).GpoLinks | Where-Object DisplayName -eq $n)) {
    New-GPLink -Name $n -Target $OU -LinkEnabled Yes | Out-Null
  }
  # Filtrage : seuls les utilisateurs métier appliquent, Authenticated Users garde la lecture (MS16-072)
  Set-GPPermission -Name $n -TargetName "GG_Tous_Utilisateurs" -TargetType Group -PermissionLevel GpoApply | Out-Null
  Set-GPPermission -Name $n -TargetName "Authenticated Users"  -TargetType Group -PermissionLevel GpoRead -Replace | Out-Null
}

# Verrouillage de session après 10 min d'inactivité (écran de veille protégé par mot de passe)
$k = "HKCU\Software\Policies\Microsoft\Windows\Control Panel\Desktop"
Set-GPRegistryValue -Name "U_Socle_Utilisateurs" -Key $k -ValueName "ScreenSaveActive"    -Type String -Value "1"   | Out-Null
Set-GPRegistryValue -Name "U_Socle_Utilisateurs" -Key $k -ValueName "ScreenSaverIsSecure" -Type String -Value "1"   | Out-Null
Set-GPRegistryValue -Name "U_Socle_Utilisateurs" -Key $k -ValueName "ScreenSaveTimeOut"   -Type String -Value "600" | Out-Null
Set-GPRegistryValue -Name "U_Socle_Utilisateurs" -Key $k -ValueName "SCRNSAVE.EXE"        -Type String -Value "scrnsave.scr" | Out-Null

foreach ($n in $gpos.Keys) {
  Get-GPPermission -Name $n -All | Where-Object { $_.Permission -in "GpoApply","GpoRead" } |
    Select-Object @{n='GPO';e={$n}}, @{n='Compte';e={$_.Trustee.Name}}, Permission
}
