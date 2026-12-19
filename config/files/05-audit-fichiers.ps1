# SRV-FILES, étape 4b : SACL d'audit (événement 4663) sur Ressources_Humaines et Comptabilite
# Prérequis : sous-catégorie « Audit File System » (Succès + Échec) activée dans C_Audit_Membres (voir 05-audit-fichiers.md).
# À lancer depuis SRV-ADMIN, session adm1. Idempotent. Appliqué sur les deux serveurs.

Invoke-Command -ComputerName "SRV-FILES-01","SRV-FILES-02" -ScriptBlock {
  $tous  = New-Object System.Security.Principal.SecurityIdentifier("S-1-1-0")   # Tout le monde / Everyone
  $herit = [System.Security.AccessControl.InheritanceFlags]"ContainerInherit, ObjectInherit"
  $prop  = [System.Security.AccessControl.PropagationFlags]::None
  $R     = [System.Security.AccessControl.FileSystemRights]
  $succes = $R::Delete -bor $R::DeleteSubdirectoriesAndFiles -bor $R::WriteData -bor $R::AppendData -bor $R::ChangePermissions -bor $R::TakeOwnership
  $regles = @(
    (New-Object System.Security.AccessControl.FileSystemAuditRule($tous, $succes,        $herit, $prop, "Success")),
    (New-Object System.Security.AccessControl.FileSystemAuditRule($tous, $R::FullControl, $herit, $prop, "Failure"))
  )
  foreach ($d in "D:\Partages\Services\Ressources_Humaines","D:\Partages\Services\Comptabilite") {
    $dir = Get-Item $d
    $acl = $dir.GetAccessControl([System.Security.AccessControl.AccessControlSections]::Audit)
    foreach ($r in $regles) { $acl.SetAuditRule($r) }        # SetAuditRule remplace la règle existante : pas de doublon
    $dir.SetAccessControl($acl)
    "{0} {1}" -f $env:COMPUTERNAME, $d
    (Get-Acl $d -Audit).Audit | Format-Table IdentityReference, FileSystemRights, AuditFlags -AutoSize
  }
}
