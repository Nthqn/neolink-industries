# SRV-FILES, étape 2 : groupes DL, dossiers, ACL, partages, espace de noms DFS

Tout depuis SRV-ADMIN. Deux sessions : adm0 (AD) et adm1 (serveurs Tier 1).

## 0. Vérifier l'étape 1 (session adm1)
```powershell
Invoke-Command SRV-FILES-01, SRV-FILES-02 { Get-Volume D | Select-Object DriveLetter, FileSystemLabel, Size; (Get-WindowsFeature FS-DFS-Namespace, FS-DFS-Replication, FS-Resource-Manager | Where-Object Installed).Name }
```
Attendu : D: ~100 Go sur les deux, et les trois rôles.

## 1. Groupes DL (session adm0)
`02a-groupes-dl.ps1` : 27 groupes `DL_` (domaine local) dans OU Groupes, avec leurs GG membres (matrice du Livrable 1).

## 2. Délégation DFS au Tier 1 (session adm0, une fois)
Les domain-based namespaces et les groupes de réplication s'écrivent dans l'AD : par défaut réservés aux Domain Admins, qui ne peuvent pas se connecter aux serveurs Tier 1. On délègue à GG_ADM_T1_Serveurs.
- `dfsmgmt.msc` > clic droit **Namespaces** > Delegate Management Permissions > Add `GG_ADM_T1_Serveurs`
- clic droit **Replication** > Delegate Management Permissions > Add `GG_ADM_T1_Serveurs`
- Fermer la session adm1 et la rouvrir si elle était déjà ouverte.

## 3. Dossiers, ACL, partages, DFS-N (session adm1)
`02b-dossiers-partages-dfsn.ps1`
- SRV-FILES-01 : arborescence complète sous D:\Partages, ACL de la matrice (icacls), partages `Commun$`, `Services$`, `Users$` (ABE + chiffrement SMB), partage racine `Partages`
- SRV-FILES-02 : 3 racines vides, mêmes partages (DFS-R remplira, ACL comprises)
- Espace de noms `\\neolink.internal\Partages` (DomainV2, ABE), deux serveurs de noms. Dossiers Commun, Services, Utilisateurs : cible SRV-FILES-01 prioritaire, cible SRV-FILES-02 **hors ligne** jusqu'à la fin de la 1re réplication (étape 3)

Choix d'ACL :
- Héritage coupé une seule fois, sur D:\Partages. SYSTEM, Administrators, GG_ADM_T1_Serveurs : contrôle total partout.
- Racines Commun et Services : traverse (lecture, ce dossier seulement) pour GG_Tous_Utilisateurs via DL_*_T. L'ABE masque ce qui n'est pas accessible.
- Utilisateurs : lister + créer un dossier (ce dossier seulement) pour tous, CREATOR OWNER Modification sur les sous-dossiers. Chacun ne voit et ne modifie que son dossier.

## 4. Tests
```powershell
Get-DfsnRoot -Path \\neolink.internal\Partages | Select-Object Path, Type, State, Flags
icacls \\SRV-FILES-01\D$\Partages\Services\Comptabilite
dir \\neolink.internal\Partages
```
Sur PC-CLIENT-01 avec nathan.lallier (GG_IT) : `\\neolink.internal\Partages\Services` ne doit montrer que **Informatique**.
