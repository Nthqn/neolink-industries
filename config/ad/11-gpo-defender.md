# GPO C_Defender, mode opératoire et tests

1. Sur SRV-ADMIN (adm0), lancer `11-gpo-defender.ps1`. Vérifier le rapport HTML sur le Bureau.
2. Sur PC-CLIENT-01, `gpupdate /force`, puis redémarrer (certaines règles ASR ne s'appliquent qu'au redémarrage).

## Vérifications sur le poste (PowerShell en administrateur local ou adm2)

```powershell
gpresult /r /scope computer | findstr /i defender          # C_Defender appliquée
Get-MpComputerStatus | Select-Object AMServiceEnabled, RealTimeProtectionEnabled, IsTamperProtected
Get-MpPreference | Select-Object EnableControlledFolderAccess, PUAProtection, EnableNetworkProtection, MAPSReporting
(Get-MpPreference).AttackSurfaceReductionRules_Ids.Count     # 16
(Get-MpPreference).AttackSurfaceReductionRules_Actions       # 1 (bloquer) ou 2 (audit)
```

## Démonstration pour la soutenance

- **Détection.** Créer le fichier de test standard EICAR (inoffensif, reconnu par tous les antivirus) dans le dossier Téléchargements. Defender le met en quarantaine immédiatement. Historique dans Sécurité Windows > Protection contre les virus et menaces > Historique de protection.
- **Accès contrôlé aux dossiers.** Depuis une invite de commandes (si l'utilisateur y a droit) ou un script non approuvé, tenter d'écrire dans `Documents`. Une notification « Modification non autorisée bloquée » apparaît (événement 1123 dans Microsoft-Windows-Windows Defender/Operational).
- **Journaux.** Observateur d'événements > Applications et services > Microsoft > Windows > Windows Defender > Operational. Événements 1116/1117 (menace), 1121 (ASR bloquée), 1122 (ASR en audit), 1123 (accès contrôlé).

## Points d'attention

- L'accès contrôlé aux dossiers peut bloquer une application métier légitime qui écrit dans Documents ou Bureau. Si cela arrive, passer la valeur à 2 (audit), ou autoriser l'application dans la GPO (Allowed applications).
- La protection contre les falsifications (Tamper Protection) ne se règle pas par GPO. Elle est active par défaut sur Windows 11 et se pilote par Intune ou Defender for Business dans la cible.
- Les serveurs ne sont pas visés. Defender y reste actif par défaut, avec ses exclusions automatiques par rôle (AD DS, DNS, DFS-R).
