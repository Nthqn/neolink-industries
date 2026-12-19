# LDAPS pour Zabbix et GLPI (SRV-DOCKER)

Prérequis : racine et AC NeoLink dans `/usr/local/share/ca-certificates/` + `update-ca-certificates` (fait le 08/12), comptes `svc-zabbix` et `svc-glpi` créés (08-comptes-service-ldap.ps1).

## 1. Confiance TLS dans les conteneurs
```bash
sudo mkdir -p /opt/docker/ldap
printf 'TLS_CACERT /etc/ssl/certs/ca-certificates.crt\nTLS_REQCERT demand\n' | sudo tee /opt/docker/ldap/ldap.conf
sudo nano /opt/docker/compose.yaml
```
Ajouter ces trois lignes dans `volumes:` de **zabbix-web** et de **glpi** :
```yaml
      - /etc/ssl/certs/ca-certificates.crt:/etc/ssl/certs/ca-certificates.crt:ro
      - ./ldap/ldap.conf:/etc/openldap/ldap.conf:ro
      - ./ldap/ldap.conf:/etc/ldap/ldap.conf:ro
```
```bash
cd /opt/docker && sudo docker compose config -q && sudo docker compose up -d zabbix-web glpi
sudo docker compose restart proxy     # sinon 502 : nginx garde l'ancienne IP des conteneurs recréés
sudo docker compose exec zabbix-web sh -c 'grep -c "BEGIN CERT" /etc/ssl/certs/ca-certificates.crt; getent hosts srv-dc-01.neolink.internal'
```
Attendu : un nombre de certificats et l'adresse 10.1.10.1.
Après un renouvellement de l'AC : `update-ca-certificates` puis `docker compose restart zabbix-web glpi`.

## 2. Zabbix 8.0

### 2.1 Groupes d'utilisateurs (Users > User groups)
| Groupe | Frontend access | Permissions | Membres |
| --- | --- | --- | --- |
| Secours local | Internal | (aucune, le rôle Super admin voit tout) | Admin |
| LDAP-Admins | LDAP | Read-write sur tous les groupes d'hôtes | JIT |
| LDAP-IT | LDAP | Read sur tous les groupes d'hôtes | JIT |

Mettre le compte `Admin` dans **Secours local** (et le retirer de Zabbix administrators). Changer son mot de passe (fort, dans le coffre).

### 2.2 Users > Authentication
Onglet **LDAP settings** :
- Enable LDAP authentication : coché
- Enable JIT provisioning : coché
- Servers > Add :
  - Name : `AD-NeoLink`
  - Host : `ldaps://srv-dc-01.neolink.internal`
  - Port : `636`
  - Base DN : `OU=NEOLINK,DC=neolink,DC=internal`
  - Search attribute : `sAMAccountName`
  - Bind DN : `CN=svc-zabbix,OU=Comptes Service,OU=NEOLINK,DC=neolink,DC=internal`
  - Bind password : mot de passe de svc-zabbix
  - Configure JIT provisioning : coché
    - Group configuration : `memberOf`
    - Group name attribute : `CN`
    - User group membership attribute : `memberOf`
    - User name attribute : `givenName`, User last name attribute : `sn`
    - User group mapping :
      - `GG_ADM_T1_Serveurs` > groupe LDAP-Admins, rôle **Super admin role**
      - `GG_IT` > groupe LDAP-IT, rôle **User role**
  - Bouton **Test** : se tester avec `adm1-nlallier` puis `nathan.lallier` (le test affiche le groupe et le rôle obtenus)
- Onglet **Authentication** : Default authentication = **LDAP**, Deprovisioned users group = **Disabled**

Un compte qui n'est dans aucun des deux groupes AD n'obtient aucun groupe : connexion refusée.
Limite : un seul DC (SRV-DC-01). Si DC-01 est arrêté, seul le compte Secours local fonctionne.

### 2.3 Test
Navigation privée : `adm1-nlallier` (Super admin), `nathan.lallier` (lecture), un compte d'un autre service (refusé), `Admin` (Internal, secours).

## 3. GLPI 11 (Setup > Authentication > LDAP directories > Add)
- Name : `AD-NeoLink`, Default server : Yes, Active : Yes
- Server : `ldaps://srv-dc-01.neolink.internal`, Port : `636`
- Connection filter : `(&(objectClass=user)(objectCategory=person)(!(userAccountControl:1.2.840.113556.1.4.803:=2)))`
- BaseDN : `OU=NEOLINK,DC=neolink,DC=internal`
- Use bind : Yes, RootDN : `svc-glpi@neolink.internal`, Password : mot de passe de svc-glpi
- Login field : `samaccountname`, Synchronization field : `objectguid`
- Onglet Replicates (réplique) : `ldaps://srv-dc-02.neolink.internal`, port 636
- Test : bouton « Test » de l'annuaire

Habilitations : Administration > Rules > **Rules for assigning authorizations to a user** > Add. Une règle par groupe.
Pour chaque règle :
- Onglet principal : Name, Logical operator AND, Active Yes
- Onglet **Criteria** : `(LDAP) MemberOf` / `contains` / `CN=<groupe>,`
- Onglet **Actions** (trois lignes) :
  - `Entities` / Assign / `Root entity`
  - `Profiles` / Assign / profil
  - `Recursive` / Assign / Yes
  (« Default profile » seul ne donne aucun droit, il choisit seulement le profil affiché à la connexion.)

| Règle | Critère MemberOf contains | Profil |
| --- | --- | --- |
| LDAP-Admins | `CN=GG_ADM_T1_Serveurs,` | Super-Admin |
| LDAP-Techniciens | `CN=GG_IT,` | Technician |
| LDAP-Utilisateurs | `CN=GG_Tous_Utilisateurs,` | Self-Service |

Les règles se cumulent : nathan.lallier (GG_IT + GG_Tous_Utilisateurs) aura Technician et Self-Service et choisit son profil en haut à droite.
Test : bouton « Test rules engine » avec `memberOf = CN=GG_IT,OU=Groupes,OU=NEOLINK,DC=neolink,DC=internal`, puis connexion réelle et onglet Authorizations de l'utilisateur.

Refuser les comptes hors groupes (svc-, adm0-, etc.) : dans l'annuaire, Connection filter =
`(&(objectClass=user)(objectCategory=person)(!(userAccountControl:1.2.840.113556.1.4.803:=2))(|(memberOf=CN=GG_Tous_Utilisateurs,OU=Groupes,OU=NEOLINK,DC=neolink,DC=internal)(memberOf=CN=GG_IT,OU=Groupes,OU=NEOLINK,DC=neolink,DC=internal)(memberOf=CN=GG_ADM_T1_Serveurs,OU=Groupes,OU=NEOLINK,DC=neolink,DC=internal)))`

Garder le compte local `glpi` (super-admin) avec un mot de passe fort, désactiver `tech`, `normal`, `post-only`.
