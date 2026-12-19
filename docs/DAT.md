---
titre: "Dossier d'Architecture Technique"
sous_titre: "NeoLink Industries, refonte du système d'information"
projet: "NeoLink Industries"
date_revision: "18/12/2026"
version: "1.0"
auteur: "Nathan LALLIER et deux coéquipiers, CESI FISA Informatique, UE 5.2"
---

# Introduction

## Contexte et présentation de l'entreprise

NeoLink Industries conçoit et maintient des équipements industriels connectés. Portée par une croissance soutenue, elle est passée en quelques années d'une vingtaine à près de 75 collaborateurs, répartis sur deux implantations.

- **Le siège** accueille 65 collaborateurs. Il regroupe la Direction, les Ressources Humaines, la Comptabilité, le Commerce, le Bureau d'Études, le Support Technique et le service Informatique.
- **L'atelier**, situé à distance, accueille 10 collaborateurs dédiés à la production et aux tests.

Cette croissance s'est accompagnée d'un empilement de solutions déployées au fil des besoins, sans vision globale de l'administration ni de la sécurité. Des pertes de fichiers, des responsabilités administratives floues et des pannes découvertes par les utilisateurs ont conduit la direction à confier la refonte complète du système d'information à CESITECH.

## État des lieux de l'existant

L'infrastructure reposait sur un réseau local unique, sans segmentation.

| Domaine | Situation constatée | Risque |
| --- | --- | --- |
| Serveurs | Un seul Windows Server 2019 portant AD, DNS et DHCP | Point de défaillance unique |
| Identités | Privilèges excessifs, groupes non documentés, droits nominatifs | Perte de maîtrise des accès |
| Données | NAS, fichiers dispersés sur les postes et des clouds personnels | Fuite et perte de données |
| Sauvegarde | Disque externe local, ni externalisation ni test | Reprise incertaine |
| Sécurité | Ni pare-feu dédié, ni DMZ, ni VPN | Exposition et propagation latérale |
| Supervision | Aucune, pannes signalées par les utilisateurs | Détection tardive |
| Automatisation | Tâches manuelles, non standardisées | Erreurs, perte de temps |

Le volume à prendre en charge est estimé à 1 To de données partagées, 5 Go par utilisateur et environ 100 Go de données techniques produites par le Bureau d'Études.

## Expression du besoin

La direction attend une infrastructure administrable, sécurisée, résiliente, supervisée, ouverte au télétravail et documentée. Les données doivent être centralisées, les droits organisés par service, les accès tracés, et les services critiques ne doivent plus dépendre d'un seul serveur.

## Objet et organisation du document

Ce Dossier d'Architecture Technique (DAT) décrit l'architecture **telle qu'elle est réalisée** sur la maquette, justifie chaque choix au regard des besoins et des risques, et sert de référentiel pour l'exploitation.

Les éléments non encore réalisés sur la maquette sont marqués **[Prévu]**.

# Cadrage

## Exigences et réponses retenues

![Exigences de la direction et briques techniques retenues](images/exigences.png){width=17cm}

## Contraintes

- **Continuité de service.** La migration ne doit pas interrompre durablement l'activité, en particulier la production de l'atelier.
- **Multisite.** L'atelier doit rester fonctionnel si le lien avec le siège tombe.
- **Microsoft 365.** Office, Teams et la messagerie restent en service et cohérents avec l'annuaire local.
- **Budget.** Une PME de 75 personnes. Les solutions libres sont retenues dès qu'elles offrent un service équivalent (pfSense, Kea, Zabbix, GLPI, Squid, Rsyslog).
- **Conformité.** Les données RH et comptables imposent un cloisonnement strict et une traçabilité des accès (RGPD).

## Périmètre de la maquette

La maquette tourne sur VMware Workstation, sur le poste d'un membre de l'équipe. Pour tenir dans la mémoire disponible, seuls les VLANs Serveurs (10), Backup (11), Journaux (12), Direction (20), RH (30), IT (90) et Administration (100) sont montés. Les règles des autres VLANs sont décrites dans ce document et suivent le même modèle. Le site atelier tourne sur un second PC, relié au premier par un câble Ethernet qui joue le rôle d'Internet (réseau 203.0.113.0/24, SRV-FWL-1A en .2 et SRV-FWL-2A en .10). L'atelier sort sur Internet directement par un second accès, sans proxy, pour simplifier la maquette. Le poste nomade est prévu sur un troisième PC. Faute de mémoire au siège, la maquette n'a qu'un serveur de sauvegarde, SRV-BCK-02 à l'atelier, qui sauvegarde aussi les serveurs du siège à travers le tunnel IPsec.

# Architecture générale

## Vue d'ensemble

L'architecture repose sur un principe simple. Chaque usage a sa zone, et toute communication entre zones traverse un pare-feu qui n'autorise que les flux nécessaires.

![Zones de sécurité et interconnexions](images/zones.png){width=17cm}

- **SRV-FWL-1A** porte le périmètre du siège. Il fait la traduction d'adresses vers Internet, héberge la DMZ, le WiFi invité, le VPN nomade et le tunnel IPsec vers l'atelier.
- **SRV-FWL-1B** est la passerelle de tous les VLANs internes et filtre les échanges entre eux. Il est relié à 1A par un lien de transit, en /30 sur la maquette et en /29 dans la cible.
- **SRV-FWL-2A** porte le périmètre et le filtrage de l'atelier.

Le double pare-feu au siège fait qu'une compromission du périmètre ne donne pas accès aux VLANs internes, puisque 1A ne connaît le réseau interne que par une route vers 1B.

Les schémas réseau logique et physique sont en annexe A.

## Segmentation et adressage

Chaque site dispose d'un /16 (10.1.0.0/16 au siège, 10.2.0.0/16 à l'atelier), ce qui simplifie le routage IPsec. Le troisième octet reprend le numéro de VLAN et la passerelle est toujours en .254. Un VLAN parking (666) reçoit les ports inutilisés et un VLAN natif (999) les trunks, pour qu'aucun port libre ou trame non étiquetée n'atteigne un VLAN utile.

| VLAN | Usage | Siège | Atelier |
| --- | --- | --- | --- |
| 10 | Serveurs | 10.1.10.0/24 | 10.2.10.0/24 |
| 11 | Sauvegarde | 10.1.11.0/24 | 10.2.11.0/24 |
| 12 | Journaux | 10.1.12.0/24 | |
| 20 à 70 | Direction, RH, Compta, Commerce, B. Études, S. Technique | 10.1.20.0/24 à 10.1.70.0/24 | |
| 80 | Atelier | | 10.2.80.0/24 |
| 90 | Informatique | 10.1.90.0/24 | |
| 100 | Administration | 10.1.100.0/24 | 10.2.100.0/24 |
| 160, 170 | Imprimantes, WiFi professionnel | 10.1.160.0/24, 10.1.170.0/24 | 10.2.160.0/24, 10.2.170.0/24 |
| 200 | WiFi invité (sur 1A) | 192.168.200.0/24 | |

Hors VLAN, la DMZ utilise 172.16.1.0/24, le VPN nomade 10.1.250.0/24 et le transit 10.255.255.252/30, élargi en 10.255.255.248/29 dans la cible pour accueillir les paires de pare-feux. Le plan complet des serveurs, équipements et plages DHCP est en annexe A.

## Serveurs réalisés

Tous les serveurs Windows sont en Windows Server 2025, en Server Core sauf SRV-ADMIN. Les serveurs Linux sont en Debian 13.

| Serveur | Adresse | Rôle | État |
| --- | --- | --- | --- |
| SRV-DC-01, SRV-DC-02 | 10.1.10.1, .2 | AD DS, DNS, catalogue global, FSMO sur DC-01 | Réalisé |
| SRV-ROOTCA | Aucune carte réseau | AC racine hors ligne | Réalisé |
| SRV-SUBCA | 10.1.10.11 | AC émettrice, publication HTTP des CRL | Réalisé |
| SRV-DHCP-01, SRV-DHCP-02 | 10.1.10.20, .21 | Kea 2.6 en haute disponibilité | Réalisé |
| SRV-FILES-01, SRV-FILES-02 | 10.1.10.30, .31 | Fichiers, DFS-N, DFS-R, FSRM, VSS | Réalisé |
| SRV-DOCKER | 10.1.10.40 | Zabbix 8.0 LTS et GLPI 11 sous Docker | Réalisé (supervision en cours) |
| SRV-PROXY | 10.1.10.50 | Squid 6.13, proxy d'accès Internet authentifié | Réalisé |
| SRV-RSYSLOG | 10.1.12.1 | Centralisation des journaux (rsyslog, TLS 6514) | Réalisé |
| SRV-DC-OT | À définir | Forêt `neolink-atelier.internal` (atelier) | **[Prévu]** |
| SRV-ADMIN | 10.1.100.1 | Rebond d'administration | Réalisé |
| SRV-DC-03 | 10.2.10.1 (atelier) | RODC, DNS et catalogue global, site AD Atelier | Réalisé |
| SRV-DHCP-03 | 10.2.10.20 (atelier) | Kea 2.6, étendue du VLAN 80 relayée par SRV-FWL-2A | Réalisé |
| SRV-FWL-1A, SRV-FWL-1B | Transit et .254 | Pare-feu pfSense | Réalisé (un nœud chacun, paires CARP en cible) |
| SRV-FWL-2A | .254 des VLAN de l'atelier | Pare-feu pfSense de l'atelier, tunnel IPsec | Réalisé |
| SRV-BCK-01 | 10.1.11.1 | Veeam Backup & Replication | Décrit, non monté |
| SRV-BCK-02 | 10.2.11.1 (atelier) | Veeam Backup & Replication, seul serveur de sauvegarde de la maquette | **[Prévu]** |

Zabbix et GLPI partagent un même hôte Docker (voir partie Supervision).

## Virtualisation

**Cible.** Les serveurs sont virtualisés sur deux hôtes Hyper-V au siège (un par baie) et un hôte à l'atelier. Les paires redondées (DC, DHCP, fichiers) sont réparties sur les deux hôtes du siège, ce qui reproduit la séparation physique en deux baies A et B. L'édition Datacenter de Windows Server autorise un nombre illimité de machines virtuelles Windows sur un hôte dont tous les cœurs sont licenciés, ce qui couvre la vingtaine de serveurs prévus.

**Pourquoi Hyper-V plutôt que Proxmox VE.** Les deux conviennent techniquement, et Veeam sauvegarde les machines Proxmox depuis sa version 12.2. Hyper-V est retenu pour trois raisons.

- **Aucun coût supplémentaire.** Les licences Windows Server Datacenter sont dues quel que soit l'hyperviseur, dès qu'il héberge des serveurs Windows. Hyper-V est inclus dans ces licences, Proxmox n'apporte donc pas d'économie sur ce point.
- **Une seule compétence.** L'équipe administre déjà Windows, PowerShell et l'AD. Le cluster de basculement Hyper-V se gère avec les mêmes outils et les mêmes comptes Tier 0.
- **Haute disponibilité à deux nœuds.** Un cluster Hyper-V fonctionne avec deux hôtes et un simple témoin, hébergé dans le cloud (voir Dimensionnement). Proxmox demande trois votants (deux hôtes et un QDevice) pour son quorum.

Proxmox reste une alternative crédible si NeoLink privilégie l'open source et accepte un troisième votant.

**Justification.** La virtualisation divise le nombre de serveurs physiques par sept, réduit la consommation et la place en baie, et permet de restaurer une machine complète depuis une sauvegarde Veeam en quelques dizaines de minutes. Elle permet aussi d'éteindre SRV-ROOTCA en dehors de ses rares usages sans matériel dédié. La contrepartie est qu'une panne d'hôte arrête plusieurs serveurs, d'où la répartition des rôles redondés sur deux hôtes.

**Maquette.** VMware Workstation, un vmnet par VLAN, la synchronisation horaire des VMware Tools désactivée sur toutes les machines (elle écrasait l'heure du domaine au démarrage).

# Services d'infrastructure

## Active Directory

### Forêt, domaine et contrôleurs

L'entreprise dispose d'une forêt et d'un domaine uniques, **neolink.internal**, au niveau fonctionnel Windows Server 2025. Un seul domaine suffit pour 75 utilisateurs et une seule équipe informatique. L'isolation passe par les OU, les groupes et les tiers. Le suffixe `.internal` est réservé par l'ICANN à l'usage privé et ne peut entrer en conflit avec un nom public.

- **SRV-DC-01 et SRV-DC-02** sont inscriptibles, catalogues globaux et serveurs DNS intégrés à l'AD. Les cinq rôles FSMO sont sur DC-01, DC-02 est désigné en secours.
- **SRV-DC-03** est un contrôleur en lecture seule (RODC) à l'atelier, avec DNS et catalogue global. Il authentifie les utilisateurs localement si le tunnel tombe. Sa politique de réplication des mots de passe n'autorise en cache que le groupe `GG_RODC_Atelier_Autorises` (comptes et postes de l'atelier) et refuse explicitement tous les groupes d'administration et Protected Users. Un vol de ce serveur n'expose donc aucun compte privilégié.
- **Sites AD.** Deux sites, Siege (10.1.0.0/16) et Atelier (10.2.0.0/16), reliés par un lien répliqué toutes les 15 minutes. Les postes de l'atelier s'adressent d'abord à SRV-DC-03.
- **DNS.** Zones intégrées à l'AD et répliquées entre DC. Les DC transfèrent les requêtes externes à 1.1.1.1 et 9.9.9.9, seuls serveurs autorisés à interroger Internet en DNS.
- **Temps.** DC-01, émulateur PDC, se synchronise sur `fr.pool.ntp.org`. Tous les autres équipements, pfSense compris, se synchronisent sur les DC. Un écart de plus de cinq minutes bloque Kerberos, problème rencontré et corrigé pendant la réalisation.

### Relations d'approbation

Une seule forêt ne nécessite aucune approbation. L'activité de NeoLink apporte cependant un cas d'usage réel. Les équipements industriels testés ou revenus de chez les clients en maintenance ne sont pas des machines de confiance et ne doivent pas rejoindre le domaine de l'entreprise.

**Choix retenu.** Une forêt séparée `neolink-atelier.internal`, dédiée aux bancs de test de l'atelier, avec un VLAN propre derrière SRV-FWL-2A. La forêt OT approuve la forêt NEOLINK en sens unique, avec authentification sélective limitée au groupe des techniciens habilités. Les techniciens se connectent aux bancs avec leur compte habituel, et aucun compte ou machine de la forêt OT ne peut accéder aux ressources de l'entreprise. Ce modèle de forêt dédiée à un environnement moins fiable est celui que recommande Microsoft pour isoler un périmètre de sécurité.

**Pourquoi pas `atelier.neolink.internal`.** Ce nom est techniquement possible, mais il est inclus dans l'espace de noms de la forêt principale. Microsoft documente des conflits de routage des suffixes de noms et des échecs Kerberos lorsque des noms de forêts se chevauchent dans des approbations de forêts. Un espace de noms distinct, toujours sous le suffixe réservé `.internal`, évite ce risque.

### Unités d'organisation

![Arborescence des OU](images/Arborescence-AD.png){width=15cm}

L'OU racine NEOLINK évite les conteneurs par défaut, qui ne reçoivent pas de GPO. Une OU par service reflète l'organigramme et permet de séparer les GPO utilisateur et ordinateur. Les OU Administration, Comptes Service, Comptes Désactivés, Groupes et Serveurs isolent les objets qui n'appartiennent pas à un service.

### Modèle d'administration en tiers

Un attaquant qui compromet une machine récupère en mémoire les identifiants des administrateurs qui s'y sont connectés. Si l'un d'eux est administrateur du domaine, tout le SI tombe. Le tiering coupe ce chemin en interdisant à un compte de se connecter sur un niveau inférieur au sien.

![Tiers d'administration et chemin d'accès](images/tiering.png){width=17cm}

- Chaque administrateur a un compte standard pour la bureautique et un compte par tier qu'il administre.
- Toute administration passe par SRV-ADMIN. Les postes IT n'ont accès qu'au RDP de ce serveur, et lui seul administre les serveurs et les pare-feu.
- SRV-ROOTCA est un actif Tier 0 mais n'est pas membre du domaine. Aucun compte `adm0` ne peut s'y connecter. Elle s'administre uniquement en console, avec un compte local dont le mot de passe est au coffre.
- Les comptes Tier 0 sont dans le groupe Protected Users. L'administrateur intégré est renommé et réservé au secours.
- Pour limiter la gêne au quotidien, la GPO `U_Raccourcis_Admin` dépose sur SRV-ADMIN les raccourcis des consoles adaptés au tier de l'administrateur connecté.

### Délégations

Les délégations sont posées sur des groupes, jamais sur des comptes nominatifs.

- `GG_ADM_T1_Serveurs` administre les serveurs membres, lit les mots de passe LAPS des serveurs, gère les espaces de noms et la réplication DFS. La réplication DFS-R écrit sous les objets ordinateur des serveurs de fichiers, ce qui a nécessité une délégation complémentaire sur ces deux objets.
- `GG_ADM_T2_Postes` administre les postes et lit leurs mots de passe LAPS.
- `GG_ADM_HelpDesk` réinitialise les mots de passe des utilisateurs.

### Comptes et groupes

| Objet | Convention | Exemple |
| --- | --- | --- |
| Utilisateur | `prenom.nom` | `marie.durand` |
| Administrateur | `adm<tier>-<initiale><nom>` | `adm1-nlallier` |
| Compte de service | `svc-<application>` | `svc-pfsense` |
| Groupe global métier | `GG_<Service>` | `GG_Compta` |
| Groupe d'administration | `GG_ADM_<Tier>_<Périmètre>` | `GG_ADM_T1_Serveurs` |
| Groupe de domaine local | `DL_<Dossier>_<RW, RO ou T>` | `DL_Comptabilite_RW` |
| GPO | `C_` ordinateur, `U_` utilisateur | `C_Socle_Securite` |
| Alias pfSense | `H_` hôte, `N_` réseau, `P_` port | `H_DC`, `P_AD_CLIENT_TCP` |

Les droits suivent la méthode AGDLP. Les comptes sont membres de groupes globaux métier, eux-mêmes membres de groupes de domaine local qui portent seuls les permissions. Une arrivée ou un départ ne touche ainsi qu'une appartenance, jamais une ACL.

![Exemple de chaîne AGDLP pour la Comptabilité](images/agdlp.png){width=17cm}

### Politique de mots de passe

- **Default Domain Policy.** 12 caractères minimum, historique de 24, complexité, verrouillage de 15 minutes après 5 échecs.
- **PSO_Admins**, stratégie affinée appliquée aux groupes d'administration. 16 caractères, verrouillage de 30 minutes après 3 échecs, changement tous les 90 jours.
- **Windows LAPS.** Chaque administrateur local a un mot de passe unique de 15 caractères, changé tous les 30 jours et stocké dans l'AD.
- **Comptes de service.** Mot de passe aléatoire de 32 caractères conservé dans le coffre-fort de mots de passe, aucun droit au-delà de la lecture de l'annuaire.

## DHCP

Le DHCP n'est pas porté par les contrôleurs de domaine. Les administrateurs DHCP pourraient sinon modifier des enregistrements DNS sensibles, ce qui en ferait des administrateurs de fait du Tier 0. Deux serveurs Debian portent Kea 2.6, successeur d'ISC DHCP, en haute disponibilité par partage de charge. Les postes ne voient jamais les serveurs DHCP directement. SRV-FWL-1B relaie leurs requêtes.

![Distribution DHCP par relais et haute disponibilité Kea](images/dhcp.png){width=15cm}

Chaque étendue distribue la passerelle .254 du VLAN, les deux DC comme serveurs DNS et le suffixe `neolink.internal`. Le test de bascule (arrêt de DHCP-01, baux servis par DHCP-02 en mode partner-down) a été validé.

## Stratégies de groupe

Une GPO par thème, liée au plus près de sa cible. La Default Domain Policy ne porte que les mots de passe. Le socle de sécurité est lié à la racine en mode appliqué, pour qu'aucune GPO inférieure ne puisse le contourner.

![Liaison des GPO dans l'arborescence](images/gpo.png){width=17cm}

| GPO | Catégorie | Contenu | État |
| --- | --- | --- | --- |
| Default Domain Policy + PSO_Admins | Sécurité | Mots de passe et verrouillage | Réalisé |
| C_Socle_Securite [appliquée] | Sécurité | Pare-feu Windows actif, SMBv1, LLMNR et Invité désactivés | Réalisé |
| C_LAPS | Sécurité | Mot de passe administrateur local unique | Réalisé |
| C_Serveurs_Socle | Sécurité | RDP réservé à GG_ADM_T1_Serveurs, Tier 0 refusé | Réalisé |
| C_Restriction_Tiers_Postes | Sécurité | Comptes Tier 0 et Tier 1 refusés sur les postes | Réalisé |
| C_RDP_Administration | Sécurité | RDP avec NLA, port 3389 ouvert à SRV-ADMIN seul, inscription des certificats serveur | Réalisé |
| C_DC_Audit_Avance | Sécurité | Audit avancé des DC, journal de 1 Go | Réalisé |
| C_Audit_Membres | Sécurité | Audit des sessions et du système de fichiers, journal de 256 Mo | Réalisé |
| C_Atelier_Kiosque | Sécurité | AppLocker, USB bloqué, bouclage | **[Prévu]** |
| U_Socle_Utilisateurs | Administration | Lecteur P: Commun, verrouillage après 10 min | Réalisé |
| U_Lecteurs_Services | Administration | Lecteur S: du service, ciblé par groupe | Réalisé |
| U_Redirection_Dossiers | Administration | Documents et Bureau vers le serveur de fichiers | Réalisé |
| U_Raccourcis_Admin | Administration | Consoles d'administration par tier sur SRV-ADMIN | Réalisé |
| C_Proxy | Administration | Proxy des navigateurs (verrouillé) et de WinHTTP | Réalisé |
| U_Restrictions_Postes | Sécurité | Registre et invite de commandes interdits, Panneau de configuration et Paramètres limités, hors Informatique | Réalisé |
| C_Defender | Sécurité | Temps réel, cloud, applications indésirables, 16 règles ASR, accès contrôlé aux dossiers, sur les postes | Réalisé |

Neuf GPO de sécurité et cinq GPO d'administration sont en place.

# Données et partages

## Organisation DFS

Tous les postes accèdent aux données par un chemin unique, `\\neolink.internal\Partages`, indépendant des serveurs. L'espace de noms est stocké dans l'AD, avec l'énumération basée sur l'accès (ABE) qui masque les dossiers auxquels l'utilisateur n'a pas droit.

![Espace de noms et réplication DFS](images/dfs.png){width=16cm}

- **Une seule cible active.** Tous les utilisateurs écrivent sur SRV-FILES-01. DFS-R ne verrouille pas un fichier ouvert sur l'autre serveur, deux cibles actives créeraient des conflits. SRV-FILES-02 ne sert qu'en secours.
- **Réplication.** Un groupe DFS-R par dossier racine (Commun, Services, Utilisateurs). Les ACL sont répliquées avec les fichiers.
- **Partages.** Cachés (`$`), SMB 3 chiffré, permission de partage large. Tout le filtrage se fait en NTFS, un seul endroit à gérer.
- **DFS-R n'est pas une sauvegarde.** Une suppression ou un chiffrement est répliqué aussitôt. Les clichés et la sauvegarde Veeam couvrent ce risque.

![Arborescence des partages](images/Arborescence-Partages.png){width=15cm}

## Droits NTFS

Chaque service a un dossier que lui seul peut modifier. Un service n'a jamais accès au dossier complet d'un autre. Les échanges passent par un sous-dossier dédié, atteint grâce à un droit de traverse (lecture sur ce dossier seulement), le reste du dossier parent restant masqué par l'ABE.

| Dossier | Modification | Lecture | Traverse |
| --- | --- | --- | --- |
| Commun\\Diffusion_Direction | Direction | Tous | |
| Commun\\Modeles | IT | Tous | |
| Commun\\Depot | Tous | | |
| Services\\<Service> | Le service | | |
| Comptabilite\\Echanges_Direction | Compta, Direction | | Direction |
| Commerce\\Diffusion_Direction | Commerce | Direction | Direction |
| Bureau_Etudes\\Diffusion | BE | Atelier, S. Tech | Atelier, S. Tech |
| Atelier\\Retours_BE | Atelier | BE | BE |

SYSTEM et `GG_ADM_T1_Serveurs` ont le contrôle total partout, aucun utilisateur ne l'a. Pas de droit nominatif, pas de refus explicite, héritage coupé une seule fois au niveau de chaque dossier de service. Les 27 groupes DL et les ACL sont posés par script, ce qui rend la matrice rejouable.

## Espaces utilisateurs

Chaque utilisateur dispose d'un dossier personnel dans `Partages\Utilisateurs`, créé automatiquement par FSRM, qui reçoit ses dossiers Documents et Bureau redirigés par GPO. Il retrouve donc ses fichiers sur n'importe quel poste, et ils sont sauvegardés avec le serveur. Les lecteurs P: (Commun) et S: (dossier du service, ciblé par groupe) sont montés à l'ouverture de session.

## Quotas, filtrage et clichés

- **Quotas.** 5 Go stricts par dossier personnel, alerte à 85 %. 20 Go souples par dossier de service, qui alertent sans bloquer l'activité.
- **Filtrage actif** sur les trois racines. Exécutables et extensions connues de rançongiciels sont refusés à l'écriture.
- **Filtrage passif** sur les sous-dossiers de Commun et Services. Les fichiers multimédias sont acceptés mais signalés.
- **Purge du dépôt.** Les fichiers de `Commun\Depot` non modifiés depuis 30 jours sont déplacés chaque nuit hors du partage.
- **Clichés VSS** à 7 h et 12 h, avec 10 % du volume réservé. L'utilisateur restaure seul une version précédente depuis l'explorateur.

# Sécurité

## Analyse des risques

![Risques principaux et mesures qui y répondent](images/risques.png){width=17cm}

## Protection des postes et antivirus

- **Microsoft Defender Antivirus** est actif sur tous les postes et serveurs, intégré à Windows sans licence supplémentaire. La GPO `C_Defender`, liée aux OU de service, impose la protection en temps réel, la protection cloud, les règles de réduction de la surface d'attaque et l'accès contrôlé aux dossiers, qui empêche un processus inconnu de modifier les documents.
- **EDR, cible recommandée.** Un antivirus bloque les menaces connues, un EDR détecte les comportements suspects et isole un poste à distance. Microsoft Defender for Business apporte cette fonction pour les PME et est inclus dans Microsoft 365 Business Premium. NeoLink utilisant déjà Microsoft 365, le passage à cette offre est la solution la moins coûteuse. CrowdStrike Falcon ou Trend Micro Vision One offrent un niveau comparable, à un coût nettement supérieur pour 75 postes.
- **Anti-rançongiciel en profondeur.** Filtrage FSRM des extensions connues sur les partages, alerte sur les événements FSRM, clichés VSS, sauvegardes isolées dans le VLAN 11 et copie hors ligne sur bande.
- **Utilisateurs sans droits d'administration**, mot de passe administrateur local unique par LAPS, session verrouillée après 10 minutes.
- **Postes de l'atelier** en mode kiosque (AppLocker, USB bloqué) **[Prévu]**.

## Durcissement des serveurs

- Windows en Server Core, SMBv1, LLMNR et compte Invité désactivés, pare-feu Windows actif sur les trois profils.
- RDP avec authentification NLA, accepté uniquement depuis SRV-ADMIN. WinRM chiffré en HTTPS avec un certificat de l'AC interne.
- Debian avec partitions séparées pour `/`, `/var` et `/srv`. SSH sur le port 2222, joignable depuis SRV-ADMIN seul, authentification par clé uniquement.
- Correctifs appliqués d'abord sur les serveurs secondaires (DC-02, FILES-02, DHCP-02), puis sur les principaux une semaine après.

## PKI et protocoles sécurisés

La PKI est à deux niveaux. L'AC racine, éteinte et sans carte réseau, ne sert qu'à signer l'AC émettrice et à publier sa liste de révocation une fois par an. Une compromission de l'AC émettrice se corrige en la révoquant depuis la racine, sans toucher à la confiance de l'ensemble du parc. Aucune AC n'est installée sur un contrôleur de domaine.

![Hiérarchie de la PKI et usages des certificats](images/pki.png){width=16cm}

- Clés RSA 4096 bits et SHA-256 pour les deux AC, certificats émis valables 1 an.
- Le certificat racine est publié dans l'AD. Toutes les machines du domaine lui font confiance sans action manuelle. Les équipements hors domaine (pfSense, Debian) importent la chaîne explicitement.
- Les listes de révocation sont publiées en HTTP sur `pki.neolink.internal`, joignable depuis tous les VLANs, sans adresse LDAP, pour rester vérifiables par les équipements hors domaine.
- Les certificats des interfaces web (pfSense, Zabbix, GLPI) suivent le modèle NeoLink-Web, à approbation manuelle par l'IT.

| Flux | Protocole | Avant | Après |
| --- | --- | --- | --- |
| Annuaire depuis les outils | LDAPS 636 | LDAP en clair | Certificat NeoLink-DC |
| Interfaces web | HTTPS | HTTP ou certificat autosigné | Certificat NeoLink-Web, cadenas vert |
| Administration Windows | RDP NLA, WinRM HTTPS | RDP sans NLA | Certificat NeoLink-Serveur |
| Administration Linux | SSH par clé, port 2222 | Mot de passe | Clé, source unique SRV-ADMIN |
| Partages | SMB 3 chiffré | SMB sans chiffrement | Chiffrement par partage |
| Supervision réseau | SNMPv3 | SNMP v2c en clair | Authentifié et chiffré |
| Journaux | Syslog sur TLS 6514 | Journaux locaux, non centralisés | Serveurs Linux et DC en TLS, pare-feu en UDP 514 sur le réseau interne |

## Outils reliés à l'annuaire

Les pare-feu, Zabbix et GLPI s'authentifient sur l'AD en LDAPS. Chaque outil utilise son propre compte de service en lecture seule, et les droits dans l'outil viennent de l'appartenance aux groupes AD. Un départ désactive donc l'accès à tous les outils en une seule action.

![Outils reliés à l'AD et attribution des rôles](images/ldaps.png){width=17cm}

Chaque outil conserve un compte local de secours, au mot de passe rangé dans le coffre, pour rester administrable si l'annuaire ne répond plus.

## Authentification

- **Kerberos** pour toutes les authentifications du domaine, avec synchronisation horaire stricte.
- **LDAPS** pour les outils tiers, toujours avec vérification du certificat du DC.
- **Trois facteurs pour le VPN nomade.** Certificat utilisateur, mot de passe AD et code TOTP **[Prévu]**.
- **Accès externes des prestataires.** La cible est un bastion PROVE IT (Rubycat), certifié CSPN par l'ANSSI, qui enregistre les sessions. Il n'est pas intégré à la maquette et figure dans les évolutions.

## Traçabilité

- **Audit avancé** sur les DC (authentifications, comptes, groupes, modifications de l'annuaire) et sur les membres (sessions, changements de groupes locaux).
- **Audit d'accès aux fichiers** sur les dossiers RH et Comptabilité. Les écritures, suppressions et changements de droits réussis, et tous les échecs, génèrent l'événement 4663.
- **Audit de la PKI**, toutes les opérations des deux AC journalisées.
- **Centralisation.** SRV-RSYSLOG reçoit les journaux des deux pare-feu, des serveurs Debian (DHCP, Docker, proxy), le journal des accès web du proxy et les événements de sécurité des deux contrôleurs de domaine. Ils sont rangés par machine et par jour, compressés après sept jours et conservés un an, durée recommandée par la CNIL pour les journaux d'accès.
- **Transport.** Les serveurs Linux envoient en TLS sur le port 6514. Le certificat du serveur est émis par l'AC interne (modèle NeoLink-Web), et chaque client vérifie son nom avant d'envoyer. En cas de coupure, les messages restent en file d'attente sur disque. pfSense ne sait envoyer qu'en UDP sans chiffrement, ce que la documentation Netgate confirme. Ce flux reste donc limité au réseau interne, entre les pare-feu et le VLAN 12.
- **Événements Windows.** Les DC transmettent une sélection du journal Sécurité, avec les échecs d'ouverture de session (4625, 4771), verrouillages (4740), création, activation, désactivation et suppression de comptes (4720, 4722, 4725, 4726), ajouts aux groupes sensibles (4728, 4732, 4756) et effacement du journal (1102). L'agent retenu est Fluent Bit (licence Apache 2.0), qui envoie en TLS 6514 avec vérification du certificat comme les serveurs Linux. NXLog Community Edition était le premier choix, mais il n'est pas supporté sur Windows Server 2025. Chaque événement est ramené sur une seule ligne avant l'envoi pour rester lisible et exploitable par recherche. Un verrouillage de compte provoqué depuis un poste apparaît ainsi sur SRV-RSYSLOG dans les dix secondes, ce qui sert de preuve en démonstration.
- **Journal Rsyslog dans un VLAN dédié.** Placer SRV-RSYSLOG dans un VLAN 12 qui n'accepte que l'entrée des journaux (TCP 6514 des serveurs, UDP 514 des pare-feu) et le SSH de SRV-ADMIN empêche un serveur compromis du VLAN 10 d'effacer ou de falsifier les traces. Le VLAN 11 n'est pas utilisé pour cela, car y ouvrir des flux affaiblirait l'isolement des sauvegardes.

# Réseau et filtrage

## Principes

- **Refus par défaut.** Chaque interface se termine par un blocage journalisé.
- **Moindre privilège.** Une source précise, une destination précise, les seuls ports nécessaires.
- **Filtrage à état.** Seul le sens d'ouverture d'un flux est décrit, pfSense autorise les réponses.
- **Aliases normalisés.** Préfixe `H_` pour les hôtes, `N_` pour les réseaux, `P_` pour les ports, mêmes noms sur tous les pare-feu. Les règles se lisent comme des phrases et un changement d'adresse ne touche qu'un alias.
- **Sortie Internet.** Toujours exprimée vers « tout sauf `N_RFC1918` », pour qu'une règle de navigation ne puisse jamais ouvrir un réseau interne.

## Haute disponibilité des pare-feux

Au siège, tout le trafic traverse SRV-FWL-1A ou SRV-FWL-1B. Une panne de l'un d'eux coupe Internet, le VPN ou les échanges entre VLAN. La cible double donc chacun d'eux en une paire de boîtiers physiques identiques, actif et passif.

- **Boîtiers physiques.** Netgate 6100 sous pfSense Plus pour les deux paires (ports 10 GbE vers les cœurs, environ 9,9 Gbit/s en pare-feu et 1,8 Gbit/s en IPsec selon Netgate). Des boîtiers physiques évitent que la sécurité dépende de l'hyperviseur qu'elle protège.
- **CARP.** Chaque réseau reçoit une adresse virtuelle partagée, portée par le nœud actif. Les adresses actuelles deviennent ces adresses virtuelles (.254 des VLAN, .253 et .254 du transit), les postes et les règles ne changent donc pas. Chaque nœud reçoit en plus sa propre adresse, soit trois adresses par réseau. Les nœuds de 1B prennent .252 et .253 dans chaque VLAN, ceux de 1A prennent .249 et .250 dans le transit, élargi en /29.
- **pfsync et synchronisation.** Un câble direct entre les deux nœuds de chaque paire, sur un réseau dédié, recopie la configuration et la table d'états. Une bascule ne coupe donc pas les sessions en cours.
- **Accès opérateurs.** Netgate demande pour la haute disponibilité des adresses WAN fixes, dans un bloc /29 au minimum. Les deux abonnements fibre du siège doivent donc fournir un bloc /29.
- **Atelier.** SRV-FWL-2A reste un boîtier unique (Netgate 4200), avec un boîtier de rechange configuré et stocké sur place. Pour dix postes et avec la 4G en secours, une paire complète n'est pas justifiée.

Les paires sont nommées SRV-FWL-1A-1 et 1A-2, SRV-FWL-1B-1 et 1B-2. Le nom SRV-FWL-1A désigne toujours la paire, à travers son adresse virtuelle.

**Maquette.** Un seul nœud par pare-feu, la haute disponibilité n'est pas montée.

## Flux autorisés entre zones

![Flux autorisés et refusés au siège](images/flux.png){width=17cm}

Le modèle est identique pour chaque VLAN utilisateur. Annuaire, partages, GLPI et listes de révocation sont autorisés, tout autre réseau interne est refusé, et la navigation passe uniquement par le proxy. Le VLAN IT n'ajoute que le RDP vers SRV-ADMIN. Le VLAN Administration n'a pas d'accès à Internet, ce qui isole le rebond de toute menace extérieure. Les règles détaillées, telles qu'elles sont configurées, sont en annexe B.

## Accès à Internet et proxy

Toute la navigation passe par un proxy. Les pare-feu n'autorisent la sortie web qu'au seul SRV-PROXY, un poste ou un serveur qui tenterait de sortir en direct est bloqué.

![Chaîne de sortie vers Internet avec proxy](images/internet.png){width=17cm}

**SRV-PROXY.** Squid 6.13 sur Debian 13, dans le VLAN 10, joint sous le nom `proxy.neolink.internal` (alias DNS, pour pouvoir déplacer le service sans toucher aux postes). Le paquet Squid de pfSense est déprécié par Netgate, d'où une machine dédiée.

- **Postes.** Authentification Kerberos transparente, sans saisie, grâce au compte de service `svc-proxy` et à son keytab AES-256. Seuls les comptes du domaine sortent, et chaque ligne du journal porte le nom de l'utilisateur. Une liste de domaines interdits s'applique à tous.
- **Serveurs.** Plus aucun accès direct à Internet. Ils ne joignent que les domaines de mise à jour, par liste blanche (Windows Update, signatures Defender, dépôts Debian, Docker Hub). Les Debian passent par le proxy pour `apt` et Docker.
- **Le proxy ne sert jamais de rebond.** Toute requête vers une adresse privée est refusée.
- **GPO C_Proxy.** Elle règle le proxy des utilisateurs et en interdit la modification, puis configure le proxy système WinHTTP utilisé par Windows Update.
- **Exceptions.** Les DC gardent leur résolution DNS directe et l'émulateur PDC sa synchronisation NTP, protocoles qu'un proxy HTTP ne transporte pas. Le test de connectivité de Windows passe sans authentification, car il s'exécute hors de toute session.
- **Limite assumée.** Le filtrage porte sur les noms de domaine. Le contenu HTTPS n'est pas déchiffré, ce qui demanderait de distribuer un certificat d'inspection et poserait des questions de confidentialité (banque, santé).

## Mises à jour des systèmes

- **Windows.** Windows Update à travers le proxy, réglé par GPO (heure d'installation, redémarrage hors production). Les serveurs secondaires sont mis à jour une semaine avant les principaux.
- **Debian.** `apt` à travers le proxy, script hebdomadaire qui journalise le résultat.
- **Images Docker.** Versions figées (Zabbix 8.0, GLPI 11), mises à jour testées avant déploiement.
- **Évolution, WSUS.** Microsoft a annoncé l'arrêt des développements de WSUS en septembre 2024, mais le rôle reste inclus et supporté dans Windows Server 2025. Un serveur WSUS permettrait d'approuver les correctifs par vagues et de couper les serveurs Windows de toute sortie Internet, y compris par le proxy.

## Accès distants et interconnexion

![VPN nomade et tunnel IPsec inter-sites](images/vpn.png){width=17cm}

- **VPN nomade [Prévu].** OpenVPN sur SRV-FWL-1A, UDP 1194, TLS 1.3. Le client présente un certificat utilisateur émis par l'AC interne, puis l'identifiant AD suivi d'un code TOTP vérifiés par FreeRADIUS. Seuls les membres de `GG_VPN_Nomades` sont acceptés. Le tunnel partagé laisse Microsoft 365 passer en direct.
- **Inter-sites.** Deux tunnels IPsec IKEv2 entre 1A et 2A, authentifiés par certificats machine, sur deux opérateurs. Seuls les flux nécessaires à l'atelier passent (partages, réplication AD, sauvegarde, supervision, administration). La maquette monte un tunnel IKEv2 unique (AES-256-GCM, groupe DH 20) entre 10.1.0.0/16 et 10.2.0.0/16, authentifié par clé partagée en attendant les certificats **[Prévu]**. Le trafic de l'atelier vers le siège est filtré par SRV-FWL-1B, celui du siège vers l'atelier par SRV-FWL-2A.
- **Maquette.** Les trois PC de l'équipe sont reliés par un commutateur, chaque WAN pfSense en mode pont avec une adresse fixe qui simule Internet.

# Supervision et exploitation

## Architecture de supervision

Zabbix et GLPI sont déployés en conteneurs sur un seul hôte, SRV-DOCKER, derrière un proxy inverse nginx qui seul publie le port 443. Les deux outils restent séparés dans leurs conteneurs et leurs bases. Regrouper les deux réduit le nombre de machines à maintenir pour une PME. Une panne de cet hôte coupe les deux outils, risque accepté puisqu'aucun n'est nécessaire à l'activité quotidienne. La version LTS de Zabbix garantit cinq ans de support.

![Collecte des métriques, des journaux et de l'inventaire](images/supervision.png){width=17cm}

## Ce qui est supervisé

- **Disponibilité** de chaque serveur, pare-feu, commutateur et lien opérateur.
- **Ressources.** Disque (alerte à 85 %, critique à 95 %), processeur, mémoire.
- **Services critiques.** AD DS, DNS, réplication AD, Kea et état de la haute disponibilité, DFS-R et son arriéré, quotas FSRM, autorité de certification et expiration des certificats, conteneurs Docker.
- **Sécurité.** Ajout à un groupe privilégié (4728, 4732, 4756), effacement d'un journal (1102), verrouillages en masse (4740), détection d'une extension de rançongiciel par FSRM.

## Seuils et alertes

| Gravité | Exemples | Réaction |
| --- | --- | --- |
| Désastre | DC ou pare-feu injoignable, groupe privilégié modifié, journal effacé, rançongiciel | Notification immédiate |
| Haute | Service critique arrêté, disque à 95 %, échec de sauvegarde | Dans l'heure |
| Moyenne | Processeur saturé 15 min, certificat expirant sous 30 jours | Dans la journée |
| Avertissement | Disque à 85 %, quota de service dépassé | Revue quotidienne |

Le canal de notification de la maquette reste à arrêter (courriel ou webhook). Les maintenances planifiées suspendent les alertes pour éviter les faux positifs.

## Inventaire et gestion de parc

GLPI reçoit l'inventaire automatique des postes et serveurs par son agent, gère les tickets d'assistance et trace les interventions. Les utilisateurs ouvrent leurs tickets avec leur compte AD (profil Self-Service), les techniciens IT traitent les demandes.

## Scripts d'administration

Les tâches répétitives sont scriptées, courtes et rejouables. Les scripts sont stockés dans `C:\Scripts` sur SRV-ADMIN et lancés depuis ce bastion avec le compte du tier concerné. Les serveurs de fichiers et l'AC sont atteints par WinRM, jamais par un partage. Le détail et le code des dix scripts sont en annexe du livrable 2.

- **Comptes.** Arrivée d'un salarié depuis le CSV des RH, traitement complet d'un départ avec révocation des certificats.
- **Droits.** Création des groupes AGDLP et application des droits NTFS depuis une même matrice.
- **Contrôle.** Comptes inactifs depuis 90 jours, écarts dans les groupes privilégiés, certificats qui expirent, état des sauvegardes Veeam.
- **Linux.** Export quotidien des bases Docker de Zabbix et GLPI, mises à jour hebdomadaires des serveurs Debian.

# Sauvegarde et continuité

## Stratégie 3-2-1-1-0

![Stratégie de sauvegarde 3-2-1-1-0](images/backup.png){width=17cm}

- **Trois copies** (production, SRV-BCK-01, SRV-BCK-02) plus la bande.
- **Deux supports**, disques et bandes LTO-9.
- **Une copie hors site**, SRV-BCK-02 à l'atelier et les bandes au coffre.
- **Une copie hors ligne**, les bandes éjectées après écriture, hors de portée d'un rançongiciel même avec des droits d'administrateur.
- **Zéro erreur**, vérification automatique SureBackup et test de restauration mensuel consigné dans GLPI.

Les serveurs de sauvegarde sont hors domaine, avec des comptes locaux dédiés, et dans un VLAN que les serveurs ne peuvent pas joindre. Une compromission de l'AD ne donne pas accès aux sauvegardes.

**Maquette.** Veeam n'est pas monté faute de ressources. La démonstration de restauration se fait par les clichés VSS (versions précédentes).

## Fréquences et objectifs

| Données | Fréquence | Rétention | RPO | RTO |
| --- | --- | --- | --- | --- |
| AD, PKI, RH, Compta, BE | Toutes les 4 h en journée | 30 jours, bande 1 an | 4 h | 1 à 4 h |
| Configurations pfSense | Chaque nuit et après changement | 30 versions | Dernier changement | 2 h |
| Autres fichiers, GLPI, Zabbix | Quotidienne | 30 jours | 24 h | 8 à 24 h |
| WDS, site web | Hebdomadaire | 4 semaines | 7 jours | 48 h |

## Plan de reprise

Le plan de continuité repose sur les redondances (deux DC, deux DHCP, deux serveurs de fichiers, deux liens opérateurs, RODC à l'atelier). Le plan de reprise décrit le retour à la normale après un incident majeur. Les services sont restaurés dans l'ordre de leurs dépendances.

![Ordre de restauration](images/pra.png){width=17cm}

- **Rançongiciel.** Isolement des VLANs touchés sur SRV-FWL-1B, coupure du VPN, restauration depuis le dépôt sain le plus récent ou la bande, réinitialisation de tous les mots de passe. Reprise des services essentiels en 48 h.
- **Compte administrateur compromis.** Désactivation, révocation des certificats, double réinitialisation du compte `krbtgt`, revue des groupes privilégiés.
- **Panne d'un pare-feu.** Au siège, le nœud passif reprend en quelques secondes sans perte de session. Le boîtier défectueux est remplacé sous garantie, puis resynchronisé. À l'atelier, le boîtier de rechange reçoit le dernier `config.xml` et repart en moins d'une heure.
- **Sinistre au siège.** Reconstruction depuis SRV-BCK-02 et les bandes en 5 jours ouvrés, l'atelier continuant de fonctionner.

Un exercice annuel (restauration complète d'un serveur, simulation de rançongiciel) met le plan à jour.

# Dimensionnement

Le dimensionnement couvre l'infrastructure réelle, pas la maquette. Il repose sur trois hypothèses.

- **Utilisateurs.** 75 aujourd'hui (65 au siège, 10 à l'atelier). L'infrastructure doit pouvoir doubler sans être remplacée.
- **Données.** Le NAS actuel offre 4 To. C'est la base retenue pour les partages, même si le volume réellement occupé est estimé à 1,5 To (1 To partagé, 5 Go par utilisateur, 100 Go du Bureau d'Études).
- **Haute disponibilité.** Un seul hôte du siège doit pouvoir faire tourner toutes les machines virtuelles pendant la panne ou la maintenance de l'autre.

## Machines virtuelles

Les valeurs suivent les minimums des éditeurs (Windows Server 2025, Veeam, Zabbix pour une installation « small » de 1 000 métriques), arrondis au-dessus pour l'exploitation.

| Machine | vCPU | RAM | Disque |
| --- | --- | --- | --- |
| SRV-DC-01, SRV-DC-02 | 2 chacun | 4 Go chacun | 80 Go chacun |
| SRV-SUBCA, SRV-ROOTCA | 2 chacun | 4 Go chacun | 80 Go chacun |
| SRV-DHCP-01, SRV-DHCP-02 | 1 chacun | 2 Go chacun | 20 Go chacun |
| SRV-FILES-01, SRV-FILES-02 | 4 chacun | 16 Go chacun | 80 Go + 4 To de données chacun |
| SRV-DOCKER (Zabbix, GLPI) | 4 | 16 Go | 200 Go |
| SRV-PROXY | 2 | 4 Go | 100 Go |
| SRV-RSYSLOG | 2 | 4 Go | 500 Go (un an de journaux) |
| SRV-WDS | 2 | 4 Go | 300 Go (images) |
| SRV-ADMIN | 4 | 8 Go | 100 Go |
| **Total siège** | **32 vCPU** | **88 Go** | **environ 10 To** |
| SRV-DC-03, SRV-DC-OT, SRV-DHCP-03 (atelier) | 5 | 10 Go | 180 Go |

Les deux serveurs de fichiers gardent chacun une copie complète des données (DFS-R). C'est ce qui permet de basculer un partage sans dépendre d'un stockage commun.

## Hôtes de virtualisation

![Répartition des ressources du siège](images/dimensionnement.png){width=16cm}

**Siège, deux hôtes en cluster Hyper-V.** Le stockage est porté par Storage Spaces Direct (S2D), inclus dans l'édition Datacenter. Chaque hôte garde une copie miroir des volumes, et un témoin cloud (stockage Azure, quelques euros par an) arbitre en cas de coupure entre les deux, comme Microsoft l'exige pour un cluster à deux nœuds. Un témoin hébergé sur un serveur de sauvegarde aurait obligé à ouvrir le VLAN isolé des sauvegardes.

- **Processeur.** Un processeur de 16 cœurs, soit 32 vCPU pour 16 cœurs physiques (rapport 2 pour 1, confortable pour des serveurs d'infrastructure peu chargés). Microsoft impose de licencier au minimum 16 cœurs par serveur, un processeur de 16 cœurs n'entraîne donc aucun surcoût de licence.
- **Mémoire.** 256 Go par hôte. Un hôte seul porte les 88 Go des VM et la réserve du système, et il reste plus de la moitié de la mémoire pour la croissance.
- **Stockage S2D.** Six SSD de 3,84 To par hôte, tout flash. En miroir à deux copies et après la réserve de reconstruction, environ 19 To utiles pour 10 To nécessaires aujourd'hui.
- **Réseau.** Deux ports 25 GbE reliés directement d'un hôte à l'autre pour S2D et la migration à chaud, deux ports 10 GbE vers les cœurs pour les VM.
- **Licences.** Windows Server Datacenter, 16 cœurs par hôte, soit 32 cœurs. Toutes les VM Windows du siège sont couvertes, sans limite de nombre.

**Atelier, un hôte unique.** Un processeur de 16 cœurs (minimum de licence), 64 Go de RAM, deux SSD de 1,92 To en RAID 1. L'édition Standard suffit, elle couvre les deux VM Windows (RODC et DC de la forêt OT).

**Sauvegarde, deux serveurs physiques hors domaine.** SRV-BCK-01 et SRV-BCK-02 reçoivent chacun 8 cœurs et 32 Go de RAM, au-dessus du minimum Veeam de 16 Go plus 500 Mo par tâche simultanée. Leur dépôt utilise huit disques de 6 To en RAID 6 et un système de fichiers ReFS, soit 36 To utiles. Avec ReFS, les sauvegardes complètes synthétiques ne recopient pas les blocs inchangés. 30 jours de rétention représentent environ 2,5 fois le volume source (6 To aujourd'hui), soit 15 To. Une unité LTO-9 de 18 To natifs par cartouche est raccordée à SRV-BCK-01.

## Évolutivité

| Si l'entreprise grandit | Ce qu'on ajoute | Ce qui ne change pas |
| --- | --- | --- |
| Plus de mémoire | Barrettes, jusqu'à 1 To par hôte | Hôtes, licences |
| Plus de stockage | Disques dans les emplacements libres de S2D | Volumes, VM |
| Plus de VM ou de charge | Un troisième hôte, S2D accepte jusqu'à 16 nœuds | Architecture, outils |
| Plus de débit Internet | Netgate 8200 à la place des 6100 | Configuration, exportée telle quelle |
| Plus de sites | Un pare-feu et un RODC par site, sur le modèle de l'atelier | AD, plan d'adressage en 10.x.0.0/16 |

Seul un troisième hôte entraîne de nouvelles licences Datacenter. Les autres évolutions se font sans arrêt de service, grâce à la migration à chaud entre les deux hôtes.

# Planning de déploiement

Le déploiement est découpé en six phases, menées par deux ingénieurs système et réseau avec l'appui d'un référent interne de NeoLink pour les validations et la connaissance des métiers. Certaines phases se chevauchent, car les deux ingénieurs travaillent en parallèle dès que l'annuaire est en place.

![Phases du déploiement](images/roadmap.png){width=16cm}

- **1. Cadrage et commandes (S1 à S4).** Validation du DAT, commande du matériel et des liens opérateurs. Les délais de livraison (trois à quatre semaines) fixent le début des travaux.
- **2. Socle réseau, virtualisation et annuaire (S4 à S9).** Pare-feux, commutateurs, hôtes, puis annuaire et PKI. Rien d'autre ne peut démarrer avant l'annuaire, c'est le chemin critique.
- **3. Services et migration des données (S9 à S12).** Les deux ingénieurs se répartissent la migration du NAS d'un côté, la supervision, le proxy et WDS de l'autre. La migration se fait un week-end, après une copie préalable, pour limiter la coupure.
- **4. Atelier et déploiement des postes (S12 à S15).** Environ un quart de journée par poste avec WDS, en vagues par service pour ne jamais bloquer tout un métier.
- **5. Formation et accompagnement (S14 à S17).**
  - Sensibilisation à la sécurité pour tous les salariés, par groupes de dix, une demi-journée par session (hameçonnage, mots de passe, signalement).
  - Prise en main des nouveaux usages, avec les partages DFS, le VPN à authentification renforcée et le WiFi d'entreprise.
  - Formation de l'équipe informatique sur trois jours, couvrant le tiering, la sauvegarde, la supervision et l'administration des pare-feux.
  - Deux semaines d'assistance renforcée après la bascule, avec un ingénieur présent sur site.
- **6. Recette et passation (S16 et S17).** Tests de bascule (pare-feu, hôte, DC), restauration complète, remise de la documentation d'exploitation.

Le projet dure environ **quatre mois**. Les principaux risques de dérive sont les délais de livraison du matériel et la disponibilité des métiers pour la migration et la formation. Une marge de deux à trois semaines est conseillée sur le calendrier.

# Estimation des coûts

L'estimation donne un ordre de grandeur pour l'infrastructure cible, pas un devis. Elle repose sur des prix publics hors taxes relevés en décembre 2026 chez les constructeurs et les distributeurs. Les prix en dollars sont convertis à environ 0,85 € et tous les montants sont arrondis. Le prix des mémoires et des SSD a fortement augmenté depuis le début de l'année 2026 avec la demande liée à l'IA. Les serveurs sont donc le poste le plus incertain, et une consultation de deux ou trois fournisseurs est nécessaire avant la commande.

**Investissement.**

| Poste | Contenu | Montant HT |
| --- | --- | --- |
| Pare-feux | Quatre Netgate 6100 pour les deux paires du siège, deux Netgate 4200 pour l'atelier et sa rechange | 7 k€ |
| Hôtes de virtualisation | Deux hôtes au siège (16 cœurs, 256 Go, six SSD de 3,84 To, cartes 25 GbE), un hôte à l'atelier | 95 k€ |
| Sauvegarde | Deux serveurs Veeam avec huit disques de 6 To chacun, lecteur LTO-9 et vingt cartouches | 35 k€ |
| Réseau | Deux cœurs 10 GbE, quatre commutateurs d'accès PoE, commutateur DMZ, dix bornes WiFi 6, optiques | 25 k€ |
| Licences Windows Server | Datacenter pour 2 × 16 cœurs, Standard pour 16 cœurs, 75 licences d'accès utilisateur | 18 k€ |
| **Total** | | **environ 180 k€** |

**Prestation.** L'intégration, la migration et la formation décrites dans le planning représentent environ **65 k€**, pour deux ingénieurs facturés à un tarif journalier moyen de 650 € HT.

**Coûts annuels.**

| Poste | Contenu | Montant HT par an |
| --- | --- | --- |
| Veeam Data Platform Foundation | Abonnement pour une vingtaine de machines et partages protégés | 3 k€ |
| Microsoft 365 Business Premium | Surcoût par rapport à l'offre Business Standard, pour 75 utilisateurs (Defender for Business, Intune, accès conditionnel) | 7 k€ |
| Accès Internet | Deux fibres professionnelles au siège, une fibre et un abonnement 4G à l'atelier | 6 k€ |
| **Total** | | **environ 16 k€** |

Le support de base Netgate et la garantie constructeur de trois ans des serveurs sont inclus dans le prix d'achat. Les briques libres retenues (pfSense, Kea, Squid, Rsyslog, Zabbix, GLPI) n'entraînent aucune licence.

**Synthèse.** La première année coûte environ **260 k€**, soit à peu près 3 500 € par salarié. Sur cinq ans, durée de vie habituelle du matériel, le coût total est d'environ 325 k€, soit environ 65 k€ par an ou moins de 900 € par salarié et par an.

# Évolutions

- **Bastion PROVE IT** pour les prestataires et les accès sensibles, avec enregistrement des sessions.
- **WSUS** pour approuver les correctifs par vagues et couper les serveurs Windows d'Internet.
- **EDR** Microsoft Defender for Business, par le passage à Microsoft 365 Business Premium.
- **Postes d'administration dédiés (PAW)** pour remplacer le rebond unique par un poste durci par administrateur.

# Glossaire

| Terme | Définition |
| --- | --- |
| ABE | Access-Based Enumeration. Masque les dossiers auxquels l'utilisateur n'a pas accès |
| AC | Autorité de certification. Serveur qui signe et révoque les certificats |
| CARP | Protocole qui partage une adresse virtuelle entre deux pare-feux, portée par le nœud actif |
| AGDLP | Comptes dans des groupes Globaux, membres de groupes de Domaine Local qui portent les Permissions |
| Alias | Objet pfSense qui nomme un ensemble d'adresses ou de ports |
| Approbation | Relation qui permet aux comptes d'une forêt d'accéder aux ressources d'une autre |
| CRL | Liste des certificats révoqués avant leur expiration |
| CSPN | Certification de sécurité de premier niveau délivrée par l'ANSSI |
| DFS-N / DFS-R | Espace de noms (chemin unique vers les partages) et réplication des fichiers entre serveurs |
| DMZ | Zone isolée qui héberge les services exposés à Internet |
| FSMO | Rôles uniques d'un domaine AD (maître RID, émulateur PDC...) |
| FSRM | Gestionnaire de ressources du serveur de fichiers. Quotas, filtrage, purge |
| GPO | Stratégie de groupe, ensemble de paramètres appliqués aux ordinateurs ou utilisateurs |
| IPsec / IKEv2 | Protocoles de chiffrement et d'authentification des tunnels entre sites |
| Kea | Serveur DHCP libre de l'ISC, successeur d'ISC DHCP |
| Kerberos | Protocole d'authentification par tickets de l'Active Directory |
| LAPS | Mot de passe administrateur local unique et changeant, stocké dans l'AD |
| LDAPS | LDAP chiffré par TLS, port 636 |
| NAT | Traduction des adresses privées vers l'adresse publique |
| NLA | Authentification préalable à l'ouverture d'une session RDP |
| PAM | Gestion des accès à privilèges (bastion, enregistrement de sessions) |
| pfsync | Synchronisation de la configuration et des états entre les deux pare-feux d'une paire |
| PCA / PRA | Plans de continuité et de reprise d'activité |
| PKI | Infrastructure à clés publiques |
| Proxy | Serveur intermédiaire qui relaie, filtre et journalise les accès web |
| PSO | Stratégie de mot de passe affinée, appliquée à des groupes précis |
| RODC | Contrôleur de domaine en lecture seule |
| RPO / RTO | Perte de données maximale et durée d'interruption maximale acceptables |
| S2D | Storage Spaces Direct, stockage partagé construit sur les disques locaux des hôtes du cluster |
| Server Core | Windows Server sans interface graphique |
| SNMPv3 | Supervision réseau authentifiée et chiffrée |
| Syslog | Protocole standard d'envoi des journaux vers un serveur central |
| Tiering | Séparation des comptes d'administration par niveau de sensibilité |
| TOTP | Code à usage unique calculé à partir de l'heure |
| VLAN | Réseau logique isolé sur une infrastructure physique partagée |
| VSS | Clichés instantanés Windows, versions précédentes des fichiers |
| WDS | Service de déploiement des postes Windows par le réseau |

# Annexe A, schémas et plan d'adressage

Les schémas sont découpés par zone pour rester lisibles. La vue logique montre les réseaux et les flux, la vue physique montre les équipements et leur câblage.

## Vue logique

**Vue d'ensemble.** Les trois pare-feux forment l'ossature. Au siège, SRV-FWL-1A et SRV-FWL-1B sont chacun une paire CARP de deux boîtiers, synchronisés par pfsync. SRV-FWL-1A porte les accès Internet du siège, la DMZ, le WiFi invité et le VPN nomade. SRV-FWL-2A relie l'atelier au siège par le tunnel IPsec. SRV-FWL-1B filtre les échanges entre les VLAN internes du siège.

![Vue logique d'ensemble](images/log-1-ensemble.png){width=15cm}

**LAN du siège.** Chaque service dispose de son VLAN. Les serveurs sont regroupés dans le VLAN 10, les sauvegardes dans le VLAN 11, les journaux dans le VLAN 12 et l'administration dans le VLAN 100.

![LAN du siège, 10.1.0.0/16](images/log-2-siege.png){width=16cm}

**LAN de l'atelier.** L'atelier reprend le même plan de VLAN que le siège, sur la plage 10.2.0.0/16, avec ses propres services locaux (RODC, DHCP, sauvegarde).

![LAN de l'atelier, 10.2.0.0/16](images/log-3-atelier.png){width=12cm}

## Vue physique

Les schémas physiques utilisent tous la même légende.

- **Trait bleu plein.** Liaison active. Les mentions WAN, LAN, DMZ et INVITÉ désignent l'interface du pare-feu concernée.
- **Trait épais.** Agrégat EtherChannel (LACP) entre les deux cœurs.
- **Trait gris pointillé.** Liaison de secours, bloquée par STP tant que le lien principal fonctionne.
- **Trait rouge pointillé.** VLAN 200 invité, transporté jusqu'à SRV-FWL-1A.
- **Trait violet pointillé.** Tunnel IPsec logique entre les deux sites.
- **Trait orange pointillé.** VPN des utilisateurs nomades.
- **Trait vert épais.** Liaison directe 25 GbE entre les deux hôtes Hyper-V, pour S2D et la migration à chaud.

**Interconnexion WAN.** Chaque site dispose de deux accès opérateurs. Le tunnel IPsec passe par l'opérateur A et bascule sur l'opérateur B en secours. Les utilisateurs nomades arrivent sur SRV-FWL-1A.

![Interconnexion WAN](images/phy-1-wan.png){width=10cm}

**Siège, cœur et serveurs.** Les deux cœurs sont reliés par un agrégat LACP. Les serveurs sont répartis entre les baies A et B, sur deux hôtes Hyper-V, de sorte que chaque rôle critique existe en double. Les deux hôtes sont aussi reliés directement entre eux pour le stockage S2D.

![Siège, cœur de réseau et serveurs](images/phy-2-siege-coeur.png){width=16cm}

**Siège, accès et postes.** Chaque commutateur d'accès est relié aux deux cœurs. Le lien vers SW-CORE-2 reste bloqué par STP tant que le lien principal fonctionne.

![Siège, commutateurs d'accès et postes](images/phy-3-siege-acces.png){width=16cm}

**Atelier.** Un commutateur unique dessert les postes, l'impression et le WiFi. Les services locaux tournent sur l'hôte Hyper-V de la baie C.

![Site de l'atelier](images/phy-4-atelier.png){width=15cm}

## Plan d'adressage

Le plan couvre l'infrastructure cible complète. Dans chaque VLAN, les adresses suivent la même règle.

- **.1 à .9.** Serveurs et services d'infrastructure.
- **.10 à .200.** Plage distribuée par DHCP dans les VLAN de postes. Au siège, elle est coupée en deux moitiés, une par serveur Kea. Dans les VLAN de serveurs, d'administration et d'imprimantes, il n'y a pas de DHCP et cette plage sert aux adresses fixes.
- **.201 à .251.** Réserve pour les évolutions.
- **.252 et .253.** Nœuds de la paire de pare-feux, au siège seulement.
- **.254.** Passerelle, portée par l'adresse virtuelle CARP au siège.

La carte de gestion désigne l'accès matériel à distance des serveurs physiques (iDRAC ou iLO selon le constructeur). Les adresses publiques sont données à titre d'exemple, dans les plages de documentation (RFC 5737). Elles seront remplacées par les blocs attribués par les opérateurs.

**Siège, VLAN 10 Serveurs (10.1.10.0/24).**

| Équipement | Adresse | Remarque |
| --- | --- | --- |
| SRV-DC-01 / 02 | 10.1.10.1 / .2 | AD DS, DNS, catalogue global |
| SRV-SUBCA | 10.1.10.11 | AC émettrice (SRV-ROOTCA n'a pas de carte réseau) |
| SRV-DHCP-01 / 02 | 10.1.10.20 / .21 | Kea en haute disponibilité |
| SRV-FILES-01 / 02 | 10.1.10.30 / .31 | Fichiers, DFS |
| SRV-DOCKER | 10.1.10.40 | Zabbix, GLPI |
| SRV-WDS | 10.1.10.43 | Déploiement des postes |
| SRV-PROXY | 10.1.10.50 | Squid, alias `proxy.neolink.internal` |
| SRV-FWL-1B-1 / 1B-2 | 10.1.10.252 / .253 | Nœuds de la paire |
| Passerelle | 10.1.10.254 | Adresse virtuelle de SRV-FWL-1B |

**Siège, VLAN 11, 12 et 100.**

| Équipement | Adresse | Remarque |
| --- | --- | --- |
| SRV-BCK-01 | 10.1.11.1 | Veeam, serveur physique hors domaine |
| SRV-BCK-01, carte de gestion | 10.1.11.11 | Gestion à distance, reste dans le VLAN isolé |
| SRV-RSYSLOG | 10.1.12.1 | Centralisation des journaux |
| SRV-ADMIN | 10.1.100.1 | Serveur de rebond |
| SRV-CLU-01 | 10.1.100.10 | Nom du cluster Hyper-V |
| SRV-HV-01 / 02 | 10.1.100.11 / .12 | Hôtes Hyper-V, interface de gestion |
| SRV-HV-01 / 02, cartes de gestion | 10.1.100.21 / .22 | Gestion à distance des hôtes |
| SW-CORE-1 / 2 | 10.1.100.31 / .32 | Commutateurs de cœur |
| SW-ACC-1 à 3 | 10.1.100.33 à .35 | Commutateurs d'accès |
| Bornes WiFi | 10.1.100.41 à .48 | Huit bornes, gestion seulement |
| Passerelles | .254 de chaque VLAN | Adresse virtuelle, nœuds en .252 et .253 |

**Siège, VLAN de postes et d'équipements.**

| VLAN | Réseau | Plage DHCP | Adresses fixes |
| --- | --- | --- | --- |
| 20 à 70, 90 | 10.1.x.0/24 | .10 à .105 (DHCP-01), .106 à .200 (DHCP-02) | Aucune |
| 160 Imprimantes | 10.1.160.0/24 | Aucune | .10 à .49, réservations par adresse MAC |
| 170 WiFi professionnel | 10.1.170.0/24 | .10 à .200, bail de 4 heures | Aucune |
| 200 WiFi invité | 192.168.200.0/24 | .10 à .200, servie par SRV-FWL-1A | Passerelle .254, nœuds .252 et .253 |

**Siège, réseaux hors VLAN.**

| Réseau | Adresses | Remarque |
| --- | --- | --- |
| Transit 1A-1B, 10.255.255.248/29 | 1A-1 .249, 1A-2 .250, 1B-1 .251, 1B-2 .252, adresse virtuelle 1A .253, adresse virtuelle 1B .254 | Seul lien entre les deux paires |
| DMZ, 172.16.1.0/24 | SRV-WEB .10, SW-DMZ .250, nœuds .252 et .253, passerelle .254 | Publiée par SRV-FWL-1A |
| VPN nomade, 10.1.250.0/24 | Distribuées aux clients VPN | Un /24 couvre bien plus que les 75 salariés |
| pfsync 1A, 10.255.254.0/30 | 1A-1 .1, 1A-2 .2 | Câble direct, non routé |
| pfsync 1B, 10.255.254.4/30 | 1B-1 .5, 1B-2 .6 | Câble direct, non routé |
| S2D, 10.1.241.0/24 et 10.1.242.0/24 | HV-01 .1, HV-02 .2 sur chaque réseau | Deux liens 25 GbE directs, un réseau par lien comme le demande SMB Multichannel |
| WAN opérateur A, 203.0.113.0/29 | Box .1, adresse virtuelle .2, 1A-1 .3, 1A-2 .4 | Bloc /29 exigé pour la haute disponibilité |
| WAN opérateur B, 198.51.100.0/29 | Box .1, adresse virtuelle .2, 1A-1 .3, 1A-2 .4 | Même découpage |

**Atelier (10.2.0.0/16).** SRV-FWL-2A est un boîtier unique, il porte donc directement la passerelle .254 de chaque VLAN.

| Équipement ou VLAN | Adresse | Remarque |
| --- | --- | --- |
| SRV-DC-03 | 10.2.10.1 | RODC et DNS |
| SRV-DHCP-03 | 10.2.10.20 | Kea, étendues relayées par SRV-FWL-2A |
| SRV-BCK-02 | 10.2.11.1 | Copie secondaire des sauvegardes, physique |
| SRV-BCK-02, carte de gestion | 10.2.11.11 | Reste dans le VLAN isolé |
| SRV-HV-03 | 10.2.100.11 | Hôte Hyper-V, interface de gestion |
| SRV-HV-03, carte de gestion | 10.2.100.21 | Gestion à distance |
| SW-ATELIER | 10.2.100.31 | Commutateur unique |
| Bornes WiFi | 10.2.100.41 et .42 | Deux bornes |
| VLAN 80 Atelier | 10.2.80.0/24 | DHCP de .10 à .200 |
| VLAN 160 Imprimantes | 10.2.160.0/24 | Réservations de .10 à .49 |
| VLAN 170 WiFi professionnel | 10.2.170.0/24 | DHCP de .10 à .200 |
| WAN opérateur A | 192.0.2.10 | Adresse fixe, extrémité du tunnel IPsec |
| WAN opérateur B (4G) | Adresse dynamique | SRV-FWL-2A initie le tunnel de secours |
| VLAN OT et SRV-DC-OT | À définir | Fixés avec la décision sur la forêt de l'atelier |

# Annexe B, règles de filtrage

Les règles sont présentées telles qu'elles sont configurées sur la maquette. Chaque interface se termine par le blocage par défaut de pfSense, journalisé.

## Aliases

| Alias | Contenu |
| --- | --- |
| H_DC / H_PDC | 10.1.10.1, 10.1.10.2 / 10.1.10.1 |
| H_FILES, H_DHCP | 10.1.10.30-31, 10.1.10.20-21 |
| H_PKI, H_DOCKER | 10.1.10.11, 10.1.10.40 |
| H_PROXY, H_RSYSLOG | 10.1.10.50, 10.1.12.1 |
| H_SRV_ADMIN | 10.1.100.1 |
| H_FWL_GUI | 10.1.100.254 (1B), 10.255.255.253 (1A), 10.2.100.254 (2A) |
| H_FWL_1A | 10.255.255.253 (sur 1B) |
| N_RFC1918, N_SIEGE | Plages privées, 10.1.0.0/16 |
| N_ATELIER, N_SERVEURS_ATELIER, N_POSTES_ATELIER | 10.2.0.0/16, 10.2.10.0/24, 10.2.80.0/24 |
| H_DC_ATELIER, H_DHCP_ATELIER, H_BCK_ATELIER | 10.2.10.1, 10.2.10.20, 10.2.11.1 |
| H_FWL_2A, H_PC_ATELIER | 10.2.10.254 (sur 1B), 10.2.100.1 (sur 2A) |
| P_AD_CLIENT_TCP | 53, 88, 135, 389, 445, 464, 636, 3268-3269, 9389, 49152-65535 |
| P_AD_CLIENT_UDP | 53, 88, 123, 389, 464 |
| P_AD_ADMIN_TCP | 2222, 3389, 5985, 5986 |
| P_RSAT_TCP | 135, 445, 49152-65535 |
| P_WEB, P_PROXY, P_SYSLOG_TLS | 80 et 443, 3128, 6514 |

## SRV-FWL-1A, interface transit

| N° | Source | Destination | Port | Action |
| --- | --- | --- | --- | --- |
| 1 | H_SRV_ADMIN | Pare-feu | 443 | Autoriser |
| 2 | N_SIEGE | Toute | TCP 25 | Bloquer |
| 3 | H_DC | ! N_RFC1918 | 53 | Autoriser |
| 4 | H_PDC | ! N_RFC1918 | UDP 123 | Autoriser |
| 5 | H_PROXY | ! N_RFC1918 | P_WEB | Autoriser (seule sortie web du siège) |
| 6 | 10.255.255.254 | ! N_RFC1918 | P_WEB | Autoriser (mises à jour de 1B) |
| 7 | N_SIEGE | N_ATELIER | Tout | Autoriser (filtré par 1B et 2A) |
| 8 | Toute | Toute | Tout | Bloquer et journaliser |

## SRV-FWL-1A, IPsec (trafic venu de l'atelier)

| N° | Source | Destination | Port | Action |
| --- | --- | --- | --- | --- |
| I1 | N_ATELIER | N_SIEGE | Tout | Autoriser (filtré par 1B) |
| I2 | Toute | Toute | Tout | Bloquer et journaliser (pas d'Internet pour l'atelier via le siège) |

## SRV-FWL-1B, VLAN Serveurs

| N° | Source | Destination | Port | Action |
| --- | --- | --- | --- | --- |
| S1 | H_DHCP | Pare-feu | UDP 67 | Autoriser (relais) |
| S2 | H_DC | ! N_RFC1918 | 53 | Autoriser |
| S3 | H_PDC | ! N_RFC1918 | UDP 123 | Autoriser |
| S4 | Serveurs | H_RSYSLOG | P_SYSLOG_TLS | Autoriser |
| S8, S9 | H_DC | H_DC_ATELIER | P_AD_CLIENT_TCP / UDP | Autoriser (réplication avec le RODC) |
| S5 | Serveurs | VLAN 11 | Tout | Bloquer et journaliser |
| S6 | Serveurs | N_RFC1918 | Tout | Bloquer et journaliser |
| S7 | H_PROXY | ! N_RFC1918 | P_WEB | Autoriser (seul serveur à sortir) |

## SRV-FWL-1B, modèle des VLANs utilisateurs

Appliqué à Direction, RH, Compta, Commerce, B. Études, S. Technique, IT et WiFi professionnel.

| N° | Source | Destination | Port | Action |
| --- | --- | --- | --- | --- |
| U1 | VLAN | H_DC | P_AD_CLIENT_TCP | Autoriser |
| U2 | VLAN | H_DC | P_AD_CLIENT_UDP | Autoriser |
| U3 | VLAN | H_FILES | 445 | Autoriser |
| U4 | VLAN | H_DOCKER | 443 | Autoriser |
| U5 | VLAN | H_PKI | 80 | Autoriser |
| U6 | VLAN | H_PROXY | P_PROXY | Autoriser (navigation) |
| U7 | VLAN | N_RFC1918 | Tout | Bloquer et journaliser |

Le VLAN IT ajoute avant U7 une règle vers H_SRV_ADMIN en TCP 3389. Aucune règle n'autorise la sortie directe vers Internet.

## SRV-FWL-1B, VLAN Journaux

| N° | Source | Destination | Port | Action |
| --- | --- | --- | --- | --- |
| J1 | H_RSYSLOG | H_DC | 53 | Autoriser |
| J2 | H_RSYSLOG | H_DC | UDP 123 | Autoriser |
| J3 | H_RSYSLOG | H_PROXY | P_PROXY | Autoriser (mises à jour) |
| J4 | Toute | Toute | Tout | Bloquer et journaliser |

## SRV-FWL-1B, VLAN Administration

| N° | Source | Destination | Port | Action |
| --- | --- | --- | --- | --- |
| A1, A2 | H_SRV_ADMIN | H_DC | P_AD_CLIENT_TCP / UDP | Autoriser |
| A3 | H_SRV_ADMIN | Serveurs | P_AD_ADMIN_TCP | Autoriser |
| A4 | H_SRV_ADMIN | H_FILES | P_RSAT_TCP | Autoriser |
| A5 | H_SRV_ADMIN | H_PKI | P_RSAT_TCP | Autoriser |
| A6 | H_SRV_ADMIN | H_PKI | 80 | Autoriser |
| A7 | H_SRV_ADMIN | H_DOCKER | 443 | Autoriser |
| A8 | H_SRV_ADMIN | H_FWL_GUI | 443 | Autoriser |
| A9 | H_SRV_ADMIN | H_RSYSLOG | TCP 2222 | Autoriser |
| A10 | H_SRV_ADMIN | N_SIEGE | ICMP | Autoriser |
| A12, A13 | H_SRV_ADMIN | H_DC_ATELIER | P_AD_CLIENT_TCP / UDP | Autoriser (consoles AD sur le RODC) |
| A14 | H_SRV_ADMIN | N_ATELIER | P_AD_ADMIN_TCP | Autoriser |
| A15 | H_SRV_ADMIN | N_ATELIER | ICMP | Autoriser |
| A11 | Toute | Toute | Tout | Bloquer et journaliser |

## SRV-FWL-1B, interface transit

| N° | Source | Destination | Port | Action |
| --- | --- | --- | --- | --- |
| T1 | H_FWL_1A | H_DC | 53 | Autoriser |
| T2 | H_FWL_1A | H_DC | TCP 636 | Autoriser (LDAPS de 1A) |
| T3 | H_FWL_1A | H_RSYSLOG | UDP 514 | Autoriser (journaux de 1A) |
| T5, T6 | H_DC_ATELIER | H_DC | P_AD_CLIENT_TCP / UDP | Autoriser (réplication du RODC) |
| T7, T8 | N_POSTES_ATELIER | H_DC | P_AD_CLIENT_TCP / UDP | Autoriser |
| T9 | N_POSTES_ATELIER | H_FILES | 445 | Autoriser (partages) |
| T10 | N_SERVEURS_ATELIER | H_RSYSLOG | P_SYSLOG_TLS | Autoriser |
| T11, T12 | H_FWL_2A | H_DC | 53, TCP 636 | Autoriser (DNS et LDAPS de 2A) |
| T13 | H_FWL_2A | H_RSYSLOG | UDP 514 | Autoriser (journaux de 2A) |
| T14, T15 | N_POSTES_ATELIER | H_DOCKER, H_PKI | 443, 80 | Autoriser (GLPI, CRL) |
| T4 | Toute | Toute | Tout | Bloquer et journaliser |

## SRV-FWL-2A, VLAN Serveurs de l'atelier

| N° | Source | Destination | Port | Action |
| --- | --- | --- | --- | --- |
| AS1 | H_DHCP_ATELIER | Pare-feu | UDP 67 | Autoriser (relais) |
| AS2, AS3 | H_DC_ATELIER | H_DC | P_AD_CLIENT_TCP / UDP | Autoriser (réplication) |
| AS4 | H_DC_ATELIER | ! N_RFC1918 | 53 | Autoriser (redirecteurs DNS) |
| AS5 | Serveurs | H_RSYSLOG | P_SYSLOG_TLS | Autoriser |
| AS6 | Serveurs | ! N_RFC1918 | P_WEB | Autoriser (mises à jour, sortie directe sur la maquette) |
| AS7 | Serveurs | VLAN 11 | Tout | Bloquer et journaliser |
| AS8 | Serveurs | N_RFC1918 | Tout | Bloquer et journaliser |

## SRV-FWL-2A, VLAN Atelier (postes)

| N° | Source | Destination | Port | Action |
| --- | --- | --- | --- | --- |
| AP1 | Toute | Toute | UDP 67 | Autoriser (requêtes DHCP) |
| AP2, AP3 | VLAN | H_DC_ATELIER | P_AD_CLIENT_TCP / UDP | Autoriser (RODC local) |
| AP4, AP5 | VLAN | H_DC | P_AD_CLIENT_TCP / UDP | Autoriser (DC du siège) |
| AP6 | VLAN | H_FILES | 445 | Autoriser |
| AP7, AP8 | VLAN | H_DOCKER, H_PKI | 443, 80 | Autoriser (GLPI, CRL) |
| AP9 | VLAN | ! N_RFC1918 | P_WEB | Autoriser (navigation directe sur la maquette, proxy en cible) |
| AP10 | Toute | Toute | Tout | Bloquer et journaliser |

## SRV-FWL-2A, VLAN Backup et Administration

| N° | Source | Destination | Port | Action |
| --- | --- | --- | --- | --- |
| AB1, AB2 | H_BCK_ATELIER | H_DC_ATELIER | 53, UDP 123 | Autoriser |
| AB3 | H_BCK_ATELIER | ! N_RFC1918 | P_WEB | Autoriser (mises à jour) |
| AB4 | Toute | Toute | Tout | Bloquer et journaliser (règles Veeam à venir) |
| AA1 | H_PC_ATELIER | Pare-feu | 443 | Autoriser (console de secours) |
| AA2 | Toute | Toute | Tout | Bloquer et journaliser |

## SRV-FWL-2A, IPsec (trafic venu du siège)

| N° | Source | Destination | Port | Action |
| --- | --- | --- | --- | --- |
| R1, R2 | H_DC | H_DC_ATELIER | P_AD_CLIENT_TCP / UDP | Autoriser |
| R3, R4 | H_SRV_ADMIN | H_DC_ATELIER | P_AD_CLIENT_TCP / UDP | Autoriser |
| R5 | H_SRV_ADMIN | N_ATELIER | P_AD_ADMIN_TCP | Autoriser |
| R6 | H_SRV_ADMIN | H_FWL_GUI | 443 | Autoriser |
| R7 | H_SRV_ADMIN | N_ATELIER | ICMP | Autoriser |
| R8 | Toute | Toute | Tout | Bloquer et journaliser |

Le trafic émis par SRV-FWL-2A lui-même (LDAPS, DNS, journaux) part avec l'adresse 10.2.10.254, grâce à une route statique vers 10.1.0.0/16 par sa propre interface Serveurs. C'est la méthode documentée par Netgate pour qu'un pare-feu utilise un tunnel IPsec.
