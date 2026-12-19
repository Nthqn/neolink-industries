# SRV-DHCP-03 (10.2.10.20), Debian 13, configuration complète

Rôle. Serveur DHCP Kea de l'atelier, autonome. Il n'a pas de haute disponibilité avec SRV-DHCP-01 et 02, ce qui est un choix de la maquette. Les postes du VLAN 80 l'atteignent par le relais de SRV-FWL-2A. Hors domaine, comme les DHCP du siège.

Réglages repris des Debian du siège : partitions séparées, SSH sur le port 2222, heure sur les DC, journaux en TLS vers SRV-RSYSLOG.

Prérequis
- La VM est sur le VMnet SERVEURS de l'atelier (VMnet2). Vérifier la carte dans VMware avant l'installation.
- SRV-DC-03 est promu, et la règle AS6 de 2A laisse sortir HTTP et HTTPS pour apt.

## 1. Installation de Debian 13

VM 1 vCPU, 1 Go de RAM, disque de 20 Go.

- Langue au choix, fuseau Europe/Paris, clavier français.
- Nom d'hôte `srv-dhcp-03`, domaine `neolink.internal`.
- Réseau. Si l'installeur ne reçoit pas d'adresse, choisir « Configurer vous-même le réseau » : 10.2.10.20/24, passerelle 10.2.10.254, DNS 10.2.10.1.
- Mot de passe root fort, puis un utilisateur d'administration (par exemple `admin-local`).
- Partitionnement manuel, comme SRV-DHCP-01.

| Point de montage | Taille | Rôle |
|---|---|---|
| / | 5 Go | Système |
| /var | 2 Go | Journaux, baux Kea |
| swap | 1 Go | |
| /srv | le reste (~12 Go) | Données |

- Logiciels. Décocher l'environnement de bureau. Cocher seulement « serveur SSH » et « utilitaires usuels du système ».

## 2. Réseau

`/etc/network/interfaces` (adapter `ens33` au nom donné par `ip a`) :
```
auto ens33
iface ens33 inet static
    address 10.2.10.20/24
    gateway 10.2.10.254
    dns-nameservers 10.2.10.1
    dns-search neolink.internal
```
`/etc/resolv.conf` :
```
search neolink.internal
nameserver 10.2.10.1
```
`/etc/hosts`, ligne à vérifier :
```
10.2.10.20  srv-dhcp-03.neolink.internal  srv-dhcp-03
```
```bash
systemctl restart networking
ip a show ens33
getent hosts srv-dc-03.neolink.internal     # doit répondre 10.2.10.1
apt update                                   # sortie directe par 2A
```

Le serveur n'utilise que SRV-DC-03 pour le DNS et l'heure. Les règles de 2A n'ouvrent les DC du siège qu'au RODC (AS2 et AS3), un second serveur en 10.1.10.1 ne répondrait donc pas.

## 3. Mises à jour et paquets de base

```bash
apt full-upgrade -y
apt install -y sudo kea-dhcp4-server rsyslog rsyslog-gnutls ca-certificates unattended-upgrades
usermod -aG sudo admin-local
```
`unattended-upgrades` applique seulement les mises à jour de sécurité de Debian, chaque nuit. Il n'y a pas de proxy à l'atelier sur la maquette, la sortie est directe.

## 4. Heure

```bash
mkdir -p /etc/systemd/timesyncd.conf.d
printf "[Time]\nNTP=10.2.10.1\nFallbackNTP=\n" > /etc/systemd/timesyncd.conf.d/neolink.conf
systemctl restart systemd-timesyncd
timedatectl timesync-status     # Server: 10.2.10.1
timedatectl                     # Time zone: Europe/Paris
```

## 5. SSH sur le port 2222

```bash
echo "Port 2222" > /etc/ssh/sshd_config.d/port.conf
echo "PermitRootLogin no" > /etc/ssh/sshd_config.d/root.conf
sshd -t && systemctl restart ssh
ss -tlnp | grep 2222
```
Si `ssh.socket` est actif : `systemctl daemon-reload`, puis `systemctl restart ssh.socket`.

Test depuis SRV-ADMIN : `ssh -p 2222 admin-local@10.2.10.20` (règles A14 sur 1B et R5 sur 2A).

## 6. Enregistrement DNS (SRV-ADMIN, adm0)

Le serveur est hors domaine, il ne s'inscrit pas tout seul.
```powershell
Add-DnsServerResourceRecordA -ComputerName SRV-DC-01 -ZoneName neolink.internal -Name srv-dhcp-03 -IPv4Address 10.2.10.20
```

## 7. Kea

`/etc/kea/kea-dhcp4.conf` :
```json
{
"Dhcp4": {
  "interfaces-config": { "interfaces": [ "ens33" ], "dhcp-socket-type": "udp" },
  "lease-database": { "type": "memfile", "persist": true, "name": "/var/lib/kea/kea-leases4.csv", "lfc-interval": 3600 },
  "valid-lifetime": 28800, "renew-timer": 14400, "rebind-timer": 25200,
  "authoritative": true,
  "option-data": [
    { "name": "domain-name-servers", "data": "10.2.10.1, 10.1.10.1" },
    { "name": "domain-name", "data": "neolink.internal" },
    { "name": "domain-search", "data": "neolink.internal" },
    { "name": "ntp-servers", "data": "10.2.10.1" }
  ],
  "subnet4": [
    { "id": 280, "subnet": "10.2.80.0/24", "user-context": { "vlan": "Atelier" },
      "option-data": [ { "name": "routers", "data": "10.2.80.254" } ],
      "pools": [ { "pool": "10.2.80.10 - 10.2.80.200" } ] }
  ],
  "loggers": [ { "name": "kea-dhcp4", "output-options": [ { "output": "syslog" } ], "severity": "INFO" } ]
}
}
```
- L'identifiant 280 évite tout doublon avec les étendues du siège.
- Les VLAN 160 (imprimantes) et 170 (WiFi) de l'atelier s'ajouteront sur le même modèle quand 2A aura ces interfaces.
- La sortie `syslog` envoie les attributions de baux dans les journaux, donc vers SRV-RSYSLOG (étape 8).

```bash
chown root:_kea /etc/kea/kea-dhcp4.conf && chmod 640 /etc/kea/kea-dhcp4.conf
sudo -u _kea kea-dhcp4 -t /etc/kea/kea-dhcp4.conf      # test en _kea, pas en root (AppArmor)
systemctl enable --now kea-dhcp4-server
systemctl restart kea-dhcp4-server
systemctl status kea-dhcp4-server --no-pager
```

Côté 2A, vérifier dans Services > DHCP Relay que le relais est actif sur ATELIER vers 10.2.10.20, et que la règle AS1 existe.

## 8. Journaux vers SRV-RSYSLOG (TLS 6514)

### 8.1 Chaîne de certificats
Copier la chaîne NeoLink (racine puis AC émettrice) depuis SRV-ADMIN, où se trouvent `root.pem` et `subca.pem` (dossier `C:\PKI-Web`) :
```powershell
# Sur SRV-ADMIN
Get-Content C:\PKI-Web\root.pem, C:\PKI-Web\subca.pem | Set-Content C:\PKI-Web\ca-neolink.pem -Encoding ascii
scp -P 2222 C:\PKI-Web\ca-neolink.pem admin-local@10.2.10.20:/tmp/
```
Adapter le nom du fichier racine à celui du dossier. Sur SRV-DHCP-03 :
```bash
mkdir -p /etc/rsyslog-tls
mv /tmp/ca-neolink.pem /etc/rsyslog-tls/ca.pem
chmod 644 /etc/rsyslog-tls/ca.pem

# La racine dans le magasin système aussi (utile pour tout outil HTTPS interne)
openssl x509 -in /etc/rsyslog-tls/ca.pem -out /usr/local/share/ca-certificates/neolink-root.crt
update-ca-certificates
```

### 8.2 Envoi
`/etc/rsyslog.d/90-neolink.conf` :
```
global(DefaultNetstreamDriverCAFile="/etc/rsyslog-tls/ca.pem")

action(type="omfwd"
       target="srv-rsyslog.neolink.internal" port="6514" protocol="tcp"
       StreamDriver="gtls" StreamDriverMode="1"
       StreamDriverAuthMode="x509/name"
       StreamDriverPermittedPeers="srv-rsyslog.neolink.internal"
       queue.type="LinkedList" queue.filename="fwd_rsyslog"
       queue.maxDiskSpace="100m" queue.saveOnShutdown="on"
       action.resumeRetryCount="-1")
```
```bash
rsyslogd -N1
systemctl restart rsyslog
logger "Test journal SRV-DHCP-03"
```
La file d'attente sur disque garde les messages si le tunnel tombe, puis les renvoie au retour du lien.

Sur SRV-RSYSLOG :
```bash
ls -d /var/log/remote/*/ | grep -i dhcp-03
grep -i "Test journal" /var/log/remote/*[Dd][Hh][Cc][Pp]-03*/$(date +%F).log
```

## 9. Tests

| Test | Commande | Attendu |
|---|---|---|
| Kea démarré | `systemctl is-active kea-dhcp4-server` | active |
| Écoute | `ss -ulnp \| grep :67` | kea-dhcp4 sur 0.0.0.0:67 ou 10.2.10.20:67 |
| Heure | `timedatectl timesync-status` | Serveur 10.2.10.1 |
| SSH | depuis SRV-ADMIN, `ssh -p 2222 admin-local@srv-dhcp-03.neolink.internal` | Connexion |
| Journaux | voir 8.2 | Message reçu sur SRV-RSYSLOG |
| Bail | plus tard, avec le poste de test du VLAN 80 | Adresse en 10.2.80.x, `journalctl -u kea-dhcp4-server` affiche DHCP4_LEASE_ALLOC |
