# 08 - État de la dernière sauvegarde de chaque serveur (agents Veeam pilotés par SRV-BCK-02)
# SRV-BCK-02, console PowerShell de Veeam ou tâche planifiée quotidienne.
# A valider une fois Veeam en place (noms des cmdlets de la version 13)
Import-Module Veeam.Backup.PowerShell

$etat = foreach ($job in Get-VBRComputerBackupJob) {
    $s = Get-VBRComputerBackupJobSession -Name $job.Name | Sort-Object CreationTime -Descending | Select-Object -First 1
    [pscustomobject]@{ Tache = $job.Name; Debut = $s.CreationTime; Resultat = $s.Result }
}
$etat | Format-Table -AutoSize

# Alerte si un échec ou si une tâche n'a pas tourné depuis 26 heures
$problemes = $etat | Where-Object { $_.Resultat -eq 'Failed' -or $_.Debut -lt (Get-Date).AddHours(-26) }
if ($problemes) {
    eventcreate /T ERROR /ID 901 /L APPLICATION /SO NeoLink-Scripts /D "Sauvegarde Veeam en echec ou en retard" | Out-Null
    Write-Warning "$(@($problemes).Count) sauvegarde(s) en échec ou en retard"
}
