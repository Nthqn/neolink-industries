# Tunnel IPsec entre le siège (SRV-FWL-1A) et l'atelier (SRV-FWL-2A)

Objectif. Relier 10.1.0.0/16 et 10.2.0.0/16 par un tunnel IKEv2, d'abord avec une clé partagée. Le passage aux certificats NeoLink-IPsec viendra ensuite et ne changera que la phase 1. La promotion du RODC et les agents Veeam font l'objet de l'étape suivante, avec leurs propres règles.

Principe de filtrage.
- Le trafic de l'atelier vers le siège est filtré par **SRV-FWL-1B** (onglet TRANSIT), comme tous les flux internes du siège. SRV-FWL-1A le laisse seulement atteindre le siège, jamais Internet.
- Le trafic du siège vers l'atelier est filtré par 1B à la sortie des VLAN, puis par **SRV-FWL-2A** (onglet IPsec) à l'arrivée.

Chemin d'un paquet. Atelier, SRV-FWL-2A, tunnel sur le câble Ethernet, SRV-FWL-1A, réseau TRANSIT, SRV-FWL-1B, VLAN du siège. Le retour suit le même chemin.

Avant de commencer, faire une sauvegarde de la configuration des trois pare-feu (Diagnostics > Backup & Restore).

## 1. Paramètres du tunnel (identiques des deux côtés)

| Paramètre | Valeur |
|---|---|
| Version IKE | IKEv2 |
| Authentification | Mutual PSK (clé partagée, provisoire) |
| Identifiants | My IP address et Peer IP address |
| Phase 1 | AES-256-GCM (128 bits), SHA256, groupe DH 20, durée 28800 s |
| Phase 2 | ESP, AES-256-GCM (128 bits), PFS groupe 20, durée 3600 s |
| Réseaux | Siège 10.1.0.0/16, atelier 10.2.0.0/16 |

## 2. SRV-FWL-1A (Nathan, depuis SRV-ADMIN)

### 2.1 Phase 1, VPN > IPsec > Tunnels > Add P1
- Description `S2S_ATELIER`.
- Key Exchange version IKEv2, Internet Protocol IPv4, Interface **WAN_FIBRE**.
- Remote Gateway `203.0.113.10`.
- Authentication Method Mutual PSK, My identifier « My IP address », Peer identifier « Peer IP address ».
- Pre-Shared Key, cliquer sur « Generate new Pre-Shared Key ». Copier la clé dans un fichier texte et la transmettre à l'autre PC par clé USB, pas par messagerie.
- Encryption Algorithm AES256-GCM, 128 bits, Hash SHA256, DH Group 20 (nist ecp384). Life Time 28800.
- Save.

### 2.2 Phase 2, « Show Phase 2 Entries » puis Add P2
- Description `SIEGE_ATELIER`, Mode Tunnel IPv4.
- Local Network « Network », `10.1.0.0` / 16. (1A n'a pas d'interface dans ce réseau, il le joint par 1B, ce qui ne gêne pas le tunnel.)
- NAT/BINAT None.
- Remote Network « Network », `10.2.0.0` / 16.
- Protocol ESP, Encryption AES256-GCM 128 bits, aucun Hash, PFS key group 20. Life Time 3600.
- Automatically ping host, laisser vide.
- Save, puis Apply Changes.

### 2.3 Réglage avancé
System > Advanced > Firewall & NAT, section « VPN Packet Processing », cocher « Enable Maximum MSS » avec la valeur 1400 (le réglage a quitté le menu IPsec dans les versions récentes). Cela évite les paquets trop gros dans le tunnel (RDP, SMB).

### 2.4 Aliases (Firewall > Aliases)

| Alias | Type | Contenu | Description |
|---|---|---|---|
| N_ATELIER | Network | 10.2.0.0/16 | Réseau du site atelier |

N_SIEGE existe déjà.

### 2.5 Règles
**Firewall > Rules > IPsec** (trafic venu de l'atelier).

| N° | Action | Proto | Source | Destination | Port | Log | Description |
|---|---|---|---|---|---|---|---|
| I1 | Pass | any | N_ATELIER | N_SIEGE | any | Non | Atelier vers siège, filtré par 1B |
| I2 | Block | any | any | any | any | Oui | Refus par défaut (pas d'Internet pour l'atelier via le siège) |

**Firewall > Rules > TRANSIT** (trafic du siège vers l'atelier). Ajouter avant la règle 6 (refus par défaut).

| N° | Action | Proto | Source | Destination | Port | Log | Description |
|---|---|---|---|---|---|---|---|
| 5c | Pass | any | N_SIEGE | N_ATELIER | any | Non | Siège vers atelier, filtré par 1B et 2A |

Aucune règle à ajouter sur WAN_FIBRE. pfSense crée tout seul les règles qui laissent passer IKE (UDP 500 et 4500) et ESP depuis la passerelle distante. La règle ICMP de test peut rester.

## 3. SRV-FWL-2A (autre PC, depuis https://10.2.100.254)

### 3.1 Phase 1
Comme en 2.1, avec ces différences.
- Interface **WAN_FIBRE**, Remote Gateway `203.0.113.2`.
- Pre-Shared Key, coller la clé générée sur 1A.

### 3.2 Phase 2
Comme en 2.2, réseaux inversés.
- Local Network `10.2.0.0` / 16.
- Remote Network `10.1.0.0` / 16.

### 3.3 Réglage avancé
Même réglage MSS 1400 qu'en 2.3.

### 3.4 Aliases
Mêmes noms qu'au siège (convention).

| Alias | Type | Contenu | Description |
|---|---|---|---|
| N_SIEGE | Network | 10.1.0.0/16 | Réseau du siège |
| N_ATELIER | Network | 10.2.0.0/16 | Réseau du site atelier |
| H_DC | Host | 10.1.10.1, 10.1.10.2 | DC du siège |
| H_SRV_ADMIN | Host | 10.1.100.1 | Rebond d'administration |
| H_DC_ATELIER | Host | 10.2.10.1 | SRV-DC-03 (futur RODC) |
| H_FWL_GUI | Host | 10.2.100.254 | Interface web de 2A |
| P_AD_CLIENT_TCP | Port | 53, 88, 135, 389, 445, 464, 636, 3268:3269, 9389, 49152:65535 | Ports AD TCP |
| P_AD_CLIENT_UDP | Port | 53, 88, 123, 389, 464 | Ports AD UDP |
| P_AD_ADMIN_TCP | Port | 2222, 3389, 5985 | Administration (SSH, RDP, WinRM) |

### 3.5 Règles, Firewall > Rules > IPsec (trafic venu du siège)

| N° | Action | Proto | Source | Destination | Port | Log | Description |
|---|---|---|---|---|---|---|---|
| R1 | Pass | TCP | H_DC | H_DC_ATELIER | P_AD_CLIENT_TCP | Non | DC du siège vers RODC |
| R2 | Pass | UDP | H_DC | H_DC_ATELIER | P_AD_CLIENT_UDP | Non | Idem en UDP |
| R3 | Pass | TCP | H_SRV_ADMIN | H_DC_ATELIER | P_AD_CLIENT_TCP | Non | Consoles AD sur le RODC |
| R4 | Pass | UDP | H_SRV_ADMIN | H_DC_ATELIER | P_AD_CLIENT_UDP | Non | Idem en UDP |
| R5 | Pass | TCP | H_SRV_ADMIN | N_ATELIER | P_AD_ADMIN_TCP | Non | SSH, RDP, WinRM depuis le rebond |
| R6 | Pass | TCP | H_SRV_ADMIN | H_FWL_GUI | 443 | Non | Interface web de 2A depuis le rebond |
| R7 | Pass | ICMP | H_SRV_ADMIN | N_ATELIER | | Non | Tests |
| R8 | Block | any | any | any | any | Oui | Refus par défaut |

Les règles temporaires des VLAN de l'atelier (SERVEURS et BACKUP en « allow any ») couvrent déjà les sorties vers le siège. Elles seront remplacées par des règles précises à l'étape suivante.

## 4. SRV-FWL-1B (Nathan, depuis SRV-ADMIN)

1B voit arriver l'atelier par TRANSIT. Sa passerelle par défaut devrait suffire, mais une route explicite évite toute ambiguïté. System > Routing > Static Routes > Add, réseau 10.2.0.0/16, passerelle GW_1A, description « Atelier via 1A et le tunnel ». Save, Apply.

### 4.1 Aliases

| Alias | Type | Contenu | Description |
|---|---|---|---|
| N_ATELIER | Network | 10.2.0.0/16 | Réseau du site atelier |
| N_SERVEURS_ATELIER | Network | 10.2.10.0/24 | VLAN serveurs de l'atelier |
| N_POSTES_ATELIER | Network | 10.2.80.0/24 | VLAN postes de l'atelier |
| H_DC_ATELIER | Host | 10.2.10.1 | SRV-DC-03 (futur RODC) |

Ajouter aussi 10.2.100.254 à l'alias **H_FWL_GUI**. La règle A8 couvre alors l'interface web de 2A.

### 4.2 TRANSIT (atelier vers siège), à placer avant T4

| N° | Action | Proto | Source | Destination | Port | Log | Description |
|---|---|---|---|---|---|---|---|
| T5 | Pass | TCP | H_DC_ATELIER | H_DC | P_AD_CLIENT_TCP | Non | Réplication du RODC |
| T6 | Pass | UDP | H_DC_ATELIER | H_DC | P_AD_CLIENT_UDP | Non | Idem en UDP (dont NTP) |
| T7 | Pass | TCP | N_POSTES_ATELIER | H_DC | P_AD_CLIENT_TCP | Non | Postes de l'atelier vers les DC |
| T8 | Pass | UDP | N_POSTES_ATELIER | H_DC | P_AD_CLIENT_UDP | Non | Idem en UDP |
| T9 | Pass | TCP | N_POSTES_ATELIER | H_FILES | 445 | Non | Partages (Retours_BE, Diffusion) |
| T10 | Pass | TCP | N_SERVEURS_ATELIER | H_RSYSLOG | P_SYSLOG_TLS | Non | Journaux des serveurs de l'atelier |

Pas de règle ICMP de l'atelier vers le siège, les tests partent du siège.

### 4.3 SERVEURS, à placer avant S5

| N° | Action | Proto | Source | Destination | Port | Log | Description |
|---|---|---|---|---|---|---|---|
| S8 | Pass | TCP | H_DC | H_DC_ATELIER | P_AD_CLIENT_TCP | Non | DC du siège vers RODC |
| S9 | Pass | UDP | H_DC | H_DC_ATELIER | P_AD_CLIENT_UDP | Non | Idem en UDP |

Sans elles, la règle S6 (serveurs vers réseaux privés, bloqué) couperait ce flux.

### 4.4 ADMINISTRATION, à placer avant A11

| N° | Action | Proto | Source | Destination | Port | Log | Description |
|---|---|---|---|---|---|---|---|
| A12 | Pass | TCP | H_SRV_ADMIN | H_DC_ATELIER | P_AD_CLIENT_TCP | Non | Consoles AD sur le RODC |
| A13 | Pass | UDP | H_SRV_ADMIN | H_DC_ATELIER | P_AD_CLIENT_UDP | Non | Idem en UDP |
| A14 | Pass | TCP | H_SRV_ADMIN | N_ATELIER | P_AD_ADMIN_TCP | Non | SSH, RDP, WinRM vers l'atelier |
| A15 | Pass | ICMP | H_SRV_ADMIN | N_ATELIER | | Non | Tests |

## 5. Tests

| Test | Depuis | Commande | Attendu |
|---|---|---|---|
| Tunnel | 1A et 2A, Status > IPsec | Cliquer sur Connect si besoin | Phase 1 « Established », phase 2 « Installed » |
| Siège vers atelier | SRV-ADMIN | `ping 10.2.10.254` | Réponses (2A, interface SERVEURS) |
| Administration | SRV-ADMIN | `Test-NetConnection 10.2.10.20 -Port 2222` | True (SSH de SRV-DHCP-03) |
| Interface web | SRV-ADMIN, navigateur | https://10.2.100.254 | Page de connexion de 2A |
| Atelier vers siège | SRV-DC-03 | `Test-NetConnection 10.1.10.1 -Port 389` | True |
| DNS du domaine | SRV-DC-03 | `Resolve-DnsName neolink.internal -Server 10.1.10.1` | Adresses des DC |
| Refus | SRV-DHCP-03 | `nc -zv -w 3 10.1.10.30 445` | Échec (seuls les postes ont accès aux partages) |
| Journaux | 1B, Status > System Logs > Firewall | | Le refus précédent apparaît, bloqué par T4 |

Si le tunnel ne monte pas, regarder Status > System Logs > IPsec des deux côtés. Les causes les plus fréquentes sont une clé différente, des paramètres de phase 1 différents, ou des réseaux de phase 2 non inversés.

## 6. À reporter ensuite
- DAT, annexe B. Tables IPsec de 1A et 2A, règles T5 à T10, S8, S9, A12 à A15, nouveaux aliases.
- Étape suivante. Promotion de SRV-DC-03 en RODC, agents Veeam (ports à vérifier dans la documentation de la version installée), règles définitives des VLAN de l'atelier, passage du tunnel en certificats.
