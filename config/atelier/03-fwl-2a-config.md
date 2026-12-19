# SRV-FWL-2A, configuration complète

Prérequis. Le tunnel IPsec fonctionne (procédure 02). Les règles temporaires de l'étape 01 sont encore en place.

Choix de la maquette (validés le 14/12).
- **Pas de proxy à l'atelier.** Les postes et serveurs sortent directement par WAN_4G, en HTTP et HTTPS seulement. Le DAT garde le proxy en cible pour tous les sites. Ce choix sera présenté comme une simplification de la maquette.
- **Services du pare-feu comme sur 1A et 1B.** Certificat NeoLink-Web pour l'interface web, authentification des admins en LDAPS, journaux vers SRV-RSYSLOG.
- **Règles Veeam après l'installation de Veeam**, avec les ports de la version installée.

Ordre conseillé. Les étapes 1 à 4 se font tout de suite. Les étapes 5 à 9 peuvent attendre la promotion de SRV-DC-03, sauf la 6 qui n'en dépend pas.

Avant de commencer, sauvegarder la configuration de 2A et de 1B (Diagnostics > Backup & Restore).

## 1. Aliases de 2A (Firewall > Aliases)

En plus de ceux créés à l'étape 02 (N_SIEGE, N_ATELIER, H_DC, H_SRV_ADMIN, H_DC_ATELIER, H_FWL_GUI, P_AD_CLIENT_TCP, P_AD_CLIENT_UDP, P_AD_ADMIN_TCP).

| Alias | Type | Contenu | Description |
|---|---|---|---|
| H_DHCP_ATELIER | Host | 10.2.10.20 | SRV-DHCP-03 |
| H_BCK_ATELIER | Host | 10.2.11.1 | SRV-BCK-02 |
| H_PC_ATELIER | Host | 10.2.100.1 | PC de l'atelier, console de secours |
| H_FILES | Host | 10.1.10.30, 10.1.10.31 | Serveurs de fichiers du siège |
| H_DOCKER | Host | 10.1.10.40 | GLPI et Zabbix |
| H_PKI | Host | 10.1.10.11 | CRL et certificats d'AC |
| H_RSYSLOG | Host | 10.1.12.1 | Centralisation des journaux |
| N_RFC1918 | Network | 10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16 | Plages privées |
| P_WEB | Port | 80, 443 | Web |
| P_SYSLOG_TLS | Port | 6514 | Syslog sur TLS |

Après chaque alias, vérifier son contenu dans Diagnostics > Tables. C'est ce contrôle qui a révélé l'erreur sur N_SIEGE de 1A.

## 2. Règles par interface

Créer les règles dans l'ordre indiqué, **puis** supprimer les règles temporaires de l'étape 01 (« TEMP ... »). Toutes les règles Block sont journalisées.

### 2.1 SERVEURS (VLAN 10)

| N° | Action | Proto | Source | Destination | Port | Description |
|---|---|---|---|---|---|---|
| AS1 | Pass | UDP | H_DHCP_ATELIER | This Firewall | 67 | Réponses Kea au relais DHCP |
| AS2 | Pass | TCP | H_DC_ATELIER | H_DC | P_AD_CLIENT_TCP | Réplication du RODC |
| AS3 | Pass | UDP | H_DC_ATELIER | H_DC | P_AD_CLIENT_UDP | Idem en UDP, dont NTP depuis le PDC |
| AS4 | Pass | TCP/UDP | H_DC_ATELIER | ! N_RFC1918 | 53 | Redirecteurs DNS du RODC |
| AS5 | Pass | TCP | SERVEURS subnets | H_RSYSLOG | P_SYSLOG_TLS | Journaux vers SRV-RSYSLOG |
| AS6 | Pass | TCP | SERVEURS subnets | ! N_RFC1918 | P_WEB | Mises à jour (sortie directe, maquette) |
| AS7 | Block | any | SERVEURS subnets | BACKUP subnets | any | Un serveur compromis n'atteint pas la sauvegarde |
| AS8 | Block | any | SERVEURS subnets | N_RFC1918 | any | Rien d'autre vers les réseaux internes |

### 2.2 ATELIER (VLAN 80, postes)

| N° | Action | Proto | Source | Destination | Port | Description |
|---|---|---|---|---|---|---|
| AP1 | Pass | UDP | any | any | 67 | Requêtes DHCP vers le relais (existante) |
| AP2 | Pass | TCP | ATELIER subnets | H_DC_ATELIER | P_AD_CLIENT_TCP | Annuaire local (RODC) |
| AP3 | Pass | UDP | ATELIER subnets | H_DC_ATELIER | P_AD_CLIENT_UDP | Idem en UDP |
| AP4 | Pass | TCP | ATELIER subnets | H_DC | P_AD_CLIENT_TCP | DC du siège (mot de passe, GPO) |
| AP5 | Pass | UDP | ATELIER subnets | H_DC | P_AD_CLIENT_UDP | Idem en UDP |
| AP6 | Pass | TCP | ATELIER subnets | H_FILES | 445 | Partages |
| AP7 | Pass | TCP | ATELIER subnets | H_DOCKER | 443 | GLPI |
| AP8 | Pass | TCP | ATELIER subnets | H_PKI | 80 | CRL de l'AC |
| AP9 | Pass | TCP | ATELIER subnets | ! N_RFC1918 | P_WEB | Navigation (sortie directe, maquette) |
| AP10 | Block | any | any | any | any | Refus par défaut |

### 2.3 BACKUP (VLAN 11)

| N° | Action | Proto | Source | Destination | Port | Description |
|---|---|---|---|---|---|---|
| AB1 | Pass | TCP/UDP | H_BCK_ATELIER | H_DC_ATELIER | 53 | Résolution des noms (Veeam) |
| AB2 | Pass | UDP | H_BCK_ATELIER | H_DC_ATELIER | 123 | Heure |
| AB3 | Pass | TCP | H_BCK_ATELIER | ! N_RFC1918 | P_WEB | Mises à jour Windows et Veeam |
| AB4 | Block | any | any | any | any | Refus par défaut (règles Veeam à venir) |

Le DNS et le NTP de SRV-DC-03 ne répondront qu'après sa promotion. D'ici là, SRV-BCK-02 n'a plus de résolution de noms. Si ses mises à jour doivent avancer avant, garder sa règle TEMP jusqu'à la promotion.

### 2.4 ADMINISTRATION (VLAN 100)

| N° | Action | Proto | Source | Destination | Port | Description |
|---|---|---|---|---|---|---|
| AA1 | Pass | TCP | H_PC_ATELIER | This Firewall | 443 | Console de secours depuis le PC de l'atelier |
| AA2 | Block | any | any | any | any | Refus par défaut |

Puis supprimer la règle « Default allow LAN to any ». L'anti-lockout sera désactivé à l'étape 8, une fois AA1 testée.

### 2.5 IPsec (trafic venu du siège)

Les règles R1 à R8 de l'étape 02 restent en place. Les règles de supervision (Zabbix) et de sauvegarde (Veeam) s'ajouteront plus tard.

### 2.6 WAN_4G et WAN_FIBRE
Aucune règle entrante. pfSense gère lui-même IKE et ESP sur WAN_FIBRE. La règle ICMP de test peut rester pour la démonstration.

## 3. Trafic du pare-feu vers le siège

Pour LDAPS, le DNS du domaine et les journaux, 2A doit lui-même joindre le siège. Il doit alors partir avec une adresse de 10.2.0.0/16, sinon la politique IPsec ne l'intercepte pas. C'est la méthode documentée par Netgate (« Accessing Firewall Services over IPsec »).

1. System > Routing > Gateways > Add. Interface SERVEURS, nom `GW_IPSEC`, adresse `10.2.10.254` (l'adresse de 2A lui-même), cocher « Disable Gateway Monitoring ». Save, Apply.
2. System > Routing > Static Routes > Add. Réseau `10.1.0.0/16`, passerelle GW_IPSEC, description « Trafic de 2A vers le siège par le tunnel ». Save, Apply.
3. Vérifier que la passerelle par défaut reste celle de WAN_4G.

Test. Diagnostics > Ping, hôte 10.1.10.1, source « Default », réponse attendue après l'étape 4.

## 4. Règles complémentaires sur 1B (Nathan)

Alias **H_FWL_2A** = 10.2.10.254 (« SRV-FWL-2A, trafic propre »). Règles TRANSIT, à placer avant T4.

| N° | Action | Proto | Source | Destination | Port | Description |
|---|---|---|---|---|---|---|
| T11 | Pass | TCP/UDP | H_FWL_2A | H_DC | 53 | Résolution de neolink.internal par 2A |
| T12 | Pass | TCP | H_FWL_2A | H_DC | 636 | LDAPS de 2A |
| T13 | Pass | UDP | H_FWL_2A | H_RSYSLOG | 514 | Journaux de 2A |
| T14 | Pass | TCP | N_POSTES_ATELIER | H_DOCKER | 443 | GLPI depuis l'atelier |
| T15 | Pass | TCP | N_POSTES_ATELIER | H_PKI | 80 | CRL depuis l'atelier |
| T16 | Pass | ICMP echo request | H_FWL_2A | N_SIEGE | | Tests depuis 2A |

Sur 1B, onglet **JOURNAUX**, rien à ajouter. Les réponses de SRV-RSYSLOG suivent l'état créé par la requête, et syslog UDP n'en attend pas.

## 5. DNS

1. Sur SRV-ADMIN (adm0), enregistrement de 2A, sur son adresse d'administration :
   ```powershell
   Add-DnsServerResourceRecordA -ComputerName SRV-DC-01 -ZoneName neolink.internal -Name srv-fwl-2a -IPv4Address 10.2.100.254
   ```
2. Sur 2A, Services > DNS Resolver > Domain Overrides > Add. Domaine `neolink.internal`, IP `10.2.10.1`. Ajouter une seconde entrée identique avec `10.1.10.1`. Save, Apply. Le RODC local répond en premier, le siège sert de secours.
3. Test, Diagnostics > DNS Lookup `srv-dc-01.neolink.internal`, résultat attendu 10.1.10.1.

Tant que SRV-DC-03 n'est pas promu, seule l'entrée 10.1.10.1 répond, et c'est suffisant.

## 6. Certificat de l'interface web (modèle NeoLink-Web)

Même méthode que pour 1A (`config/pfsense/03-fwl-1a-certificat-ldaps.md`, partie 4).

1. 2A, System > Cert Manager > CAs > Add > « Import an existing Certificate Authority », d'abord `NeoLink Root CA` puis `NeoLink Issuing CA`, certificat seul, sans clé. Les deux fichiers .crt se trouvent sur SRV-ADMIN.
2. 2A, Cert Manager > Certificates > Add/Sign > « Create a Certificate Signing Request ». Nom `srv-fwl-2a`, RSA 2048, SHA256, CN `srv-fwl-2a.neolink.internal`, SAN FQDN `srv-fwl-2a.neolink.internal` et IP `10.2.100.254`, type Server. Exporter le CSR.
3. Copier le CSR sur SRV-ADMIN (copier-coller du texte dans le Bloc-notes), puis en adm0 :
   ```powershell
   certreq -submit -config "SRV-SUBCA.neolink.internal\NeoLink Issuing CA" -attrib "CertificateTemplate:NeoLink-Web" fwl-2a.csr fwl-2a.cer
   ```
4. 2A, crayon sur la demande, coller le contenu de fwl-2a.cer, Update.
5. System > Advanced > Admin Access, SSL/TLS Certificate `srv-fwl-2a`. Save.
6. Test depuis SRV-ADMIN, https://srv-fwl-2a.neolink.internal, avec un cadenas sans avertissement.

## 7. Authentification LDAPS

Identique à 1A et 1B (`config/pki/pfsense-ldaps.md`).
- System > User Manager > Authentication Servers > Add **AD-NeoLink**, `srv-dc-01.neolink.internal`, port 636, SSL/TLS Encrypted, Peer CA `NeoLink Issuing CA`, compte `svc-pfsense`, même requête étendue (memberOf GG_ADM_T1_Serveurs).
- Second serveur **AD-NeoLink-02** sur `srv-dc-02.neolink.internal`, en secours.
- Groupe local `GG_ADM_T1_Serveurs`, scope Remote, privilège « WebCfg - All pages ».
- Diagnostics > Authentication avec adm1, puis bascule dans System > User Manager > Settings. Tester en fenêtre privée avec adm1 puis avec admin local avant de fermer la session.
- En cas de « Could not bind » malgré des paramètres justes, console option 16 (Restart PHP-FPM).

Si le tunnel tombe, l'authentification AD échoue et seul le compte admin local fonctionne. Ce compte reste donc le compte de secours, avec un mot de passe fort conservé hors ligne. Utiliser le RODC pour LDAPS est possible, mais il demanderait de mettre en cache les mots de passe des comptes adm1 sur l'atelier. Ce n'est pas souhaitable pour des comptes d'administration.

## 8. Durcissement de l'administration

1. System > Advanced > Admin Access. Cocher « Disable webConfigurator anti-lockout rule ». Les règles AA1 (PC local) et R6 (SRV-ADMIN par le tunnel) suffisent. Tester les deux accès avant de fermer la session.
2. Laisser SSH désactivé.
3. System > General Setup, vérifier le fuseau Europe/Paris.

## 9. Journaux vers SRV-RSYSLOG

Status > System Logs > Settings.
- Log Message Format, **syslog (RFC 5424)**.
- Cocher « Send log messages to remote syslog server ».
- Source Address, **SERVEURS** (10.2.10.254), pour que les journaux passent dans le tunnel.
- Remote log servers `10.1.12.1:514`.
- Remote Syslog Contents, « Everything ».
- Save.

Test sur SRV-RSYSLOG.
```bash
ls -d /var/log/remote/*/ | grep -i 10.2.10.254
```
Le dossier porte le nom ou l'adresse de 2A. La résolution inverse dépend de la zone DNS, d'où le `grep -i`.

## 10. Sauvegarde de la configuration

Diagnostics > Backup & Restore, télécharger `config.xml` et le ranger avec les sauvegardes des autres pare-feu. Dans la cible, c'est ce fichier que reçoit le boîtier de rechange (voir le PRA du DAT).

## 11. Tests

| Test | Depuis | Commande | Attendu |
|---|---|---|---|
| Règles temporaires retirées | 2A, Firewall > Rules | | Aucune règle « TEMP » |
| Sortie web serveurs | SRV-DHCP-03 | `apt update` | OK |
| Refus serveurs vers sauvegarde | SRV-DHCP-03 | `nc -zv -w 3 10.2.11.1 445` | Échec, journalisé par AS7 |
| Refus serveurs vers siège | SRV-DHCP-03 | `nc -zv -w 3 10.1.10.30 445` | Échec, journalisé par AS8 |
| Trafic propre de 2A | 2A, Diagnostics > Ping | 10.1.10.1, source Default | Réponses |
| DNS de 2A | 2A, Diagnostics > DNS Lookup | srv-dc-01.neolink.internal | 10.1.10.1 |
| Certificat | SRV-ADMIN, navigateur | https://srv-fwl-2a.neolink.internal | Cadenas sans avertissement |
| LDAPS | 2A, Diagnostics > Authentication | adm1-nlallier | « authenticated successfully » |
| Journaux | SRV-RSYSLOG | voir 9 | Fichier du jour qui grossit |
| Admin locale | PC de l'atelier | https://10.2.100.254 | Page de connexion |

## 12. À reporter dans le DAT
- Annexe B, nouvelle section SRV-FWL-2A (aliases, AS1 à AS8, AP1 à AP10, AB1 à AB4, AA1 et AA2, IPsec R1 à R8).
- 1B, règles T11 à T16 et alias H_FWL_2A.
- Périmètre de la maquette, sortie Internet directe à l'atelier, sans proxy.
