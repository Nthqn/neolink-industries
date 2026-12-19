# GPO de tiering, réglages dans la GPMC (gpmc.msc sur SRV-ADMIN, interface en anglais)

Ouvrir : Group Policy Management > Forest > Domains > neolink.internal > Group Policy Objects > clic droit sur la GPO > Edit.

Chemin des droits : Computer Configuration > Policies > Windows Settings > Security Settings > Local Policies > User Rights Assignment
Pour chaque droit : double-clic > cocher « Define these policy settings » > Add User or Group > Browse > saisir le nom > Check Names > OK.

Groupes Tier 0 : `Domain Admins`, `Enterprise Admins`, `Schema Admins`.

## C_Restriction_Tiers_Postes (liée aux 8 OU `Postes`)

### Droits refusés : Tier 0 + `GG_ADM_T1_Serveurs`
Ajouter les 4 groupes (`Domain Admins`, `Enterprise Admins`, `Schema Admins`, `GG_ADM_T1_Serveurs`) dans chacun de ces 5 droits :
- Deny log on locally
- Deny log on through Remote Desktop Services
- Deny access to this computer from the network
- Deny log on as a batch job
- Deny log on as a service

### Admin local des postes : `GG_ADM_T2_Postes`
Security Settings > Restricted Groups > clic droit > Add Group > `NEOLINK\GG_ADM_T2_Postes` > OK
- Section « This group is a member of » > Add > `Administrators`
- Laisser « Members of this group » vide, sinon la GPO retirerait les autres membres.

## C_Serveurs_Socle (liée à `Serveurs\Tier 1`)

### Droits refusés : Tier 0
Les mêmes 5 droits « Deny… », avec seulement `Domain Admins`, `Enterprise Admins`, `Schema Admins`.

### RDP réservé à Tier 1
- Allow log on through Remote Desktop Services : `Administrators`, `GG_ADM_T1_Serveurs`

### Admin local des serveurs : `GG_ADM_T1_Serveurs`
Restricted Groups > Add Group > `NEOLINK\GG_ADM_T1_Serveurs` > « This group is a member of » : `Administrators`.

## Tests (PC-CLIENT-01, dans Informatique\Postes)
1. `gpupdate /force` puis redémarrer le poste.
2. `gpresult /r /scope computer` : C_Restriction_Tiers_Postes dans « Applied Group Policy Objects ».
3. Ouverture de session avec `adm0-nlallier` : refusée (« The sign-in method you're trying to use isn't allowed »).
4. Ouverture avec `adm1-nlallier` : refusée.
5. Ouverture avec `adm2-nlallier` : acceptée, et `net localgroup Administrators` montre `NEOLINK\GG_ADM_T2_Postes`.
6. Ouverture avec `nathan.lallier` : acceptée, sans droits d'administration.

Attention : le compte `Administrator` du domaine est membre de Domain Admins. Il sera lui aussi refusé sur les postes. C'est voulu. Sur un poste, on utilise `adm2-…` ou le compte local géré par LAPS.
