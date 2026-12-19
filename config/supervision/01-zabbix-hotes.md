# Supervision Zabbix 8.0, mise en place des hôtes

Objectif. Superviser les serveurs et les pare-feu, avec des seuils adaptés. Les problèmes graves ouvrent automatiquement un ticket GLPI (procédure 02). Il n'y a pas d'e-mail, faute de serveur SMTP.

Choix techniques
- **Agents en mode actif.** C'est l'agent qui contacte le serveur Zabbix (10.1.10.40, TCP 10051), jamais l'inverse. Une seule règle de pare-feu par zone suffit, et les serveurs n'ouvrent aucun port d'écoute.
- **Enregistrement automatique.** Chaque agent annonce une métadonnée (`neolink-windows` ou `neolink-linux`). Zabbix crée alors l'hôte, le range dans son groupe et lui applique le bon modèle, sans saisie manuelle.
- **Pare-feu en SNMP v2c**, en lecture seule. pfSense ne propose pas SNMP v3 dans son service natif. La communauté n'est ouverte qu'à SRV-DOCKER.
- **Ping ICMP** sur tous les hôtes. Une machine éteinte lève un problème de gravité High, ce qui en fait la démonstration la plus simple pour le ticket GLPI.

| Hôte | Méthode | Modèles |
|---|---|---|
| SRV-DC-01, SRV-DC-02, SRV-SUBCA, SRV-FILES-01, SRV-FILES-02 | Agent 2 Windows, actif | Windows by Zabbix agent active, ICMP Ping |
| SRV-DC-03 (atelier) | Agent 2 Windows, actif | Windows by Zabbix agent active, ICMP Ping |
| SRV-DHCP-01, SRV-DHCP-02, SRV-PROXY, SRV-RSYSLOG | Agent 2 Linux, actif | Linux by Zabbix agent active, ICMP Ping |
| SRV-DHCP-03 (atelier) | Agent 2 Linux, actif | Linux by Zabbix agent active, ICMP Ping |
| SRV-DOCKER | Agent 2 en conteneur (déjà en place) | Linux by Zabbix agent, Docker by Zabbix agent 2 |
| SRV-FWL-1A, SRV-FWL-1B | SNMP v2c | PFSense by SNMP, ICMP Ping |

Les serveurs du VLAN 10 sont dans le même réseau que SRV-DOCKER, leurs flux ne traversent donc aucun pare-feu.

## 1. Règles de pare-feu

### 1.1 Aliases (1B, et 2A pour les deux premiers)
| Alias | Contenu |
|---|---|
| P_ZBX_ACTIF | 10051 |
| P_SNMP | 161 |
| H_DOCKER (2A, existe déjà) | 10.1.10.40 |

### 1.2 SRV-FWL-1B
| Interface | N° | Proto | Source | Destination | Port | Description |
|---|---|---|---|---|---|---|
| SERVEURS (avant S5) | S10 | UDP | H_DOCKER | This Firewall | P_SNMP | SNMP de 1B |
| SERVEURS (avant S5) | S11 | UDP | H_DOCKER | H_FWL_1A | P_SNMP | SNMP de 1A |
| SERVEURS (avant S5) | S12 | ICMP echo request | H_DOCKER | N_RFC1918 | | Ping de supervision |
| JOURNAUX (avant J4) | J5 | TCP | H_RSYSLOG | H_DOCKER | P_ZBX_ACTIF | Agent Zabbix de SRV-RSYSLOG |
| TRANSIT (avant T4) | T17 | TCP | N_SERVEURS_ATELIER | H_DOCKER | P_ZBX_ACTIF | Agents Zabbix de l'atelier |

### 1.3 SRV-FWL-1A
| Interface | N° | Proto | Source | Destination | Port | Description |
|---|---|---|---|---|---|---|
| TRANSIT (avant la règle de refus) | 1b | UDP | H_DOCKER | This Firewall | P_SNMP | SNMP depuis Zabbix |
| TRANSIT (avant la règle de refus) | 1c | ICMP echo request | H_DOCKER | This Firewall | | Ping de supervision |

Alias H_DOCKER à créer sur 1A (10.1.10.40).

### 1.4 SRV-FWL-2A
| Interface | N° | Proto | Source | Destination | Port | Description |
|---|---|---|---|---|---|---|
| SERVEURS (avant AS7) | AS9 | TCP | SERVEURS subnets | H_DOCKER | P_ZBX_ACTIF | Agents Zabbix vers le siège |
| IPsec (avant R8) | R9 | ICMP echo request | H_DOCKER | N_ATELIER | | Ping de supervision |

## 2. SNMP sur les pare-feu (1A et 1B)

Services > SNMP.
- Enable the SNMP Daemon, coché.
- Polling Port 161, System Location `Siege baie A` (sans accent ni virgule, un accent a fait planter la sauvegarde de pfSense), System Contact `IT NeoLink`.
- Read Community String : une chaîne aléatoire de 20 caractères, lettres et chiffres uniquement, sans symbole (pas `public`), identique sur 1A et 1B, conservée dans le coffre.
- SNMP Modules : laisser les modules par défaut (MibII, Netgraph, PF, Host Resources).
- Interface Binding : **SERVEURS** sur 1B, **TRANSIT** sur 1A.
- Save.

Le service ne répond qu'aux adresses autorisées par les règles S10, S11 et 1b.

## 3. Zabbix, préparation (https://zabbix.neolink.internal, adm1)

### 3.1 Macros globales (Administration > Macros)
| Macro | Valeur | Rôle |
|---|---|---|
| `{$ZABBIX.URL}` | `https://zabbix.neolink.internal` | Lien vers Zabbix dans les tickets |
| `{$SNMP_COMMUNITY}` | la communauté du §2 (type Secret text) | Lecture SNMP des pare-feu |

### 3.2 Groupes d'hôtes (Data collection > Host groups)
`NeoLink/Serveurs Windows`, `NeoLink/Serveurs Linux`, `NeoLink/Pare-feu`, `NeoLink/Atelier`.

### 3.3 Enregistrement automatique (Alerts > Actions > Autoregistration actions)

Action **Auto Windows**.
- Condition : Host metadata contains `neolink-windows`.
- Opérations : Add host, Add to host groups `NeoLink/Serveurs Windows`, Link templates `Windows by Zabbix agent active` et `ICMP Ping`.

Action **Auto Linux**.
- Condition : Host metadata contains `neolink-linux`.
- Opérations : Add host, Add to host groups `NeoLink/Serveurs Linux`, Link templates `Linux by Zabbix agent active` et `ICMP Ping`.

Pour l'atelier, ajouter une troisième action, placée avant les deux autres, avec la condition Host metadata contains `atelier`. Elle ajoute en plus le groupe `NeoLink/Atelier`.

Le ping ICMP utilise l'adresse de connexion de l'hôte. L'enregistrement automatique la renseigne avec l'adresse source de l'agent, ce qui convient.

## 4. Agents Windows (DC-01, DC-02, SUBCA, FILES-01, FILES-02, DC-03)

### 4.1 Récupérer le MSI
Sur un poste du VLAN IT (sortie par le proxy), télécharger **Zabbix agent 2, Windows, amd64, OpenSSL, MSI**, version 8.0 LTS, sur https://www.zabbix.com/download_agents. Le copier sur SRV-ADMIN dans `C:\Install\`.

### 4.2 Installation à distance depuis SRV-ADMIN (adm1 pour les serveurs Tier 1, adm0 pour les DC)

```powershell
$msi = Get-ChildItem C:\Install\zabbix_agent2-8.0*.msi | Select-Object -First 1
$serveurs = "SRV-DC-01","SRV-DC-02","SRV-SUBCA"   # Tier 0, en adm0 ; puis SRV-FILES-01, SRV-FILES-02 en adm1

foreach ($s in $serveurs) {
  $sess = New-PSSession -ComputerName "$s.neolink.internal"
  Copy-Item $msi.FullName -Destination "C:\Windows\Temp\" -ToSession $sess
  Invoke-Command -Session $sess -ArgumentList $msi.Name, $s -ScriptBlock {
    param($nom, $hote)
    $args = "/i C:\Windows\Temp\$nom /qn /l*v C:\Windows\Temp\zabbix-install.log " +
            "SERVER=10.1.10.40 SERVERACTIVE=10.1.10.40 HOSTNAME=$hote " +
            "HOSTMETADATA=neolink-windows ENABLEPATH=1"
    Start-Process msiexec.exe -ArgumentList $args -Wait
    Get-Service "Zabbix Agent 2" | Select-Object Status, StartType
  }
  Remove-PSSession $sess
}
```
Pour SRV-DC-03, même commande avec `HOSTMETADATA=neolink-windows-atelier`, le câble avec l'atelier étant branché.

Comme les agents sont actifs, aucun port n'est à ouvrir pour Zabbix sur le pare-feu Windows des serveurs. Il faut en revanche autoriser le ping, que Windows refuse par défaut, et seulement depuis SRV-DOCKER :
```powershell
Invoke-Command -ComputerName SRV-DC-01.neolink.internal, SRV-DC-02.neolink.internal, SRV-SUBCA.neolink.internal -ScriptBlock {
  Enable-NetFirewallRule -Name "FPS-ICMP4-ERQ-In"
  Set-NetFirewallRule -Name "FPS-ICMP4-ERQ-In" -RemoteAddress 10.1.10.40
}
```
Même commande pour SRV-FILES-01 et 02 (adm1) et SRV-DC-03. Plus propre et durable, la même règle peut être ajoutée à la GPO C_Serveurs_Socle (pare-feu Windows, règle prédéfinie « Partage de fichiers et d'imprimantes (Demande d'écho - Trafic entrant ICMPv4) », étendue 10.1.10.40).

## 5. Agents Linux (DHCP-01, DHCP-02, PROXY, RSYSLOG, DHCP-03)

Le paquet Debian suffit. Un agent 7.0 est compatible avec un serveur 8.0.
```bash
sudo apt install -y zabbix-agent2      # au siège, apt passe déjà par le proxy
sudo tee /etc/zabbix/zabbix_agent2.d/neolink.conf >/dev/null <<CONF
Server=10.1.10.40
ServerActive=10.1.10.40
Hostname=$(hostname -s | tr a-z A-Z)
HostMetadata=neolink-linux
CONF
sudo systemctl enable --now zabbix-agent2
sudo systemctl restart zabbix-agent2
sudo tail -n 20 /var/log/zabbix/zabbix_agent2.log
```
Le nom est repris automatiquement du serveur, en majuscules. Vérifier avec `grep Hostname /etc/zabbix/zabbix_agent2.d/neolink.conf`. Sur SRV-DHCP-03, mettre `HostMetadata=neolink-linux-atelier`.

Si le fichier principal `/etc/zabbix/zabbix_agent2.conf` contient déjà `Server=`, `ServerActive=` ou `Hostname=`, commenter ces lignes pour éviter les doublons. Un doublon empêche le démarrage.

## 6. Pare-feu dans Zabbix (Data collection > Hosts > Create host)

| Champ | SRV-FWL-1B | SRV-FWL-1A |
|---|---|---|
| Host name | SRV-FWL-1B | SRV-FWL-1A |
| Templates | PFSense by SNMP, ICMP Ping | PFSense by SNMP, ICMP Ping |
| Host groups | NeoLink/Pare-feu | NeoLink/Pare-feu |
| Interfaces | SNMP, 10.1.10.254, port 161, SNMPv2, community `{$SNMP_COMMUNITY}` | SNMP, 10.255.255.253, port 161, SNMPv2, community `{$SNMP_COMMUNITY}` |

## 6 bis. Disponibilité de la PKI (SRV-SUBCA)

En plus de l'agent, deux contrôles propres à l'AC, à créer sur l'hôte SRV-SUBCA (Data collection > Hosts > SRV-SUBCA).
- **Service de l'AC.** Le modèle Windows découvre déjà le service `CertSvc` (Services de certificats Active Directory). S'il s'arrête, un problème Average apparaît.
- **Publication de la CRL.** Web scenario `CRL NeoLink`, une étape vers `http://pki.neolink.internal/pki/NeoLink%20Issuing%20CA.crl` (adapter au nom exact du fichier publié), code attendu 200. Déclencheur en **High** si l'étape échoue deux fois de suite : sans CRL joignable, LDAPS et HTTPS peuvent être refusés sur tout le réseau.

## 7. Seuils

Les modèles officiels apportent déjà les déclencheurs utiles. On ajuste leurs seuils par macros, au niveau des groupes d'hôtes ou des modèles (Data collection > Templates > modèle > Macros).

| Mesure | Avertissement | Grave (High) | Macro |
|---|---|---|---|
| Processeur | 80 % pendant 5 min | | `{$CPU.UTIL.CRIT}` = 80 |
| Mémoire | 85 % | 95 % | `{$MEMORY.UTIL.MAX}` = 85 |
| Espace disque | 80 % | 90 % | `{$VFS.FS.PUSED.MAX.WARN}` = 80, `{$VFS.FS.PUSED.MAX.CRIT}` = 90 (Linux) ; `{$VFS.FS.PUSED.MAX.WARN}`, `{$VFS.FS.PUSED.MAX.CRIT}` (Windows) |
| Hôte injoignable | | Pas de réponse au ping pendant 3 min | modèle ICMP Ping |
| Agent muet | | Pas de données depuis 3 min | modèle de l'agent, `{$AGENT.NODATA_TIMEOUT}` = 3m |
| Service Windows automatique arrêté | Average | | modèle Windows (NTDS, DNS, DFSR, Netlogon...) |
| Interface de pare-feu coupée | Average | | modèle PFSense |

Seuls les problèmes **High** et **Disaster** ouvrent un ticket GLPI. Les autres restent visibles dans le tableau de bord.

## 8. Tableau de bord

Dashboards > Create dashboard `NeoLink`, avec ces widgets :
- Problems, avec une gravité minimale Warning ;
- Host availability ;
- Graph de la charge processeur des DC ;
- Top hosts par espace disque utilisé.

## 9. Tests

| Test | Attendu |
|---|---|
| Monitoring > Hosts | Tous les hôtes présents, icône ZBX verte (agents) ou SNMP verte (pare-feu) |
| Latest data d'un DC | Valeurs processeur, mémoire, disques, services |
| Arrêt de SRV-FILES-02 | Problème « Unavailable by ICMP ping » (High) en moins de 3 minutes, puis résolution au redémarrage |
| Arrêt du service DFSR sur SRV-FILES-02 | Problème Average, sans ticket |
