#!/usr/bin/env bash
# 09 - Export des bases Zabbix (PostgreSQL) et GLPI (MariaDB) et de la configuration Docker
# SRV-DOCKER, root, cron : 0 21 * * * /usr/local/bin/backup_docker.sh
set -euo pipefail

DEST=/srv/backup/docker
DATE=$(date +%Y%m%d_%H%M)
DC="docker compose --project-directory /opt/docker"
mkdir -p "$DEST" && chmod 700 "$DEST"

# Zabbix : export cohérent même pendant l'écriture
$DC exec -T zabbix-db pg_dump -U zabbix -d zabbix -Fc > "$DEST/zabbix_$DATE.dump"

# GLPI : identifiants lus dans le conteneur, jamais écrits dans le script
$DC exec -T glpi-db sh -c 'exec mariadb-dump --single-transaction -u"$MARIADB_USER" -p"$MARIADB_PASSWORD" "$MARIADB_DATABASE"' \
    | gzip > "$DEST/glpi_$DATE.sql.gz"

# Définition des conteneurs, pour reconstruire le serveur
tar -czf "$DEST/docker_conf_$DATE.tar.gz" -C /opt/docker compose.yaml .env

# Un export vide est une erreur ; conservation 14 jours
for f in "$DEST/zabbix_$DATE.dump" "$DEST/glpi_$DATE.sql.gz"; do
    [ -s "$f" ] || { logger -t backup_docker "ERREUR export vide $f"; exit 1; }
done
find "$DEST" -type f -mtime +14 -delete
logger -t backup_docker "OK sauvegarde $DATE"
