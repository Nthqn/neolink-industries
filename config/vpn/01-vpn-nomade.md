# VPN nomade, OpenVPN sur SRV-FWL-1A

Principe. Le salarié se connecte avec deux facteurs : un **certificat personnel** émis par NeoLink Issuing CA, et son **identifiant et mot de passe AD**, vérifiés en LDAPS. Seuls les membres de `GG_VPN_Nomades` passent. Le tunnel est partagé : seuls 10.1.0.0/16 et 10.2.0.0/16 passent dans le VPN. Le code TOTP reste [Prévu].

Maquette. Le poste nomade est un PC Windows branché sur le câble Ethernet à la place du PC de l'atelier, en `203.0.113.50/24`. Il joint SRV-FWL-1A sur `203.0.113.2`, comme un salarié depuis chez lui. Démonstration l'une après l'autre : tunnel IPsec, puis VPN nomade.

Dans cette procédure, remplacer `prenom.nom` par le compte de test.

| Élément | Valeur |
|---|---|
| Serveur | SRV-FWL-1A, interface WAN_FIBRE, UDP 1194 |
| Plage des clients | 10.1.250.0/24 |
| Certificat serveur | `vpn.neolink.internal`, modèle NeoLink-Web |
| Certificat utilisateur | CN = identifiant AD, nouveau modèle NeoLink-VPN-Client |
| Annuaire | AD-VPN (LDAPS, filtré sur GG_VPN_Nomades) |
| DNS poussés | 10.1.10.1, 10.1.10.2, domaine neolink.internal |

## 1. Active Directory (SRV-ADMIN, adm1)
```powershell
New-ADGroup -Name GG_VPN_Nomades -GroupScope Global -GroupCategory Security -Path "OU=Groupes,OU=NEOLINK,DC=neolink,DC=internal" -Description "Utilisateurs autorisés sur le VPN nomade"
Add-ADGroupMember GG_VPN_Nomades -Members prenom.nom
Get-ADGroupMember GG_VPN_Nomades | Select SamAccountName
```

## 2. Modèle de certificat NeoLink-VPN-Client (SRV-ADMIN, adm0, certtmpl.msc)
Dupliquer **Workstation Authentication** (il porte déjà l'usage Client Authentication).
- Compatibility : CA Windows Server 2016, recipient Windows 10 / Server 2016.
- General : nom `NeoLink-VPN-Client`, validité 1 an.
- Subject Name : **Supply in the request** (accepter l'avertissement). Le nom vient de la demande faite par pfSense.
- Issuance Requirements : cocher **CA certificate manager approval**. Rien n'est émis sans validation manuelle.
- Extensions > Application Policies : **Client Authentication** seul.
- Security : laisser Enroll à Domain Admins, retirer Enroll et Autoenroll à Domain Computers.

Publier, en console locale de SRV-SUBCA :
```powershell
Add-CATemplate -Name "NeoLink-VPN-Client" -Force
```

## 3. Demandes dans pfSense (SRV-FWL-1A)
La chaîne NeoLink (Root et Issuing) est déjà importée sur 1A (HTTPS de l'interface). Vérifier dans System > Cert. Manager > CAs.

System > Cert. Manager > Certificates > Add/Sign, deux fois :

| Champ | Certificat serveur | Certificat utilisateur |
|---|---|---|
| Method | Create a Certificate Signing Request | idem |
| Descriptive name | `OpenVPN Serveur` | `VPN prenom.nom` |
| Key | RSA 2048, sha256 | idem |
| Common Name | `vpn.neolink.internal` | `prenom.nom` (identifiant AD exact) |
| Organization | NeoLink | NeoLink |
| Certificate Type | Server Certificate | **User Certificate** |
| Alternative Names | FQDN `vpn.neolink.internal`, IP `203.0.113.2` | aucun |

Exporter les deux demandes (icône d'export), les renommer `vpn-srv.req` et `vpn-user.req`, les placer dans `C:\PKI-Web` sur SRV-ADMIN, puis les copier sur SRV-SUBCA :
```powershell
$s = New-PSSession -ComputerName SRV-SUBCA
Copy-Item C:\PKI-Web\vpn-srv.req, C:\PKI-Web\vpn-user.req -Destination C:\PKI-Web\ -ToSession $s
```

## 4. Signature (console locale de SRV-SUBCA, adm0)
```powershell
cd C:\PKI-Web
$cfg = "SRV-SUBCA.neolink.internal\NeoLink Issuing CA"
certreq -submit -attrib "CertificateTemplate:NeoLink-Web"        -config $cfg vpn-srv.req  vpn-srv.cer
certreq -submit -attrib "CertificateTemplate:NeoLink-VPN-Client" -config $cfg vpn-user.req vpn-user.cer
# Les deux demandes sont en attente : noter les deux RequestId, puis
certutil -config $cfg -resubmit <IdServeur>
certutil -config $cfg -resubmit <IdUtilisateur>
certreq -retrieve -config $cfg <IdServeur>     vpn-srv.cer
certreq -retrieve -config $cfg <IdUtilisateur> vpn-user.cer
certutil -dump vpn-user.cer | findstr /i "CN= Template Client"
```
Ramener `vpn-srv.cer` et `vpn-user.cer` sur SRV-ADMIN (`Copy-Item ... -FromSession $s`), les convertir en PEM avec `Save-Pem` (procédure `pki/pfsense-neolink-web.md`, étape 1), puis dans pfSense, sur chaque demande, icône crayon **Update CSR** : coller le PEM, Save.

## 5. Annuaire filtré pour le VPN (1A)
System > User Manager > Authentication Servers > Add, mêmes réglages que `AD-NeoLink` sauf :
- Descriptive name : `AD-VPN`
- Extended query : `memberOf=CN=GG_VPN_Nomades,OU=Groupes,OU=NEOLINK,DC=neolink,DC=internal`

Test : Diagnostics > Authentication, serveur AD-VPN. `prenom.nom` doit réussir, un compte hors du groupe doit échouer.

## 6. Serveur OpenVPN (1A, VPN > OpenVPN > Servers > Add)
- Server mode : **Remote Access (SSL/TLS + User Auth)**
- Backend for authentication : **AD-VPN**
- Protocol : UDP on IPv4 only. Interface : **WAN_FIBRE**. Local port : 1194
- Description : `VPN nomade NeoLink`
- TLS Configuration : cocher Use a TLS Key, Automatically generate, TLS Key Usage Mode **TLS Encryption and Authentication**
- Peer Certificate Authority : **NeoLink Issuing CA**
- Server certificate : **OpenVPN Serveur**
- DH Parameter Length : **ECDH Only**
- Data Encryption Algorithms : AES-256-GCM et CHACHA20-POLY1305 seulement. Fallback : AES-256-CBC
- Auth digest algorithm : SHA256
- Certificate Depth : **Two (Client+Intermediate+Server)** (le certificat client est émis par l'AC intermédiaire)
- **Strict User-CN Matching** : coché. Le certificat de prenom.nom ne marche qu'avec le compte prenom.nom
- IPv4 Tunnel Network : `10.1.250.0/24`
- Redirect IPv4 Gateway : **décoché** (tunnel partagé)
- IPv4 Local network(s) : `10.1.0.0/16, 10.2.0.0/16`
- Concurrent connections : 20
- Topology : Subnet
- DNS Default Domain : `neolink.internal`. DNS Server 1 et 2 : `10.1.10.1`, `10.1.10.2`
- Custom options : `tls-version-min 1.3`
- Save.

## 7. Règles de pare-feu

### 7.1 SRV-FWL-1A
Alias `N_VPN_NOMADE` = 10.1.250.0/24.

| N° | Onglet | Action | Proto | Source | Destination | Port | Description |
|---|---|---|---|---|---|---|---|
| W1 | WAN_FIBRE | Pass | UDP | any | WAN_FIBRE address | 1194 | VPN nomade |
| V1 | OpenVPN | Pass | any | N_VPN_NOMADE | N_SIEGE | any | Nomades vers le siège, filtré par 1B |
| V2 | OpenVPN | Block (log) | any | any | any | any | Refus par défaut |

### 7.2 SRV-FWL-1B, onglet TRANSIT
Créer l'alias `N_VPN_NOMADE` = 10.1.250.0/24 sur 1B aussi. Placer ces règles **avant** le refus par défaut de TRANSIT.

| N° | Action | Proto | Source | Destination | Port | Description |
|---|---|---|---|---|---|---|
| T18 | Pass | TCP/UDP | N_VPN_NOMADE | H_DC | 53 | DNS des nomades |
| T19 | Pass | TCP | N_VPN_NOMADE | H_DC | P_AD_Client_TCP | Ouverture de session, Kerberos, LDAP |
| T20 | Pass | UDP | N_VPN_NOMADE | H_DC | P_AD_Client_UDP | Kerberos, LDAP UDP |
| T21 | Pass | TCP | N_VPN_NOMADE | H_FILES | 445 | Partages de fichiers |
| T22 | Pass | TCP | N_VPN_NOMADE | H_DOCKER | 443 | GLPI (tickets) |
| T23 | Pass | ICMP echo request | N_VPN_NOMADE | H_DC | any | Test de connectivité |

Aucune règle vers l'administration, les sauvegardes ou les journaux : un nomade n'administre rien.

## 8. Poste nomade (PC Windows, hors domaine)
1. Carte Ethernet **physique** du PC (le client tourne sur l'hôte, pas dans une VM) : IP `203.0.113.50`, masque `255.255.255.0`, sans passerelle ni DNS. Sans cela, elle reste en 169.254 et rien ne part.
   ```powershell
   New-NetIPAddress -InterfaceAlias "Ethernet 2" -IPAddress 203.0.113.50 -PrefixLength 24
   ```
   Le ping de 203.0.113.2 échoue, c'est normal (pas d'ICMP sur WAN_FIBRE).
2. Installer le client **OpenVPN Community** (openvpn.net, rubrique Community Downloads), téléchargé à l'avance sur une autre connexion.
3. Récupérer dans pfSense 1A :
   - la clé TLS du serveur (VPN > OpenVPN > Servers > crayon, champ TLS Key) ;
   - le certificat et la clé de `VPN prenom.nom` (Cert. Manager, icônes d'export du certificat et de la clé) ;
   - `root.pem` et `subca.pem` (déjà dans `C:\PKI-Web`).
4. Créer `C:\Users\<compte>\OpenVPN\config\neolink.ovpn` :
```
client
dev tun
proto udp4
remote 203.0.113.2 1194
nobind
persist-key
persist-tun
remote-cert-tls server
verify-x509-name vpn.neolink.internal name
auth-user-pass
auth SHA256
data-ciphers AES-256-GCM:CHACHA20-POLY1305
tls-version-min 1.3
verb 3
<ca>
(contenu de root.pem)
(contenu de subca.pem)
</ca>
<cert>
(certificat VPN prenom.nom)
</cert>
<key>
(clé VPN prenom.nom)
</key>
<tls-crypt>
(clé TLS du serveur)
</tls-crypt>
```
Ce fichier contient une clé privée : il est remis au salarié en main propre, jamais par mail.

## 9. Tests (démonstration)
| Test | Résultat attendu |
|---|---|
| Connexion avec prenom.nom et son mot de passe AD | Icône verte, adresse en 10.1.250.x. Status > OpenVPN sur 1A affiche prenom.nom |
| `ping 10.1.10.1`, `nslookup srv-files-01.neolink.internal` | Réponse |
| `\\srv-files-01.neolink.internal` dans l'Explorateur, identifiants `NEOLINK\prenom.nom` (poste hors domaine) | Partages visibles selon les droits de prenom.nom |
| `https://glpi.neolink.internal` | GLPI s'ouvre (après import de root.pem dans le magasin Racine du poste) |
| Navigation Internet | Sort par la connexion du poste, pas par le tunnel |
| Bon certificat, autre compte (même membre du groupe) | Refusé (Strict User-CN Matching) |
| prenom.nom retiré de GG_VPN_Nomades | Refusé à la connexion suivante |
| Accès à `https://srv-fwl-1b.neolink.internal` depuis le VPN | Bloqué, visible dans les journaux de 1B |

## 10. Pour la soutenance
- Deux facteurs indépendants : ce que le salarié possède (certificat émis par notre AC, approuvé à la main) et ce qu'il sait (mot de passe AD). Le TOTP, troisième facteur, est prévu avec FreeRADIUS.
- Révocation immédiate : retrait du groupe AD, ou révocation du certificat sur SRV-SUBCA.
- Le nomade arrive dans 10.1.250.0/24 et passe par 1B, qui ne lui ouvre que DNS, AD, fichiers et GLPI.

## 11. Dépannage rencontré
| Symptôme | Cause | Correction |
|---|---|---|
| Cartes OpenVPN en 169.254, client « TLS key negotiation failed » | Carte Ethernet du poste en 169.254 | Adresse fixe 203.0.113.50/24 |
| Journal OpenVPN de 1A « incoming packet authentication failed » | Clé `<tls-crypt>` différente de celle du serveur, ou mode TLS Authentication | Mode TLS Encryption and Authentication, recopier la clé actuelle |
| Pas de routes 10.1/16 et 10.2/16 sur le poste | Champ IPv4 Local network(s) vide | Le remplir, reconnecter |
| Fenêtre d'identification sur les partages | Poste hors domaine | `NEOLINK\prenom.nom` et mot de passe AD |
