# SRV-FILES, étape 4a : FSRM et VSS

Script : `04-fsrm-vss.ps1`, depuis SRV-ADMIN en session adm1. Idempotent.

| Élément | Réglage | Serveurs |
|---|---|---|
| NL_Utilisateur_5Go | Quota strict 5 Go, alerte 85 % (journal), auto-quota sur D:\Partages\Utilisateurs | 01 et 02 |
| NL_Service_20Go | Quota souple 20 Go, alerte 85 %, sur chaque dossier de Services | 01 et 02 |
| NL_Blocage | Filtrage actif : NL_Executables + NL_Ransomware, sur Commun, Services, Utilisateurs | 01 et 02 |
| NL_Surveillance | Filtrage passif : NL_Multimedia, sur les sous-dossiers de Commun et Services | 01 et 02 |
| NL_Purge_Depot | Tâche de gestion : fichiers de Commun\Depot non modifiés depuis 30 j déplacés vers D:\Expire\Depot, chaque nuit à 2 h | 01 seulement (la suppression se réplique) |
| NL_Cliches_D | VSS sur D:, 10 % réservés, clichés à 7 h et 12 h (tâche planifiée SYSTEM) | 01 et 02 |

Notifications : journal d'événements uniquement (pas de SMTP), source SRMSVC, à remonter dans Zabbix plus tard.
FSRM n'est pas répliqué par DFS-R, d'où la configuration sur les deux serveurs.

## Tests (session adm1)
```powershell
# Filtrage actif : doit échouer (accès refusé)
"x" | Out-File "\\neolink.internal\Partages\Services\Informatique\test.exe"
# Événement FSRM
Invoke-Command SRV-FILES-01 { Get-WinEvent -LogName Application -MaxEvents 20 | ? ProviderName -eq SRMSVC | ft TimeCreated, Id, Message -Wrap }
# Purge : lancement manuel
Invoke-Command SRV-FILES-01 { Start-FsrmFileManagementJob -Name NL_Purge_Depot }
# VSS : cliché manuel puis liste
Invoke-Command SRV-FILES-01,SRV-FILES-02 { Start-ScheduledTask NL_Cliches_D; Start-Sleep 15; vssadmin list shadows /for=D: }
```
