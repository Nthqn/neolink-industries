# SRV-FILES, étape 3 : réplication DFS-R puis activation de SRV-FILES-02 dans DFS-N

## 1. Créer la réplication (SRV-ADMIN, session adm1)
`03-dfsr.ps1` : groupes RG_Commun, RG_Services, RG_Utilisateurs, connexion bidirectionnelle, SRV-FILES-01 membre principal.

## 2. Attendre la réplication initiale
Sur SRV-FILES-02, l'événement **4104** (« initial replication completed ») doit apparaître une fois par dossier (3 au total). Quelques minutes sur des dossiers vides.
```powershell
Invoke-Command SRV-FILES-02 { Get-WinEvent -LogName "DFS Replication" -MaxEvents 30 | Where-Object Id -in 4102,4104,4112 | Select-Object TimeCreated, Id, Message | Format-List }
```
- 4102 : réplication initiale en attente (normal au début)
- 4104 : réplication initiale terminée (attendu)
- 4112 (sur SRV-FILES-01) : membre principal prêt

Contrôle du contenu et des ACL répliqués :
```powershell
Invoke-Command SRV-FILES-02 { Get-ChildItem D:\Partages\Services -Name; icacls D:\Partages\Services\Comptabilite }
```
Les sous-dossiers et les mêmes ACL que sur SRV-FILES-01 doivent apparaître.

## 3. Mettre la cible SRV-FILES-02 en ligne (session adm1)
```powershell
foreach ($l in "Commun","Services","Utilisateurs") {
  $t = "\\SRV-FILES-02.neolink.internal\" + @{Commun="Commun$";Services="Services$";Utilisateurs="Users$"}[$l]
  Set-DfsnFolderTarget -Path "\\neolink.internal\Partages\$l" -TargetPath $t -State Online -ReferralPriorityClass GlobalLow | Out-Null
}
Get-DfsnFolder -Path "\\neolink.internal\Partages\*" | Get-DfsnFolderTarget | Select-Object Path, TargetPath, State, ReferralPriorityClass
```
Attendu : SRV-FILES-01 Online global-high, SRV-FILES-02 Online global-low. Les clients vont toujours sur 01, et basculent sur 02 seulement si 01 ne répond plus.

## 4. Test de réplication
Créer un fichier dans `\\neolink.internal\Partages\Services\Informatique` (session adm1), vérifier qu'il apparaît sur SRV-FILES-02 :
```powershell
New-Item "\\SRV-FILES-01\Services$\Informatique\test-dfsr.txt" -Value "ok" | Out-Null
Start-Sleep 20
Invoke-Command SRV-FILES-02 { Test-Path D:\Partages\Services\Informatique\test-dfsr.txt }
```
Attendu : True.

## Prérequis (ajouté le 09/12) : droits adm1 sur les objets ordinateur
À faire en adm0 avant le script, sinon Set-DfsrMembership échoue en 0x80010105 :
```powershell
foreach ($s in "SRV-FILES-01","SRV-FILES-02") {
  $dn = (Get-ADComputer $s).DistinguishedName
  dsacls $dn /G "NEOLINK\GG_ADM_T1_Serveurs:GA" /I:T
}
repadmin /syncall /AdeP
```
Source : Microsoft, "Delegate DFS replication in Windows Server" (KB 911604), étape 4.5.
