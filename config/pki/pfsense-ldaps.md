# pfSense SRV-FWL-1B, connexion à l'interface par LDAPS (AD)

Prérequis : `NeoLink Root CA` et `NeoLink Issuing CA` importées dans Cert. Manager > CAs (fait pour le certificat GUI), compte `svc-pfsense` créé.
Accès réservé à GG_ADM_T1_Serveurs (comptes adm1-). Le compte local `admin` reste le compte de secours.

## 1. Serveur d'authentification
System > User Manager > Authentication Servers > Add
- Descriptive name : `AD-NeoLink`
- Type : LDAP
- Hostname or IP address : `srv-dc-01.neolink.internal` (doit correspondre au certificat du DC)
- Port value : `636`, Transport : **SSL/TLS Encrypted**
- Peer Certificate Authority : `NeoLink Issuing CA`
- Protocol version : 3, Server Timeout : 5
- Search scope : Level **Entire Subtree**, Base DN : `DC=neolink,DC=internal`
- Authentication containers : `OU=NEOLINK,DC=neolink,DC=internal`
- Extended query : coché, `memberOf=CN=GG_ADM_T1_Serveurs,OU=Groupes,OU=NEOLINK,DC=neolink,DC=internal`
- Bind anonymous : **décoché**
- Bind credentials : `CN=svc-pfsense,OU=Comptes Service,OU=NEOLINK,DC=neolink,DC=internal` + mot de passe
- Initial Template : Microsoft AD
- User naming attribute : `samAccountName`, Group naming attribute : `cn`, Group member attribute : `memberOf`
- RFC2307 Groups : décoché, UTF8 Encode : décoché, Username Alterations : décoché
- Allow unauthenticated bind : **décoché** (AD accepte les binds à mot de passe vide, à refuser)
- Save

Second serveur identique `AD-NeoLink-02` sur `srv-dc-02.neolink.internal` (optionnel, utilisable en secours).

## 2. Groupe local correspondant
System > User Manager > Groups > Add
- Group name : `GG_ADM_T1_Serveurs` (exactement le cn AD)
- Scope : **Remote**
- Description : Administrateurs pfSense (AD)
- Save, puis éditer > Assigned Privileges > Add : `WebCfg - All pages` > Save

## 3. Test avant bascule
Diagnostics > Authentication
- Authentication Server : AD-NeoLink
- `adm1-nlallier` + mot de passe : attendu « User adm1-nlallier authenticated successfully. This user is a member of groups: GG_ADM_T1_Serveurs »
- `nathan.lallier` : attendu un échec (hors du groupe, filtré par l'Extended query)

## 4. Bascule
System > User Manager > Settings
- Authentication Server : AD-NeoLink > Save
- Garder la session ouverte. Dans une fenêtre privée : connexion `adm1-nlallier` (OK), puis `admin` local (doit fonctionner aussi, base locale en repli). Ne fermer la session d'origine qu'après ces deux tests.

## Dépannage
Status > System Logs > System > General, filtrer « ldap ». « Could not bind » : mot de passe ou DN du compte de service. « Can't contact LDAP server » : nom, CA ou port 636.

## Prérequis DNS (oublié au départ)
Services > DNS Resolver > Domain Overrides : `neolink.internal` vers `10.1.10.1`, puis une 2e entrée vers `10.1.10.2`. Test : Diagnostics > DNS Lookup `srv-dc-01.neolink.internal`.
Sans cela : « Could not bind » dans la GUI et « getaddrinfo failed: Name does not resolve » en ligne de commande.
