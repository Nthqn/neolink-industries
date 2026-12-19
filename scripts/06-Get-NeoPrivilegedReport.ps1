# 06 - Contrôle des groupes privilégiés : comparaison avec une référence validée
# SRV-ADMIN, tâche planifiée quotidienne. Le premier lancement crée la référence.
$reference = "C:\Scripts\reference-privileges.csv"
$groupes   = 'Domain Admins','Enterprise Admins','Schema Admins','GG_ADM_T1_Serveurs','GG_ADM_T2_Postes','GG_ADM_HelpDesk'

# Photographie actuelle : une ligne par couple groupe / membre
$actuel = foreach ($g in $groupes) {
    Get-ADGroupMember $g -Recursive | ForEach-Object { [pscustomobject]@{ Groupe = $g; Membre = $_.SamAccountName } }
}

if (-not (Test-Path $reference)) {
    $actuel | Export-Csv $reference -NoTypeInformation
    Write-Output "Référence créée, à valider par le responsable IT."
    return
}

$ecarts = Compare-Object (Import-Csv $reference) $actuel -Property Groupe, Membre
if ($ecarts) {
    $ecarts | ForEach-Object { "$($_.Groupe) : $($_.Membre) $(if ($_.SideIndicator -eq '=>') {'AJOUTÉ'} else {'RETIRÉ'})" }
    # Trace dans le journal Windows, relevée par SRV-RSYSLOG et Zabbix
    eventcreate /T ERROR /ID 900 /L APPLICATION /SO NeoLink-Scripts /D "Ecart sur les groupes privilegies" | Out-Null
} else {
    Write-Output "Aucun écart avec la référence."
}
