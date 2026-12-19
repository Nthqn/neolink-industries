# SRV-FWL-1B : aliases et règles (maquette)

VLANs de la maquette : 10 SERVEURS, 11 BACKUP, 20 DIRECTION, 30 RH, 90 IT, 100 ADMINISTRATION, + TRANSIT vers 1A.
Les règles des autres VLANs (Compta, Commerce, BE, ST, Imprimantes, WiFi) suivent le modèle « VLAN utilisateur » ci-dessous et seront rédigées dans le livrable final.

Rappels pfSense : les règles s'appliquent sur l'interface **d'entrée** du flux, de haut en bas, la première qui correspond gagne. Les réponses sont autorisées automatiquement (filtrage à état). Le trafic émis par le pare-feu lui-même (LDAPS de 1B vers les DC, relais DHCP) n'est pas concerné par ces règles.

---

## 1. Aliases (convention : 00-convention-aliases.md)
Sauvegarder 1B (Diagnostics > Backup & Restore) avant. Renommer les existants, puis créer les nouveaux. Après le premier renommage, ouvrir une règle qui l'utilise pour vérifier que le nouveau nom apparaît.

| Nom | Type | Valeurs | Description |
|---|---|---|---|
| H_DC *(ex DCs)* | Host(s) | 10.1.10.1, 10.1.10.2 | Contrôleurs de domaine du siège |
| H_PDC | Host(s) | 10.1.10.1 | Émulateur PDC, source NTP externe |
| H_FILES *(ex FILES)* | Host(s) | 10.1.10.30, 10.1.10.31 | Serveurs de fichiers DFS |
| H_DHCP | Host(s) | 10.1.10.20, 10.1.10.21 | Kea HA |
| H_PKI | Host(s) | 10.1.10.11 | SRV-SUBCA, CRL/AIA |
| H_DOCKER | Host(s) | 10.1.10.40 | GLPI et Zabbix |
| H_SRV_ADMIN | Host(s) | 10.1.100.1 | Rebond d'administration |
| N_RFC1918 *(ex RFC1918)* | Network(s) | 10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16 | Réseaux privés |
| N_SIEGE | Network(s) | 10.1.0.0/16 | Tout le siège, VPN compris |
| N_POSTES_SIEGE | Network(s) | 10.1.20.0/24, 10.1.30.0/24, 10.1.90.0/24 | VLANs utilisateurs (maquette) |
| P_AD_CLIENT_TCP *(ex AD_Client_TCP)* | Port(s) | inchangé | Flux AD clients TCP |
| P_AD_CLIENT_UDP *(ex AD_Client_UDP)* | Port(s) | inchangé | Flux AD clients UDP |
| P_AD_ADMIN_TCP *(ex AD_Admin_TCP)* | Port(s) | 2222, 3389, 5985 (+5986 si listener HTTPS) | Administration des serveurs |
| P_RSAT_TCP *(ex RSAT_TCP)* | Port(s) | inchangé | Consoles RSAT et DFS |
| P_WEB *(ex Internet)* | Port(s) | 80, 443 | Navigation (la règle en TCP/UDP couvre QUIC) |

## 2. Prérequis pour RH et DIRECTION
- **Services > DHCP Relay** : ajouter RH et DIRECTION aux interfaces downstream.
- **Kea** (SRV-DHCP-01 et 02) : déclarer les subnets 10.1.20.0/24 et 10.1.30.0/24 (passerelle .254, DNS = H_DC), sinon les postes n'auront pas d'adresse.

## 3. SERVEURS : remplacer « allow any » sans rien casser
Méthode :
1. Créer les règles ci-dessous **au-dessus** de « Default allow LAN to any ».
2. Éditer « Default allow LAN to any » : cocher **Log**, description « TEMPORAIRE, à supprimer ». La laisser 1 à 2 jours.
3. Regarder Status > System Logs > Firewall, filtre sur cette règle : tout ce qui la touche encore est un flux oublié. Soit on crée la règle qui manque, soit c'est un flux illégitime.
4. Quand plus rien n'y passe : la désactiver, puis la supprimer.

| N° | Action | Proto | Source | Destination | Port | Description |
|---|---|---|---|---|---|---|
| S1 | Pass | UDP | H_DHCP | This Firewall | 67 | Réponses Kea au relais DHCP |
| S2 | Pass | TCP/UDP | H_DC | ! N_RFC1918 | 53 | Redirecteurs DNS des DC |
| S3 | Pass | UDP | H_PDC | ! N_RFC1918 | 123 | NTP de l'émulateur PDC |
| S4 | Block + log | any | SERVEURS subnets | BACKUP subnets | any | Un serveur compromis n'atteint pas les sauvegardes |
| S5 | Block + log | any | SERVEURS subnets | N_RFC1918 | any | Les serveurs n'ouvrent rien vers les autres VLANs |
| S6 | Pass | TCP/UDP | SERVEURS subnets | ! N_RFC1918 | P_WEB | Mises à jour (Windows Update, apt, images Docker) |
| (S3b) | Pass | TCP / UDP / ICMP | H_DOCKER | cibles supervisées | 10050 / 161 / echo | Zabbix, à ajouter plus tard, à placer AVANT S4 |

Les flux internes au VLAN 10 (LDAPS Docker → DC, HA Kea, DFS-R, inscription des certificats) ne traversent pas 1B.

## 4. Modèle « VLAN utilisateur » (RH, DIRECTION, et IT avec une règle en plus)
Exemple pour RH, remplacer « RH subnets » par le réseau de l'interface :

| N° | Action | Proto | Source | Destination | Port | Description |
|---|---|---|---|---|---|---|
| U1 | Pass | TCP | RH subnets | H_DC | P_AD_CLIENT_TCP | AD, GPO, Kerberos |
| U2 | Pass | UDP | RH subnets | H_DC | P_AD_CLIENT_UDP | DNS, Kerberos, NTP |
| U3 | Pass | TCP | RH subnets | H_FILES | 445 | Partages DFS |
| U4 | Pass | TCP | RH subnets | H_DOCKER | 443 | GLPI (portail et agent) |
| U5 | Pass | TCP | RH subnets | H_PKI | 80 | CRL et certificats d'AC |
| U6 | Block + log | any | RH subnets | N_RFC1918 | any | Cloisonnement : ni les autres VLANs, ni l'administration, ni les sauvegardes |
| U7 | Pass | TCP/UDP | RH subnets | ! N_RFC1918 | P_WEB | Navigation |

DHCP : pas de règle à créer, pfSense autorise automatiquement le trafic vers le relais (constaté sur IT le 05/12).

**IT** = même modèle + avant U6 : `Pass TCP IT subnets → H_SRV_ADMIN 3389` « Rebond obligatoire » (remplace la règle actuelle vers ADMINISTRATION subnets, plus large que nécessaire).

## 5. ADMINISTRATION (liste complète, dans l'ordre)
Source = H_SRV_ADMIN partout (seul hôte du VLAN 100 qui ouvre des connexions).

| N° | Action | Proto | Source | Destination | Port | Description |
|---|---|---|---|---|---|---|
| – | Pass | TCP | any | ADMINISTRATION address | 443, 80 | Anti-lockout (automatique, webGUI de 1B) |
| A1 | Pass | TCP | H_SRV_ADMIN | H_DC | P_AD_CLIENT_TCP | AD, GPMC, DNS, RSAT (ADWS) |
| A2 | Pass | UDP | H_SRV_ADMIN | H_DC | P_AD_CLIENT_UDP | DNS, Kerberos, NTP |
| A3 | Pass | TCP | H_SRV_ADMIN | SERVEURS subnets | P_AD_ADMIN_TCP | SSH 2222, RDP, WinRM vers le VLAN 10 |
| A4 | Pass | TCP | H_SRV_ADMIN | H_FILES | P_RSAT_TCP | Consoles DFS, FSRM, gestion de l'ordinateur (ex 11b) |
| A5 | Pass | TCP | H_SRV_ADMIN | H_PKI | P_RSAT_TCP | certsrv.msc et pkiview vers SRV-SUBCA |
| A6 | Pass | TCP | H_SRV_ADMIN | H_PKI | 80 | CRL et certificats d'AC |
| A7 | Pass | TCP | H_SRV_ADMIN | H_DOCKER | 443 | GLPI et Zabbix |
| A8 | Pass | TCP | H_SRV_ADMIN | H_FWL_GUI | 443 | webGUI de 1B (10.1.100.254) et 1A (10.255.255.253). Anti-lockout de 1B désactivé le 09/12 |
| A9 | Pass | ICMP (echo request) | H_SRV_ADMIN | N_SIEGE | – | Diagnostic (ping interne uniquement) |
| A10 | Block + log | any | any | any | any | Refus explicite, pas d'Internet pour le rebond (choix du 09/12) |

Changements par rapport à l'existant : source restreinte à H_SRV_ADMIN, IP en dur remplacées par les aliases, A5 ajoutée (RPC vers la SUBCA), ping limité au siège, blocage final explicite.
Plus tard : SSH 22 / HTTPS vers les commutateurs (règle 12 du livrable), si des commutateurs sont simulés.

## 6. TRANSIT (ancienne WAN) et BACKUP
- TRANSIT : aucune règle (rien n'entre depuis 1A pour l'instant). Le pool VPN 10.1.250.0/24 arrivera par ici : règles du tableau « Accès VPN nomade » à créer avec OpenVPN.
- BACKUP : vide tant que SRV-BCK-01 n'existe pas. Ensuite : `SRV-BCK-01 → SERVEURS PORTS_VEEAM + 445`, puis blocage.

## 7. Tests après chaque interface
- Poste RH : ouverture de session, `gpupdate /force`, accès P: et S:, navigation OK, `Test-NetConnection 10.1.90.x -Port 445` → échec (cloisonnement).
- Poste IT : RDP vers SRV-ADMIN OK, RDP vers SRV-DC-01 → échec.
- Serveurs : `Resolve-DnsName www.microsoft.com` sur DC-01, `apt update` sur DOCKER, attribution DHCP d'un poste.
