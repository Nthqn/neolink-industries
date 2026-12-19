# NeoLink Industries · IT system redesign

Redesign of the IT system of an industrial company that grew from 20 to 75 people across a head office and a remote workshop. The project covers the target architecture, a working lab that proves the technical choices fit together, and the operating scripts.

Group project for the CESI engineering programme (FISA Informatique, UE 5.2, 2026), presented to a jury with a live demo. The full technical architecture document (DAT, in French) is in [`docs/`](docs/DAT-NeoLink-Industries.pdf) (PDF, 57 pages, with a [Markdown version](docs/DAT.md)).

![Head office architecture](diagrams/phy-2-siege-coeur.png)

## At a glance

| | |
|---|---|
| **Sites** | Head office (65 users) and workshop (10 users), linked by an IPsec site-to-site tunnel |
| **Network** | One /16 per site, VLANs per department, two filtering layers at the head office (perimeter and internal pfSense, CARP pairs in the target design) |
| **Identity** | Active Directory on Windows Server 2025, tiered administration model (Tier 0/1/2), AGDLP groups, read-only DC at the workshop |
| **Policies** | 15 GPOs: security baseline, LAPS, tier restrictions, audit, Defender with ASR rules, drive mapping, folder redirection |
| **PKI** | Two-tier PKI (offline root, issuing CA), certificates for LDAPS, HTTPS and VPN clients |
| **Remote access** | OpenVPN for remote workers, certificate plus AD account checked over LDAPS, access granted by AD group |
| **Files** | DFS Namespaces and DFS Replication, NTFS rights through AGDLP, FSRM ransomware screening |
| **Operations** | Zabbix 8 and GLPI 11 on Docker, critical alerts open GLPI tickets automatically, 10 admin scripts |
| **Backup** | Veeam 3-2-1-1-0: incremental every 4 h for critical data, weekly synthetic full, off-site copy at the workshop, offline LTO tapes |

## The lab

The lab runs on VMware Workstation across two PCs connected by an Ethernet cable that stands in for the Internet. It keeps the target design's names, addresses, GPOs, groups and firewall rules, so that every building block is tested against the others (pfSense and OpenVPN against AD over LDAPS, Zabbix with GLPI, Kea DHCP in high availability, RODC through IPsec). Simplifications are listed in the DAT ("Périmètre de la maquette").

![Workshop architecture](diagrams/phy-4-atelier.png)

## Key design decisions

- **One source of truth.** OUs follow departments, GPOs target OUs and groups, VLANs mirror the same split, and every tool (pfSense, OpenVPN, Zabbix, GLPI) authenticates against AD over LDAPS. An arrival or a departure is handled by changing groups, never firewall rules or ACLs.
- **Tiered administration.** Each admin has one account per tier, and a GPO denies logon on a lower tier. All administration goes through a single jump server.
- **Default deny everywhere.** A workstation, even in IT, never talks directly to a server. Every rule set ends with a logged deny.
- **Workshop that works offline.** A read-only DC and a local DHCP server keep the workshop running if the link to the head office goes down.
- **Room to grow.** One host can carry every VM of the head office, so the cluster absorbs twice the headcount without new hardware. A new site follows the workshop model.

## Repository contents

```
docs/
  DAT-NeoLink-Industries.pdf  Technical architecture document (French, PDF)
  DAT.md            Same document in Markdown
  images/           Diagrams used in the document
diagrams/
  *.png             Physical and logical architecture
  *.drawio          Editable network diagrams (draw.io)
scripts/            10 administration scripts (PowerShell and Bash)
config/             Build procedures and configuration, by component
  ad/               OUs, accounts, tiering, GPOs, LAPS, audit
  pfsense/          Aliases, rules, certificates, failover
  pki/              Root and issuing CA setup, certificate templates
  files/            DFS, NTFS rights, FSRM, VSS
  dhcp/             Kea DHCP in high availability
  docker/           Zabbix and GLPI stack, HTTPS, LDAPS, backups
  supervision/      Zabbix hosts, GLPI ticket webhook, dashboard
  vpn/              OpenVPN remote access
  atelier/          Workshop site: firewall, IPsec, RODC, DHCP, backup
  journaux/         Log forwarding
```

## Administration scripts

| Script | Purpose |
|---|---|
| `01-New-NeoUser.ps1` | Create accounts from the HR CSV, in the right OU and department group |
| `02-Disable-NeoUser.ps1` | Departure: remove groups, disable and archive the account, revoke certificates |
| `03-New-NeoGroupsDL.ps1` | Create and fill AGDLP domain local groups from the rights matrix |
| `04-Set-NeoNtfsAcl.ps1` | Apply NTFS rights from the same matrix, with a dry-run mode |
| `05-Get-NeoInactiveAccounts.ps1` | List inactive accounts |
| `06-Get-NeoPrivilegedReport.ps1` | Report on privileged group membership |
| `07-Get-NeoCertExpiry.ps1` | Certificates expiring in the next 30 days |
| `08-Get-NeoVeeamStatus.ps1` | Status of the last Veeam jobs |
| `09-backup_docker.sh` | Back up the Zabbix and GLPI databases and volumes |
| `10-update_debian.sh` | Update the Debian servers |

All names, addresses and accounts belong to a fictional company. No passwords, keys or tokens are stored in this repository: scripts prompt for them at run time.

---

© Nathan LALLIER · [nathan-lallier.com](https://nathan-lallier.com/projets/neolink-industries)
