# SRV-FWL-1A : création et bascule de la sortie Internet

Avant : SRV-ADMIN → 1B → WAN de 1B (NAT VMware) → Internet
Après : SRV-ADMIN → 1B → TRANSIT → 1A → WAN de 1A (NAT VMware) → Internet

| | 1A | 1B |
|---|---|---|
| Carte WAN | vmnet NAT (l'actuel WAN de 1B), DHCP | n'existe plus |
| Carte TRANSIT | 10.255.255.253/30 | 10.255.255.254/30 (ancienne carte WAN) |

Les étapes sont dans l'ordre d'exécution. Internet est coupé de l'étape C à la fin de l'étape E (environ 15 min).

---

## Étape A : VMware (Virtual Network Editor)
1. Ajouter un vmnet de type **Host-only** (ce sera TRANSIT).
2. Décocher « Connect a host virtual adapter » et « Use local DHCP service ».
3. Sous-réseau imposé par VMware : 10.255.255.248 / 255.255.255.248 (sans importance, VMware ne s'en sert pas).
4. Noter le vmnet NAT utilisé aujourd'hui par le WAN de 1B.

## Étape B : créer la VM 1A et l'installer
1. VM : 1 vCPU, 512 Mo, 16 Go. Carte 1 sur le **vmnet NAT**, carte 2 sur le **vmnet TRANSIT**.
2. Installer pfSense (même version que 1B).
3. À la console, assigner : WAN = carte 1, LAN = carte 2.
4. Option 2, interface LAN : 10.255.255.253, masque **30**, pas de passerelle, pas de DHCP. À la question « revert to HTTP », répondre **n** : la webGUI reste en HTTPS avec le certificat autosigné généré à l'installation (avertissement du navigateur normal, aucun certificat à créer).
5. Option 8 (Shell), route provisoire pour pouvoir répondre à SRV-ADMIN :
   ```
   route add -net 10.1.0.0/16 10.255.255.254
   exit
   ```

**Contrôle :** la console de 1A affiche WAN avec une IP du NAT VMware, LAN = 10.255.255.253/30.

## Étape C : basculer 1B (webGUI de 1B, depuis SRV-ADMIN)
0. **Diagnostics > Backup & Restore** : télécharger une sauvegarde de 1B (retour arrière).
1. **Firewall > Rules > ADMINISTRATION** : règle Pass, TCP, source 10.1.100.1, destination 10.255.255.253, port 443, description « Admin 1A ». Apply.
2. **Interfaces > WAN** :
   - Description : TRANSIT
   - IPv4 Configuration Type : Static IPv4
   - IPv4 Address : 10.255.255.254 / 30
   - IPv4 Upstream gateway : « Add a new gateway », nom GW_1A, IP 10.255.255.253, cocher Default gateway
   - Décocher Block private networks et Block bogon networks
   - Save, Apply
3. **Firewall > NAT > Outbound** : mode « Disable Outbound NAT rule generation ». Save, Apply.
4. **System > General Setup** : DNS servers = 10.1.10.1 et 10.1.10.2, **DNS Resolution Behavior = « Use remote DNS Servers, ignore local DNS Resolver »**. Save. 1B résout alors tout via les DC (neolink.internal et Internet). Son Unbound ne peut plus faire de récursion (1A ne laisse sortir le DNS que depuis les DC) : le désactiver si aucun client ne l'utilise (Kea distribue les DC).
5. **VMware**, paramètres de la VM 1B : passer la carte WAN du vmnet NAT au **vmnet TRANSIT** (à chaud).

**Contrôle :** depuis SRV-ADMIN, `Test-NetConnection 10.255.255.253 -Port 443` → TcpTestSucceeded True.

## Étape D : configurer 1A (https://10.255.255.253 depuis SRV-ADMIN)
1. Assistant : hostname SRV-FWL-1A, domaine neolink.internal, DNS 1.1.1.1 et 9.9.9.9, fuseau Europe/Paris, WAN en DHCP, **décocher** Block RFC1918 Private Networks et Block bogon, changer le mot de passe admin.
2. **Interfaces > LAN** : description TRANSIT. Save, Apply.
3. **System > Routing > Gateways** : Add, interface TRANSIT, nom GW_1B, IP 10.255.255.254. Save, Apply.
4. **System > Routing > Static Routes** : Add, réseau 10.1.0.0/16, passerelle GW_1B. Save, Apply (remplace la route provisoire).
5. **Firewall > NAT > Outbound** : laisser **Automatic** (la doc Netgate indique que ce mode inclut les réseaux des routes statiques).

## Étape E : règles de 1A
**Firewall > Aliases** (convention : voir 00-convention-aliases.md) : H_DC (10.1.10.1, 10.1.10.2), H_PDC (10.1.10.1), H_SRV_ADMIN (10.1.100.1), N_SIEGE (10.1.0.0/16), N_RFC1918 (10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16), P_WEB (ports 80, 443).

**Firewall > Rules > TRANSIT** : créer dans cet ordre, puis supprimer « Default allow LAN to any » :

| N° | Action | Proto | Source | Destination | Port | Description |
|---|---|---|---|---|---|---|
| 1 | Pass | TCP | H_SRV_ADMIN | This Firewall | 443 | Admin 1A depuis le rebond |
| 2 | Block + log | TCP | N_SIEGE | any | 25 | Pas de SMTP direct |
| 3 | Pass | TCP/UDP | H_DC | ! N_RFC1918 | 53 | Redirecteurs DNS |
| 4 | Pass | UDP | H_PDC | ! N_RFC1918 | 123 | NTP de l'émulateur PDC |
| 5 | Pass | TCP/UDP | N_SIEGE | ! N_RFC1918 | P_WEB | Navigation (VLAN 100 déjà bloqué par 1B) |
| 5b | Pass | TCP | 10.255.255.254 | ! N_RFC1918 | P_WEB | Mises à jour et paquets de 1B |
| 6 | Block + log | any | any | any | any | Refus par défaut |

WAN de 1A : aucune règle pour l'instant (OpenVPN et IPsec plus tard).

## DNS : chaîne complète
- Postes et serveurs → DC (zone neolink.internal, récursion).
- DC → redirecteurs publics (1.1.1.1, 9.9.9.9) → 1B → 1A (règle 3, source H_DC) → Internet. Vérifier avec `Get-DnsServerForwarder` sur SRV-DC-01 : si un redirecteur pointe vers une IP de 1B, le remplacer (`Set-DnsServerForwarder -IPAddress 1.1.1.1,9.9.9.9`), sinon la requête sortirait avec la source 10.255.255.254 et serait bloquée par 1A.
- 1B → DC (étape C.4).
- 1A → son propre Unbound / 1.1.1.1 directement par le WAN (le trafic émis par le pare-feu lui-même n'est pas filtré par les règles TRANSIT).

## Étape F : tests
- SRV-DC-01 : `Resolve-DnsName www.microsoft.com` et `w32tm /resync`.
- Poste IT ou SRV-DOCKER (`curl -I https://www.debian.org`) : navigation OK. SRV-ADMIN n'a pas Internet, c'est voulu.
- 1A, **Diagnostics > States** : les sources sont en 10.1.x.x (pas 10.255.255.254).
- 1A, **System > Advanced > Admin Access** : cocher « Disable webConfigurator anti-lockout rule » (la règle 1 suffit).

## Retour arrière
Remettre la carte de 1B sur le vmnet NAT et restaurer la sauvegarde de l'étape C.0.
