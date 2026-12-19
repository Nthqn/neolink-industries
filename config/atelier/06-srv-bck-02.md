# SRV-BCK-02 (10.2.11.1), Windows Server 2025 et Veeam Backup & Replication 13

Rôle. Seul serveur de sauvegarde de la maquette. Il est à l'atelier, dans le VLAN 11 isolé, et sauvegarde aussi les serveurs du siège à travers le tunnel. Il reste **hors domaine** : un attaquant qui prendrait l'AD n'obtiendrait pas les sauvegardes.

Prérequis
- La VM est sur le VMnet BACKUP de l'atelier (VMnet3).
- SRV-DC-03 est promu. Les règles AB1 à AB3 de 2A sont en place (DNS et NTP vers le RODC, web vers Internet).

## 1. Machine virtuelle

| Réglage | Valeur |
|---|---|
| Système | Windows Server 2025 Standard, **Desktop Experience** (la console Veeam est graphique) |
| vCPU | 2 |
| RAM | 6 Go |
| Disque 1 | 80 Go (système et Veeam) |
| Disque 2 | 150 Go (dépôt de sauvegarde) |
| Carte | VMnet3 (BACKUP) |

Veeam recommande 8 cœurs et 16 Go pour un serveur de production. Le DAT prévoit 8 cœurs et 32 Go pour la cible. Pour quelques sauvegardes de démonstration, 6 Go suffisent. La vérification système de l'installeur peut afficher un avertissement sur la mémoire, il ne bloque pas.

## 2. Réseau, nom, heure (PowerShell en administrateur)

```powershell
Get-NetAdapter   # nom de la carte, Ethernet0 en principe

New-NetIPAddress -InterfaceAlias "Ethernet0" -IPAddress 10.2.11.1 -PrefixLength 24 -DefaultGateway 10.2.11.254
Set-DnsClientServerAddress -InterfaceAlias "Ethernet0" -ServerAddresses 10.2.10.1
Set-DnsClientGlobalSetting -SuffixSearchList "neolink.internal"

Set-TimeZone -Id "Romance Standard Time"
w32tm /config /manualpeerlist:10.2.10.1 /syncfromflags:manual /update
Restart-Service w32time
w32tm /resync

Resolve-DnsName srv-dc-01.neolink.internal     # 10.1.10.1
Test-NetConnection www.veeam.com -Port 443     # True (sortie directe par 2A)

Rename-Computer -NewName "SRV-BCK-02" -Restart
```

Seul SRV-DC-03 est déclaré en DNS, car les règles de 2A ne laissent pas le VLAN 11 joindre les DC du siège.

Enregistrement DNS, depuis SRV-ADMIN en adm0 (le serveur est hors domaine, il ne s'inscrit pas tout seul) :
```powershell
Add-DnsServerResourceRecordA -ComputerName SRV-DC-01 -ZoneName neolink.internal -Name srv-bck-02 -IPv4Address 10.2.11.1
```

## 3. Mises à jour Windows

Paramètres > Windows Update, installer tout, redémarrer, recommencer jusqu'à ce qu'il n'y ait plus rien.

## 4. Disque du dépôt en ReFS

```powershell
Get-Disk | Where-Object PartitionStyle -eq "RAW" |
  Initialize-Disk -PartitionStyle GPT -PassThru |
  New-Partition -DriveLetter D -UseMaximumSize |
  Format-Volume -FileSystem ReFS -AllocationUnitSize 65536 -NewFileSystemLabel "DEPOT" -Confirm:$false

New-Item -ItemType Directory D:\Depot
Get-Volume D     # ReFS, ~150 Go
```
ReFS avec des blocs de 64 Ko permet à Veeam le « Fast Clone » : les sauvegardes complètes synthétiques ne recopient pas les blocs inchangés.

## 5. Durcissement (serveur hors domaine)

```powershell
# Compte administrateur local renommé, mot de passe fort conservé hors ligne
Rename-LocalUser -Name "Administrator" -NewName "adm-bck02"

# Pare-feu Windows actif sur tous les profils
Set-NetFirewallProfile -All -Enabled True

# RDP autorisé seulement depuis SRV-ADMIN (par le tunnel). Sur place, utiliser la console VMware
Set-ItemProperty "HKLM:\System\CurrentControlSet\Control\Terminal Server" -Name fDenyTSConnections -Value 0
Set-ItemProperty "HKLM:\System\CurrentControlSet\Control\Terminal Server\WinStations\RDP-Tcp" -Name UserAuthentication -Value 1
Enable-NetFirewallRule -DisplayGroup "Remote Desktop"
Get-NetFirewallRule -DisplayGroup "Remote Desktop" | Set-NetFirewallRule -RemoteAddress 10.1.100.1

# SMBv1 absent (déjà le cas par défaut sur 2025, à vérifier)
Get-WindowsOptionalFeature -Online -FeatureName SMB1Protocol
```
Microsoft Defender reste actif. Veeam ajoute lui-même ses exclusions à l'installation.

Le RDP depuis SRV-ADMIN passe par les règles A14 de 1B et R5 de 2A (port 3389 dans P_AD_ADMIN_TCP). Comme le serveur est hors domaine, la connexion se fait avec `.\adm-bck02`, par l'adresse IP ou le nom.

## 6. Installation de Veeam Backup & Replication 13

1. Télécharger l'ISO de Veeam Backup & Replication 13 pour Windows sur veeam.com (compte gratuit nécessaire), depuis SRV-BCK-02 ou depuis un autre poste puis copier l'ISO.
2. Monter l'ISO, lancer `Setup.exe`, puis Install > Veeam Backup & Replication.
3. Accepter les licences. À l'étape licence, **ne rien fournir** : c'est la Community Edition, gratuite jusqu'à 10 machines.
4. Laisser la vérification système installer les composants manquants (.NET, etc.).
5. Paramètres par défaut. La base de configuration est PostgreSQL, installée avec Veeam.
6. L'installation dure environ 20 minutes. Si un message « VeeamBackupSvc failed to start » apparaît, attendre une minute puis Retry. C'est un cas fréquent sur une machine lente.
7. Au premier lancement de la console, accepter le certificat autosigné de localhost. C'est normal.

Noter la version exacte installée (Aide > À propos). Les ports des agents en dépendent pour l'étape suivante.

## 7. Configuration de Veeam

### 7.1 Dépôt de sauvegarde
Backup Infrastructure > Backup Repositories > Add Repository > Direct attached storage > Microsoft Windows.
- Nom `Depot-Atelier`, serveur SRV-BCK-02, chemin `D:\Depot`.
- Vérifier que « Use fast cloning on XFS and ReFS volumes » est coché (Advanced).
- Laisser le reste par défaut.

Supprimer ou laisser vide le « Default Backup Repository » créé sur C:.

### 7.2 Sauvegarde de la configuration Veeam
Menu > Configuration Backup, cible `Depot-Atelier`, planification quotidienne, chiffrement activé avec un mot de passe conservé hors ligne. Sans elle, une panne de SRV-BCK-02 ferait perdre toute la définition des sauvegardes.

### 7.3 Notifications
Plus tard, avec la supervision. Zabbix surveillera l'état des travaux.

## 8. Étape suivante (avec le câble branché)

- Agents Veeam sur les serveurs du siège à sauvegarder (par exemple SRV-FILES-01 et SRV-DC-01), gérés depuis SRV-BCK-02.
- Règles réseau correspondantes sur 2A (BACKUP et IPsec) et 1B, avec les ports de la version installée.
- Premier travail de sauvegarde, puis test de restauration d'un fichier pour la soutenance.

## 9. Tests de fin d'étape

| Test | Commande | Attendu |
|---|---|---|
| Nom et adresse | `hostname ; ipconfig` | SRV-BCK-02, 10.2.11.1 |
| DNS | `Resolve-DnsName srv-files-01.neolink.internal` | 10.1.10.30 |
| Heure | `w32tm /query /source` | 10.2.10.1 |
| Dépôt | `Get-Volume D` | ReFS, 150 Go |
| Isolement | `Test-NetConnection 10.2.10.20 -Port 2222` | False (le VLAN 11 n'ouvre rien vers les serveurs) |
| RDP | depuis SRV-ADMIN, `mstsc /v:10.2.11.1` | Connexion avec `.\adm-bck02` |
| Veeam | Console, Backup Repositories | Depot-Atelier présent, Fast Clone actif |
