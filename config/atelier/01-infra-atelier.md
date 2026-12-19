# Site atelier, mise en place de l'infrastructure (second PC)

Objectif de cette étape. Monter les quatre VM de l'atelier et le lien Ethernet avec le siège. La réplication AD (promotion du RODC) et le tunnel IPsec viendront ensuite, une fois tout cela vérifié.

Rappels du plan. L'atelier utilise 10.2.0.0/16, le troisième octet reprend le numéro de VLAN et la passerelle est toujours en .254. Domaine `neolink.internal`. Fuseau Europe/Paris.

Simplification de la maquette. Le lien Ethernet entre les deux PC joue le rôle d'Internet, dans un seul réseau 203.0.113.0/24 (SRV-FWL-1A en .2, SRV-FWL-2A en .10). Dans le DAT, l'atelier a son propre bloc (192.0.2.10). Le second WAN de SRV-FWL-2A, en NAT VMware, joue le rôle de la 4G et donne l'accès Internet.

## 1. Vue d'ensemble

| VM | Rôle | vCPU | RAM | Disque | Réseau | Adresse |
|---|---|---|---|---|---|---|
| SRV-FWL-2A | pfSense (même ISO que SRV-FWL-1B) | 1 | 1 Go | 16 Go | 6 cartes, voir 3 | .254 dans chaque VLAN |
| SRV-DC-03 | Futur RODC et DNS, Windows Server 2025 Core | 2 | 2 Go | 60 Go | SERVEURS | 10.2.10.1 |
| SRV-DHCP-03 | Kea, Debian 13 | 1 | 1 Go | 20 Go | SERVEURS | 10.2.10.20 |
| SRV-BCK-02 | Seul serveur Veeam de la maquette, Windows Server 2025 avec interface graphique, hors domaine | 2 | 6 Go | 80 Go + 150 Go | BACKUP | 10.2.11.1 |

Total 10 Go. Un poste client de test (2 à 3 Go, VLAN 80) peut s'ajouter plus tard si la mémoire le permet.

## 2. Réseaux virtuels (Virtual Network Editor, en administrateur)

| VMnet | Type | Sous-réseau | Rôle |
|---|---|---|---|
| VMnet0 | Bridged, **sur la carte Ethernet** (pas « Automatic ») | Aucun | WAN_FIBRE, le câble vers le PC du siège |
| VMnet8 | NAT (existant) | Celui de VMware | WAN_4G, accès Internet |
| VMnet2 | Host-only, DHCP VMware décoché, « Connect a host virtual adapter » décoché | 10.2.10.0/24 | SERVEURS (VLAN 10) |
| VMnet3 | Host-only, même réglage | 10.2.11.0/24 | BACKUP (VLAN 11) |
| VMnet4 | Host-only, même réglage | 10.2.80.0/24 | ATELIER (VLAN 80) |
| VMnet5 | Host-only, DHCP VMware décoché, « Connect a host virtual adapter » **coché** | 10.2.100.0/24 | ADMINISTRATION (VLAN 100), accès à l'interface web de pfSense depuis le PC |

Points à vérifier.
- Le PC prend 10.2.100.1 sur VMnet5. C'est son adresse d'administration, aucun autre équipement n'utilise .1 dans ce VLAN.
- Sur la carte Ethernet Windows, « VMware Bridge Protocol » doit être coché (Propriétés de la carte).
- Câble branché entre les deux PC. La carte affiche « Réseau non identifié », c'est normal.

## 3. SRV-FWL-2A (pfSense)

### 3.1 Cartes de la VM, dans cet ordre

| Carte VM | VMnet | Nom FreeBSD | Interface pfSense | Adresse |
|---|---|---|---|---|
| 1 | VMnet8 (NAT) | em0 | WAN, renommée WAN_4G | DHCP |
| 2 | VMnet0 (bridged Ethernet) | em1 | OPT1, renommée WAN_FIBRE | 203.0.113.10/24, sans passerelle |
| 3 | VMnet2 | em2 | OPT2, renommée SERVEURS | 10.2.10.254/24 |
| 4 | VMnet3 | em3 | OPT3, renommée BACKUP | 10.2.11.254/24 |
| 5 | VMnet4 | em4 | OPT4, renommée ATELIER | 10.2.80.254/24 |
| 6 | VMnet5 | em5 | LAN, renommée ADMINISTRATION | 10.2.100.254/24 |

Les noms peuvent être vmx0, vmx1... selon le type de carte. Vérifier l'ordre avec les adresses MAC affichées à la console.

### 3.2 Console, après l'installation
1. Option 1 (Assign Interfaces). Pas de VLAN. WAN = em0, LAN = em5, puis OPT1 à OPT4 = em1 à em4.
2. Option 2 (Set interface IP). LAN en 10.2.100.254/24, sans passerelle, sans DHCP, sans IPv6.
3. Depuis le PC, ouvrir https://10.2.100.254 (admin / pfsense), puis dérouler l'assistant.

### 3.3 Assistant et System > General Setup
- Hostname `SRV-FWL-2A`, domaine `neolink.internal`.
- DNS, laisser vide pour l'instant (résolveur de pfSense). Il pointera vers SRV-DC-03 après la promotion.
- Fuseau `Europe/Paris`, NTP `0.fr.pool.ntp.org`.
- WAN en DHCP. Laisser « Block private networks » coché sur ce WAN (il ne reçoit que des réponses).
- Changer le mot de passe admin.

### 3.4 Interfaces
- Renommer chaque interface (Interfaces > nom > Description) comme dans le tableau 3.1, l'activer, adresse IPv4 statique, IPv6 None.
- **WAN_FIBRE**, 203.0.113.10/24, IPv4 Upstream gateway « None ». Décocher « Block private networks » et « Block bogon networks » (203.0.113.0/24 fait partie des réseaux de documentation filtrés comme bogons).
- System > Routing, vérifier que la passerelle par défaut est celle de WAN_4G.
- Firewall > NAT > Outbound, laisser le mode automatique. Seul WAN_4G a une passerelle, donc seul lui fait la traduction.

### 3.5 Règles temporaires
Même méthode qu'au siège, des règles ouvertes mais journalisées le temps de l'installation. Elles seront remplacées à l'étape IPsec, avec les alias de la convention (H_DC_ATELIER, etc.).

| Interface | Action | Protocole | Source | Destination | Port | Log | Description |
|---|---|---|---|---|---|---|---|
| ADMINISTRATION | Règles par défaut (anti-lockout, allow LAN) | | | | | | À durcir ensuite |
| SERVEURS | Pass | IPv4 any | SERVEURS subnets | any | any | Oui | TEMP installation serveurs |
| BACKUP | Pass | IPv4 any | BACKUP subnets | any | any | Oui | TEMP installation SRV-BCK-02 |
| ATELIER | Pass | UDP | any | any | 67 | Non | Requêtes DHCP vers le relais |
| WAN_FIBRE | Pass | ICMP echo request | 203.0.113.2 | WAN_FIBRE address | | Oui | Test du lien avec SRV-FWL-1A |

### 3.6 Relais DHCP
- Services > DHCP Server, vérifier que le serveur DHCP est désactivé sur toutes les interfaces (le relais ne démarre pas sinon).
- Services > DHCP Relay, activer sur ATELIER, destination 10.2.10.20.

## 4. SRV-DC-03 (Windows Server 2025 Standard, Core)

À cette étape, on prépare le serveur sans le joindre au domaine. La promotion en RODC demande le tunnel vers SRV-DC-01.

```powershell
# Nom de la carte réseau
Get-NetAdapter

# Adresse (remplacer Ethernet0 par le nom affiché)
New-NetIPAddress -InterfaceAlias "Ethernet0" -IPAddress 10.2.10.1 -PrefixLength 24 -DefaultGateway 10.2.10.254
Set-DnsClientServerAddress -InterfaceAlias "Ethernet0" -ServerAddresses 10.2.10.254

# Fuseau horaire
Set-TimeZone -Id "Romance Standard Time"

# Rôle AD DS installé à l'avance, sans promotion
Install-WindowsFeature AD-Domain-Services -IncludeManagementTools

# Nom, puis redémarrage
Rename-Computer -NewName "SRV-DC-03" -Restart
```

Puis mises à jour Windows (sconfig, option 6) et vérification `Test-NetConnection 1.1.1.1 -Port 443`.

## 5. SRV-DHCP-03 (Debian 13)

Installation identique à SRV-DHCP-01. Partitions séparées (/, /var, swap, /srv), pas d'environnement graphique, serveur SSH seul.

### 5.1 Réseau, SSH, heure
`/etc/network/interfaces` (adapter ens33 au nom réel, `ip a`) :
```
auto ens33
iface ens33 inet static
    address 10.2.10.20/24
    gateway 10.2.10.254
```
```bash
echo "nameserver 10.2.10.254" > /etc/resolv.conf
systemctl restart networking
hostnamectl set-hostname srv-dhcp-03
timedatectl set-timezone Europe/Paris

# SSH sur 2222, comme au siège
echo "Port 2222" > /etc/ssh/sshd_config.d/port.conf
sshd -t && systemctl restart ssh
ss -tlnp | grep 2222

# NTP vers pfSense pour l'instant, SRV-DC-03 après la promotion
mkdir -p /etc/systemd/timesyncd.conf.d
printf "[Time]\nNTP=10.2.10.254\nFallbackNTP=\n" > /etc/systemd/timesyncd.conf.d/neolink.conf
systemctl restart systemd-timesyncd
```

### 5.2 Kea
```bash
apt update && apt install -y kea-dhcp4-server
```
Remplacer `/etc/kea/kea-dhcp4.conf` par :
```json
{
"Dhcp4": {
  "interfaces-config": { "interfaces": [ "ens33" ], "dhcp-socket-type": "udp" },
  "lease-database": { "type": "memfile", "persist": true, "name": "/var/lib/kea/kea-leases4.csv" },
  "valid-lifetime": 28800, "renew-timer": 14400, "rebind-timer": 25200,
  "option-data": [
    { "name": "domain-name-servers", "data": "10.2.10.1, 10.1.10.1" },
    { "name": "domain-name", "data": "neolink.internal" },
    { "name": "domain-search", "data": "neolink.internal" }
  ],
  "subnet4": [
    { "id": 280, "subnet": "10.2.80.0/24", "user-context": { "vlan": "Atelier" },
      "option-data": [ { "name": "routers", "data": "10.2.80.254" } ],
      "pools": [ { "pool": "10.2.80.10 - 10.2.80.200" } ] }
  ],
  "loggers": [ { "name": "kea-dhcp4", "output-options": [ { "output": "stdout" } ], "severity": "INFO" } ]
}
}
```
L'identifiant 280 évite tout doublon avec les étendues du siège (20 à 170). Les serveurs DNS distribués ne répondront qu'après la promotion de SRV-DC-03 et le tunnel, c'est attendu.

```bash
chown root:_kea /etc/kea/kea-dhcp4.conf && chmod 640 /etc/kea/kea-dhcp4.conf
sudo -u _kea kea-dhcp4 -t /etc/kea/kea-dhcp4.conf
systemctl restart kea-dhcp4-server && systemctl status kea-dhcp4-server
```
Le test se lance en `_kea`, pas en root (AppArmor bloque root, déjà vu au siège).

## 6. SRV-BCK-02 (Windows Server 2025 Standard, Desktop Experience)

Hors domaine, comme prévu dans le DAT (Veeam isolé dans le VLAN 11). Dans la maquette, SRV-BCK-01 n'est pas monté au siège. SRV-BCK-02 est donc le seul serveur Veeam, et il sauvegardera aussi les serveurs du siège à travers le tunnel IPsec. Ce choix sera expliqué à l'oral.

Mémoire. Veeam recommande bien plus que 6 Go en production (le DAT prévoit 32 Go). Pour quelques sauvegardes de démonstration, 6 Go suffisent. Ne pas descendre sous 4 Go.

```powershell
New-NetIPAddress -InterfaceAlias "Ethernet0" -IPAddress 10.2.11.1 -PrefixLength 24 -DefaultGateway 10.2.11.254
Set-DnsClientServerAddress -InterfaceAlias "Ethernet0" -ServerAddresses 10.2.11.254
Set-TimeZone -Id "Romance Standard Time"

# Second disque de 150 Go en ReFS pour le dépôt de sauvegarde
Get-Disk | Where-Object PartitionStyle -eq "RAW" |
  Initialize-Disk -PartitionStyle GPT -PassThru |
  New-Partition -DriveLetter D -UseMaximumSize |
  Format-Volume -FileSystem ReFS -AllocationUnitSize 65536 -NewFileSystemLabel "DEPOT" -Confirm:$false

Rename-Computer -NewName "SRV-BCK-02" -Restart
```
Puis mises à jour Windows.

Veeam Backup & Replication Community Edition (gratuite jusqu'à 10 machines) s'installe dès maintenant. Télécharger l'ISO depuis veeam.com, avec un compte, puis l'installer avec les options par défaut (PostgreSQL inclus). Créer ensuite un dépôt de sauvegarde sur D:\Depot (ReFS, « Fast clone » actif).

Les VM du siège tournent sous VMware Workstation, que Veeam ne sait pas sauvegarder au niveau de l'hyperviseur. Elles seront sauvegardées par des agents Veeam (Windows et Linux) pilotés par SRV-BCK-02. Les règles réseau correspondantes seront ouvertes à l'étape IPsec. Vérifier la version de Veeam au téléchargement et noter les ports agents de sa documentation.

## 7. Côté siège (Nathan), SRV-FWL-1A
1. VMware sur le PC du siège. Ajouter une carte à SRV-FWL-1A, sur un VMnet en pont **sur la carte Ethernet** (VMnet0 si son pont n'est pas déjà fixé sur le Wi-Fi, sinon un VMnet dédié, par exemple VMnet7 bridged Ethernet).
2. pfSense 1A, Interfaces > Assignments, ajouter la carte, la nommer WAN_FIBRE, 203.0.113.2/24, sans passerelle, décocher « Block private networks » et « Block bogon networks ».
3. Règle WAN_FIBRE, Pass ICMP echo request, source 203.0.113.10, destination WAN_FIBRE address, journalisée.

## 8. Tests de fin d'étape

| Test | Depuis | Commande | Attendu |
|---|---|---|---|
| Lien Ethernet | SRV-FWL-2A, Diagnostics > Ping | 203.0.113.2, source WAN_FIBRE | Réponses |
| Lien Ethernet | SRV-FWL-1A, Diagnostics > Ping | 203.0.113.10, source WAN_FIBRE | Réponses |
| Internet | SRV-DC-03 | `Test-NetConnection 1.1.1.1 -Port 443` | True |
| Internet | SRV-DHCP-03 | `apt update` | OK |
| Kea | SRV-DHCP-03 | `systemctl status kea-dhcp4-server` | active (running) |
| Volume ReFS | SRV-BCK-02 | `Get-Volume D` | ReFS, 150 Go |
| Veeam | SRV-BCK-02 | Console Veeam, Backup Infrastructure > Backup Repositories | Dépôt D:\Depot présent |
| Isolement | SRV-DC-03 | `Test-NetConnection 10.1.10.1` | Échec (pas encore de tunnel) |

Étape suivante. Tunnel IPsec 1A et 2A, règles définitives de 2A, promotion de SRV-DC-03 en RODC, agents Veeam sur les serveurs du siège.
