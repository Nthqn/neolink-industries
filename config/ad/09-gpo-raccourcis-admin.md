# GPO U_Raccourcis_Admin, raccourcis d'administration sur le Bureau (SRV-ADMIN)

Principe : GPO utilisateur liée à l'OU Administration (comptes adm0, adm1, adm2). Préférences « Raccourcis ». Chaque raccourci est ciblé sur l'ordinateur SRV-ADMIN (seul poste avec RSAT) et sur le groupe du tier. Une session adm0 voit les outils Tier 0, une session adm1 les outils Tier 1.

## 1. Création (SRV-ADMIN, adm0)
```powershell
$g = New-GPO -Name "U_Raccourcis_Admin" -Comment "Raccourcis RSAT sur le Bureau des comptes d'administration, SRV-ADMIN uniquement"
$g.GpoStatus = "ComputerSettingsDisabled"
New-GPLink -Name "U_Raccourcis_Admin" -Target "OU=Administration,OU=NEOLINK,DC=neolink,DC=internal" -LinkEnabled Yes
```

## 2. Un raccourci (GPMC > Edit)
User Configuration > Preferences > Windows Settings > **Shortcuts** > clic droit > New > Shortcut
- Onglet General
  - Action : **Replace**
  - Name : nom affiché (colonne 1 du tableau)
  - Target type : File System Object
  - Location : **Desktop**
  - Target path : colonne 2
  - Icon file path : laisser vide (icône de la console)
- Onglet Common
  - Cocher **Remove this item when it is no longer applied** (le raccourci disparaît si le compte change de tier)
  - Cocher **Item-level targeting** > Targeting…
    - New Item > **Computer Name** : `SRV-ADMIN`
    - New Item > **Security Group** : groupe de la colonne 3, option « User in group »
    - Les deux éléments en AND

Astuce : créer le premier, puis copier/coller dans la liste et modifier seulement le nom, la cible et le groupe.

## 3. Liste
| Nom | Target path | Groupe (ciblage) |
| --- | --- | --- |
| Utilisateurs et ordinateurs AD | `%SystemRoot%\System32\dsa.msc` | Domain Admins |
| Gestion des stratégies de groupe | `%SystemRoot%\System32\gpmc.msc` | Domain Admins |
| DNS | `%SystemRoot%\System32\dnsmgmt.msc` | Domain Admins |
| Sites et services AD | `%SystemRoot%\System32\dssite.msc` | Domain Admins |
| ADSI Edit | `%SystemRoot%\System32\adsiedit.msc` | Domain Admins |
| Autorité de certification | `%SystemRoot%\System32\certsrv.msc` | Domain Admins |
| Modèles de certificats | `%SystemRoot%\System32\certtmpl.msc` | Domain Admins |
| PKI d'entreprise | `%SystemRoot%\System32\pkiview.msc` | Domain Admins |
| Gestion DFS | `%SystemRoot%\System32\dfsmgmt.msc` | GG_ADM_T1_Serveurs |
| Gestionnaire de ressources (FSRM) | `%SystemRoot%\System32\fsrm.msc` | GG_ADM_T1_Serveurs |
| Gestion de l'ordinateur | `%SystemRoot%\System32\compmgmt.msc` | GG_ADM_T1_Serveurs |
| Observateur d'événements | `%SystemRoot%\System32\eventvwr.msc` | GG_ADM_T1_Serveurs |
| Gestionnaire de serveur | `%SystemRoot%\System32\ServerManager.exe` | (pas de groupe, seulement Computer Name) |
| PowerShell | `%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe` | (pas de groupe, seulement Computer Name) |

Prérequis : consoles installées sur SRV-ADMIN
```powershell
Install-WindowsFeature RSAT-AD-Tools, RSAT-DNS-Server, GPMC, RSAT-ADCS-Mgmt, RSAT-DFS-Mgmt-Con, RSAT-FSRM-Mgmt
```

## 4. Test
Session adm0 puis adm1 sur SRV-ADMIN : `gpupdate /force`, fermer et rouvrir la session. Vérifier les raccourcis attendus. `gpresult /r /scope user` doit lister U_Raccourcis_Admin.
Sur PC-CLIENT-01 avec adm2 : aucun raccourci (ciblage Computer Name).

## Usage au quotidien (tiering)
- Deux sessions RDP simultanées sur SRV-ADMIN, une en adm0, une en adm1
- Ou session adm1 + Shift + clic droit sur un raccourci Tier 0 > Run as different user > adm0 (autorisé, SRV-ADMIN est Tier 0)
- PowerShell : `-Credential` par commande
