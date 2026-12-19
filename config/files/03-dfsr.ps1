# NeoLink, réplication DFS-R entre SRV-FILES-01 (principal) et SRV-FILES-02 (Livrable 1)
# Un groupe par dossier : RG_Commun, RG_Services, RG_Utilisateurs.
# A lancer sur SRV-ADMIN, session adm1-nlallier (délégation "Replication" faite, règle pfSense 11b active).
# Rejouable.
Import-Module DFSR, DFSN
$NS = "\\neolink.internal\Partages"
$S1 = "SRV-FILES-01"; $S2 = "SRV-FILES-02"
$dossiers = @{ "Commun" = "D:\Partages\Commun"; "Services" = "D:\Partages\Services"; "Utilisateurs" = "D:\Partages\Utilisateurs" }

foreach ($f in $dossiers.Keys) {
  $rg = "RG_$f"
  if (-not (Get-DfsReplicationGroup -GroupName $rg -ErrorAction SilentlyContinue)) {
    New-DfsReplicationGroup -GroupName $rg -Description "Réplication $f (Livrable 1)" | Out-Null
    New-DfsReplicatedFolder -GroupName $rg -FolderName $f -DfsnPath "$NS\$f" | Out-Null
    Add-DfsrMember -GroupName $rg -ComputerName $S1, $S2 | Out-Null
    Add-DfsrConnection -GroupName $rg -SourceComputerName $S1 -DestinationComputerName $S2 | Out-Null   # bidirectionnelle
  }
  # SRV-FILES-01 fait autorité pour la 1re synchronisation
  Set-DfsrMembership -GroupName $rg -FolderName $f -ComputerName $S1 -ContentPath $dossiers[$f] -PrimaryMember $true -Force | Out-Null
  Set-DfsrMembership -GroupName $rg -FolderName $f -ComputerName $S2 -ContentPath $dossiers[$f] -Force | Out-Null
}

# Les serveurs relisent la configuration dans l'AD sans attendre le cycle (jusqu'à 60 min)
Update-DfsrConfigurationFromAD -ComputerName $S1, $S2

Get-DfsrMembership -GroupName RG_* | Select-Object GroupName, ComputerName, ContentPath, PrimaryMember | Format-Table -AutoSize
