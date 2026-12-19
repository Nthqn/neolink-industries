# SRV-DOCKER, sauvegarde quotidienne des bases (script 9)

Exécuté en root : le script lit `/opt/docker/.env` (600 root) et le groupe `docker` donne de toute façon l'équivalent de root.

## 1. Installer le script
```bash
sudo nano /usr/local/bin/backup_docker.sh          # coller backup_docker.sh
sudo chown root:root /usr/local/bin/backup_docker.sh
sudo chmod 750 /usr/local/bin/backup_docker.sh
```

## 2. Premier test manuel
```bash
sudo /usr/local/bin/backup_docker.sh
sudo ls -lh /srv/backup/docker
sudo journalctl -t backup_docker -n 5 --no-pager
```
Attendu : trois fichiers (`zabbix_db_*.dump`, `glpi_db_*.sql.gz`, `docker_conf_*.tar.gz`), aucun à 0 octet, et une ligne « OK : sauvegarde terminée ».

## 3. Contrôle rapide du contenu
```bash
sudo zcat /srv/backup/docker/glpi_db_*.sql.gz | head -5          # en-tête mariadb-dump
sudo docker compose --project-directory /opt/docker exec -T zabbix-db \
    pg_restore --list < "$(sudo ls -t /srv/backup/docker/zabbix_db_*.dump | head -1)" | head -5
```

## 4. Planification (21 h, avant Veeam à 22 h)
```bash
sudo apt install -y cron                            # sans effet s'il est déjà présent
echo '0 21 * * * root /usr/local/bin/backup_docker.sh >/dev/null 2>&1' | sudo tee /etc/cron.d/backup-docker
sudo chmod 644 /etc/cron.d/backup-docker
```
La sortie est jetée car le script écrit déjà dans syslog (`journalctl -t backup_docker`).
