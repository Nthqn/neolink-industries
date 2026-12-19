# SRV-DOCKER, déploiement Zabbix 8.0 + GLPI 11.0 (phase 1, HTTP)

## 1. Fichiers (sur SRV-DOCKER)
```bash
sudo mkdir -p /opt/docker/nginx/conf.d
sudo nano /opt/docker/compose.yaml                 # coller compose.yaml
sudo nano /opt/docker/nginx/conf.d/neolink.conf    # coller neolink.conf
```

## 2. Mots de passe (générés, jamais écrits dans le compose)
```bash
sudo tee /opt/docker/.env > /dev/null <<EOT
ZBX_DB_USER=zabbix
ZBX_DB_PASSWORD=$(openssl rand -hex 24)
GLPI_DB_NAME=glpi
GLPI_DB_USER=glpi
GLPI_DB_PASSWORD=$(openssl rand -hex 24)
EOT
sudo chmod 600 /opt/docker/.env
```

## 3. Validation puis démarrage
```bash
cd /opt/docker
sudo docker compose config --quiet && echo "Compose OK"
sudo docker compose pull
sudo docker compose up -d
sudo docker compose ps -a
sudo docker compose exec proxy nginx -t
```
- `zabbix-db-init` doit finir en `Exited (0)`, les autres en `Up` ou `healthy`.
- Premier démarrage de GLPI : installation automatique de la base, 1 à 3 min (`sudo docker compose logs -f glpi`).

## 4. DNS (SRV-ADMIN, PowerShell)
```powershell
Add-DnsServerResourceRecordA     -ComputerName SRV-DC-01 -ZoneName neolink.internal -Name SRV-DOCKER -IPv4Address 10.1.10.40
Add-DnsServerResourceRecordCName -ComputerName SRV-DC-01 -ZoneName neolink.internal -Name zabbix -HostNameAlias srv-docker.neolink.internal
Add-DnsServerResourceRecordCName -ComputerName SRV-DC-01 -ZoneName neolink.internal -Name glpi   -HostNameAlias srv-docker.neolink.internal
Resolve-DnsName zabbix.neolink.internal; Resolve-DnsName glpi.neolink.internal
```

## 5. pfSense SRV-FWL-1B (phase 1, temporaire)
- Règle 5 : ajouter TCP 80 vers l'alias DOCKER (retiré au passage en 443).
- Règles 13 et 14 (agents, SNMP) : à créer quand on ajoutera les hôtes.

## 6. Premiers accès (depuis SRV-ADMIN)
- http://zabbix.neolink.internal : `Admin` / `zabbix`, changer le mot de passe tout de suite.
- http://glpi.neolink.internal : comptes par défaut `glpi/glpi`, `tech/tech`, `normal/normal`, `post-only/postonly`, changer ou désactiver les quatre.
