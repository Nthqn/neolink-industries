# SRV-FILES, étape 4b : audit 4663 sur RH et Comptabilité

## 1. Activer la sous-catégorie (SRV-ADMIN, adm0, GPMC)
C_Audit_Membres > Modifier > Configuration ordinateur > Stratégies > Paramètres Windows > Paramètres de sécurité
> Configuration avancée de la stratégie d'audit > Stratégies d'audit > Accès à l'objet > **Auditer le système de fichiers** : Succès + Échec.

Puis sur les deux FILES (adm1) :
```powershell
Invoke-Command SRV-FILES-01,SRV-FILES-02 { gpupdate /target:computer /force | Out-Null; auditpol /get /subcategory:"{0CCE921D-69AE-11D9-BED3-505054503030}" }
```
(GUID = sous-catégorie File System, indépendant de la langue.) Attendu : Success and Failure.

## 2. Poser les SACL (adm1)
`05-audit-fichiers.ps1` : Tout le monde, héritage dossiers et fichiers.
- Succès : suppression, écriture, ajout, changement de droits, prise de possession
- Échec : tout

## 3. Test
Créer puis supprimer un fichier dans `\\neolink.internal\Partages\Services\Comptabilite` (compte autorisé), puis :
```powershell
Invoke-Command SRV-FILES-01 { Get-WinEvent -FilterHashtable @{LogName='Security'; Id=4663} -MaxEvents 5 | ft TimeCreated, Message -Wrap }
```
