# Convention de nommage des aliases pfSense (validée le 09/12)

- Préfixe de type : **H_** hôte(s), **N_** réseau(x), **P_** port(s), **U_** URL/table.
- MAJUSCULES et underscores (pfSense n'accepte que a-z, A-Z, 0-9 et _). 31 caractères maximum.
- Suffixe **_TCP** / **_UDP** pour les alias de ports propres à un protocole.
- Site ajouté seulement si ambiguïté (H_DC_ATELIER).
- Noms identiques sur SRV-FWL-1A, 1B et 2A. Description obligatoire (rôle).

| Alias | Pare-feu | Contenu |
|---|---|---|
| H_DC | 1A, 1B | 10.1.10.1, 10.1.10.2 |
| H_PDC | 1A, 1B | 10.1.10.1 |
| H_FILES | 1B | 10.1.10.30, 10.1.10.31 |
| H_DHCP | 1B | 10.1.10.20, 10.1.10.21 |
| H_PKI | 1B | 10.1.10.11 |
| H_DOCKER | 1B | 10.1.10.40 |
| H_SRV_ADMIN | 1A, 1B | 10.1.100.1 |
| H_FWL_GUI | 1B | 10.1.100.254, 10.255.255.253 (webGUI 1B et 1A) |
| H_DC_ATELIER | 2A | 10.2.10.1 (livrable) |
| N_RFC1918 | 1A, 1B | 10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16 |
| N_SIEGE | 1A, 1B | 10.1.0.0/16 |
| N_POSTES_SIEGE | 1B | VLANs utilisateurs (maquette : 20, 30, 90) |
| P_AD_CLIENT_TCP | 1B | 53, 88, 135, 389, 445, 464, 636, 3268:3269, 9389, 49152:65535 |
| P_AD_CLIENT_UDP | 1B | 53, 88, 123, 389, 464 |
| P_AD_ADMIN_TCP | 1B | 2222, 3389, 5985 (5986) |
| P_RSAT_TCP | 1B | 135, 445, 49152:65535 |
| P_WEB | 1A, 1B | 80, 443 |
| P_VEEAM | 1B (plus tard) | 6160, 6162, 10005, 2500:3300 |
