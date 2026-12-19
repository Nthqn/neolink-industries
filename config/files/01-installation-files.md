# SRV-FILES-01 / SRV-FILES-02, étape 1 : installation et socle

| | SRV-FILES-01 | SRV-FILES-02 |
| --- | --- | --- |
| Rôle | Principal (cible DFS prioritaire, membre principal DFS-R) | Secours |
| IP | 10.1.10.30/24 | 10.1.10.31/24 |
| GW / DNS | 10.1.10.254 / 10.1.10.1, 10.1.10.2 | idem |
| OU | Serveurs\Tier 1 | Serveurs\Tier 1 |

## 1. VM (VMware)
- Windows Server 2025 Standard, **Server Core**, 2 vCPU, 2 Go RAM, réseau VLAN 10
- Disque 1 : 60 Go (système, C:)
- Disque 2 : 100 Go dynamique (données, D:)
- VM Options > VMware Tools : décocher « Synchronize guest time with host »
- RAID 6 : propriété du contrôleur RAID du serveur physique (Livrable). Dans la VM, un seul disque virtuel de données. Pas de RAID logiciel dans la VM (Storage Spaces parité double exige plus de disques et n'apporte rien sur un seul datastore).

## 2. Socle (console, PowerShell : option 15 de sconfig)
```powershell
Rename-Computer -NewName SRV-FILES-01 -Restart
```
Après redémarrage :
```powershell
$if = (Get-NetAdapter | Where-Object Status -eq Up | Select-Object -First 1).Name
New-NetIPAddress -InterfaceAlias $if -IPAddress 10.1.10.30 -PrefixLength 24 -DefaultGateway 10.1.10.254
Set-DnsClientServerAddress -InterfaceAlias $if -ServerAddresses 10.1.10.1,10.1.10.2
Disable-NetAdapterBinding -Name $if -ComponentID ms_tcpip6
Set-TimeZone -Id "Romance Standard Time"
Resolve-DnsName srv-dc-01.neolink.internal
Add-Computer -DomainName neolink.internal -OUPath "OU=Tier 1,OU=Serveurs,OU=NEOLINK,DC=neolink,DC=internal" -Credential NEOLINK\adm0-nlallier -Restart
```
(SRV-FILES-02 : nom et IP .31)

## 3. Disque de données
Si D: est déjà prise (lecteur DVD de l'ISO), la déplacer en E: d'abord :
```powershell
Get-CimInstance Win32_Volume -Filter "DriveType=5" | Set-CimInstance -Property @{DriveLetter='E:'}
```
```powershell
Get-Disk | Where-Object PartitionStyle -eq RAW |
  Initialize-Disk -PartitionStyle GPT -PassThru |
  New-Partition -DriveLetter D -UseMaximumSize |
  Format-Volume -FileSystem NTFS -NewFileSystemLabel Donnees -AllocationUnitSize 4096 -Confirm:$false
```
NTFS (et non ReFS) : FSRM, quotas, déduplication et ABE sont pleinement supportés.

## 4. Rôles
```powershell
Install-WindowsFeature FS-FileServer, FS-DFS-Namespace, FS-DFS-Replication, FS-Resource-Manager -IncludeManagementTools
```

## 5. Contrôles (depuis SRV-ADMIN)
Après la jonction, les serveurs sont en Tier 1 : `C_Serveurs_Socle` refuse les comptes Tier 0. Se connecter (console, RDP, PowerShell distant) avec **adm1-nlallier**. Sur SRV-ADMIN : `$c = Get-Credential NEOLINK\adm1-nlallier` puis `-Credential $c` sur Invoke-Command / Enter-PSSession.
```powershell
w32tm /stripchart /computer:SRV-FILES-01.neolink.internal /samples:1 /dataonly   # ou Invoke-Command { w32tm /query /source }
Invoke-Command SRV-FILES-01, SRV-FILES-02 -Credential $c { gpupdate /force | Out-Null; (Get-WindowsFeature FS-*,RSAT-DFS* | Where-Object Installed).Name; Get-Volume D }
Add-ADGroupMember GG_PKI_Serveurs SRV-FILES-01$, SRV-FILES-02$
```
Après l'ajout au groupe PKI : redémarrer les deux serveurs (certificat NeoLink-Serveur via autoenroll).
Sur SRV-ADMIN : `Install-WindowsFeature RSAT-DFS-Mgmt-Con, RSAT-FSRM-Mgmt` pour les consoles DFS et FSRM.
