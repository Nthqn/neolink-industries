# SRV-DC-03, contrôleur de domaine en lecture seule (RODC) de l'atelier

Objectif. Promouvoir SRV-DC-03 (10.2.10.1, Server Core) en RODC du domaine `neolink.internal`, avec DNS et catalogue global, dans un site AD « Atelier ». Il ne garde en cache que les mots de passe des comptes de l'atelier. Un vol du serveur n'expose donc aucun compte d'administration.

Prérequis
- Tunnel IPsec opérationnel. Les règles qui laissent SRV-DC-03 joindre H_DC sont en place : 2A AS2 et AS3 (ou la règle TEMP de SERVEURS), IPsec R1 et R2, 1B T5, T6, S8 et S9.
- Configuration de base faite (partie 0).
- Sur 2A, l'alias H_DC_ATELIER vaut 10.2.10.1, contrôlé dans Diagnostics > Tables.

## 0. Configuration de base de SRV-DC-03 (console, compte Administrateur local)

À faire si le serveur n'a encore que son nom. Le DNS pointe directement vers les DC du siège, par le tunnel.

```powershell
Get-NetAdapter   # noter le nom de la carte, Ethernet0 en principe

New-NetIPAddress -InterfaceAlias "Ethernet0" -IPAddress 10.2.10.1 -PrefixLength 24 -DefaultGateway 10.2.10.254
Set-DnsClientServerAddress -InterfaceAlias "Ethernet0" -ServerAddresses 10.1.10.1, 10.1.10.2

Set-TimeZone -Id "Romance Standard Time"
Install-WindowsFeature AD-Domain-Services -IncludeManagementTools

Test-NetConnection 10.2.10.254   # passerelle (2A)
Test-NetConnection 10.1.10.1 -Port 389   # DC du siège par le tunnel
```

Si le nom a été changé sans redémarrage, redémarrer maintenant (`Restart-Computer`). Faire ensuite les mises à jour Windows (`sconfig`, option 6) avant la promotion. Elles sortent par WAN_4G grâce à la règle AS6 (ou TEMP) de 2A.

## 1. Côté siège, sur SRV-ADMIN en adm0 (Nathan)

### 1.1 Sites et sous-réseaux AD
Le site du siège garde son objet, on le renomme seulement. Le RODC rejoint le site Atelier, ce qui permet aux postes de l'atelier de le trouver en premier.

```powershell
Import-Module ActiveDirectory
$conf = (Get-ADRootDSE).configurationNamingContext

# Renommer le site par défaut
Get-ADObject -SearchBase "CN=Sites,$conf" -Filter "objectClass -eq 'site' -and name -eq 'Default-First-Site-Name'" |
  Rename-ADObject -NewName "Siege"

# Site de l'atelier et sous-réseaux
New-ADReplicationSite -Name "Atelier" -Description "Site distant, 10.2.0.0/16"
New-ADReplicationSubnet -Name "10.1.0.0/16" -Site "Siege"   -Description "Siège"
New-ADReplicationSubnet -Name "10.2.0.0/16" -Site "Atelier" -Description "Atelier"

# Lien de site, réplication toutes les 15 minutes (minimum)
Set-ADReplicationSiteLink -Identity "DEFAULTIPSITELINK" -SitesIncluded @{Add="Atelier"} -ReplicationFrequencyInMinutes 15

# Contrôle
Get-ADReplicationSite -Filter * | Select-Object Name
Get-ADReplicationSubnet -Filter * | Select-Object Name, Site
```

### 1.2 Politique de réplication des mots de passe (PRP)
Le groupe `GG_RODC_Atelier_Autorises` existe déjà (script 01). On y place les utilisateurs de l'atelier. Les postes de l'atelier y seront ajoutés à leur arrivée.

```powershell
# Utilisateurs de l'atelier (adapter si le groupe de service porte un autre nom)
Get-ADGroup -Filter "Name -like 'GG_Atelier*'" | Select-Object Name
Add-ADGroupMember -Identity "GG_RODC_Atelier_Autorises" -Members "GG_Atelier"
```

La liste des comptes autorisés et la liste des refus sont définies à l'étape 3, une fois le compte du RODC créé.

### 1.3 Enregistrement DNS de l'atelier
Rien à faire. La promotion crée elle-même les enregistrements de SRV-DC-03.

## 2. Côté atelier, sur SRV-DC-03 (console)

### 2.1 DNS et heure avant promotion
Le serveur doit trouver le domaine et être à l'heure du siège (Kerberos tolère 5 minutes d'écart au maximum).

```powershell
Get-NetAdapter   # nom de la carte, Ethernet0 en principe
Set-DnsClientServerAddress -InterfaceAlias "Ethernet0" -ServerAddresses 10.1.10.1, 10.1.10.2

w32tm /config /manualpeerlist:10.1.10.1 /syncfromflags:manual /update
Restart-Service w32time
w32tm /resync
w32tm /query /status   # Source 10.1.10.1, écart faible

# Contrôles de joignabilité
Resolve-DnsName _ldap._tcp.dc._msdcs.neolink.internal -Type SRV
Test-NetConnection srv-dc-01.neolink.internal -Port 389
Test-NetConnection srv-dc-01.neolink.internal -Port 445
Test-NetConnection srv-dc-01.neolink.internal -Port 135
```
Les quatre tests doivent réussir. Si l'un d'eux échoue, regarder d'abord les journaux du pare-feu de 1B puis de 2A.

### 2.2 Promotion
Le compte utilisé doit être Domain Admin (adm0). Comme adm0 est dans Protected Users, il n'utilise que Kerberos. On cible donc les DC par leur nom complet, jamais par leur adresse IP. En cas d'échec d'authentification, utiliser le compte Administrator du domaine.

```powershell
$cred = Get-Credential "NEOLINK\adm0-nlallier"

Install-ADDSDomainController `
  -DomainName "neolink.internal" `
  -ReadOnlyReplica `
  -SiteName "Atelier" `
  -InstallDns `
  -ReplicationSourceDC "srv-dc-01.neolink.internal" `
  -Credential $cred `
  -SafeModeAdministratorPassword (Read-Host -AsSecureString "Mot de passe DSRM") `
  -DatabasePath "C:\Windows\NTDS" -LogPath "C:\Windows\NTDS" -SysvolPath "C:\Windows\SYSVOL" `
  -Force
```
Le serveur redémarre tout seul. Ranger le mot de passe DSRM avec les autres secrets. La première réplication passe par le tunnel et peut prendre quelques minutes.

### 2.3 Après le redémarrage (connexion avec adm0)

```powershell
# DNS client : un DC accessible en écriture d'abord, le RODC ensuite
# (le RODC renvoie les mises à jour DNS vers un DC en écriture)
Set-DnsClientServerAddress -InterfaceAlias "Ethernet0" -ServerAddresses 10.1.10.1, 127.0.0.1

# Redirecteurs DNS, comme les DC du siège (sortie directe autorisée par AS4 sur 2A)
Set-DnsServerForwarder -IPAddress 1.1.1.1, 9.9.9.9

# Heure : hiérarchie du domaine, comme tout DC
w32tm /config /syncfromflags:domhier /update
Restart-Service w32time
w32tm /resync
w32tm /query /source
```

Le fuseau horaire a été réglé à l'étape 01. Les GPO liées à l'OU Domain Controllers (audit avancé, RDP réservé à SRV-ADMIN, socle de sécurité) s'appliquent automatiquement :
```powershell
gpupdate /force
gpresult /r /scope computer
```

## 3. Politique de réplication des mots de passe (SRV-ADMIN, adm0)

```powershell
# Comptes autorisés en cache
Add-ADDomainControllerPasswordReplicationPolicy -Identity "SRV-DC-03" -AllowedList "GG_RODC_Atelier_Autorises"

# Comptes d'administration interdits en cache (Domain Admins, Enterprise Admins, etc. le sont déjà par défaut)
Add-ADDomainControllerPasswordReplicationPolicy -Identity "SRV-DC-03" -DeniedList "GG_ADM_T1_Serveurs", "GG_ADM_T2_Postes", "GG_ADM_HelpDesk", "Protected Users"

# Contrôle
Get-ADDomainControllerPasswordReplicationPolicy -Identity "SRV-DC-03" -Allowed | Select-Object Name
Get-ADDomainControllerPasswordReplicationPolicy -Identity "SRV-DC-03" -Denied  | Select-Object Name
```

Préremplir le cache pour un utilisateur de test de l'atelier, afin qu'il puisse se connecter même si le tunnel tombe :
```powershell
$u = (Get-ADUser "<utilisateur.atelier>").DistinguishedName
repadmin /rodcpwdrepl SRV-DC-03 SRV-DC-01 "$u"
Get-ADDomainControllerPasswordReplicationPolicyUsage -Identity "SRV-DC-03" -RevealedAccounts | Select-Object Name
```

## 4. Bascule des serveurs de l'atelier vers SRV-DC-03

| Machine | Réglage |
|---|---|
| SRV-DHCP-03 | `/etc/resolv.conf` : `nameserver 10.2.10.1` puis `nameserver 10.1.10.1`. `timesyncd` : `NTP=10.2.10.1`, puis `systemctl restart systemd-timesyncd` |
| SRV-BCK-02 | DNS 10.2.10.1 puis 10.1.10.1. Heure : `w32tm /config /manualpeerlist:10.2.10.1 /syncfromflags:manual /update` |
| SRV-FWL-2A | Domain Overrides neolink.internal vers 10.2.10.1 puis 10.1.10.1 (étape 03, partie 5) |
| Postes VLAN 80 | Déjà prévu par Kea (DNS 10.2.10.1 puis 10.1.10.1) |

Sur 2A, les règles TEMP de SERVEURS et BACKUP peuvent maintenant être retirées (étape 03).

## 5. Certificat LDAPS du RODC
Le modèle NeoLink-DC autorise l'inscription automatique des RODC (droits « RODC d'entreprise », réglés le 07/12). Le certificat arrive tout seul :
```powershell
certutil -pulse
Get-ChildItem Cert:\LocalMachine\My | Select-Object Subject, Issuer, NotAfter
```
Attendu, un certificat émis par NeoLink Issuing CA pour `srv-dc-03.neolink.internal`.

## 6. Tests

| Test | Depuis | Commande | Attendu |
|---|---|---|---|
| RODC reconnu | SRV-ADMIN | `Get-ADDomainController -Filter "IsReadOnly -eq `$true" \| Select-Object Name, Site, IPv4Address` | SRV-DC-03, Atelier, 10.2.10.1 |
| Réplication | SRV-ADMIN | `repadmin /showrepl srv-dc-03.neolink.internal` | Dernières tentatives réussies |
| Synthèse | SRV-ADMIN | `repadmin /replsummary` | Aucune erreur |
| Santé | SRV-DC-03 | `dcdiag /q` | Aucune sortie (aucune erreur) |
| Site | SRV-DC-03 | `nltest /dsgetsite` | Atelier |
| DNS | SRV-DC-03 | `Resolve-DnsName srv-files-01.neolink.internal -Server 127.0.0.1` | 10.1.10.30 |
| DNS Internet | SRV-DC-03 | `Resolve-DnsName www.debian.org -Server 127.0.0.1` | Une adresse |
| Heure | SRV-DC-03 | `w32tm /query /source` | Un DC du siège |
| Cache refusé | SRV-ADMIN | `Get-ADDomainControllerPasswordReplicationPolicyUsage SRV-DC-03 -RevealedAccounts` | Aucun compte adm* |
| Administration | SRV-ADMIN | `mstsc /v:srv-dc-03.neolink.internal` avec un compte Tier 0 | Connexion (règles R5 et A14) |

Démonstration utile pour la soutenance. Couper le tunnel (Status > IPsec > Disconnect sur 2A), puis montrer que l'utilisateur de test, dont le mot de passe est en cache, ouvre encore une session sur un poste de l'atelier.

## 7. À reporter ensuite
- DAT. SRV-DC-03 passe en « Réalisé », sites AD Siege et Atelier (figure GPO, s'ils y sont représentés), PRP décrite dans la partie AD.
- Fluent Bit sur SRV-DC-03 pour les événements de sécurité, avec la même configuration que DC-01 et DC-02 (TLS 6514, autorisé par AS5 et T10).
