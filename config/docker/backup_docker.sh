#!/usr/bin/env bash
# backup_docker.sh : export des bases Zabbix (PostgreSQL) et GLPI (MariaDB) et de la configuration Docker
# Cron : 0 21 * * * /usr/local/bin/backup_docker.sh
set -euo pipefail

COMPOSE_DIR="/opt/docker"            # contient compose.yaml et .env (Zabbix, GLPI, proxy)
DEST="/srv/backup/docker"            # dossier inclus dans la sauvegarde Veeam
RETENTION_JOURS=14
HORODATAGE="$(date +%Y%m%d_%H%M)"
TAG="backup_docker"
DC="docker compose --project-directory $COMPOSE_DIR"

log() { logger -t "$TAG" "$1"; echo "$1"; }   # syslog, transmis à SRV-RSYSLOG

# Vérifie qu'un export existe et n'est pas vide, sinon supprime et arrête
controle() {
    if [ ! -s "$1" ]; then
        log "ERREUR : export vide ou absent ($1)"
        rm -f "$1"
        exit 1
    fi
}

mkdir -p "$DEST"
chmod 700 "$DEST"                    # le .env contient des mots de passe

# Zabbix : format personnalisé (compressé, restauration sélective avec pg_restore)
ZBX="$DEST/zabbix_db_${HORODATAGE}.dump"
if ! $DC exec -T zabbix-db pg_dump -U zabbix -d zabbix -Fc > "$ZBX"; then
    log "ERREUR : échec de pg_dump (Zabbix)"; rm -f "$ZBX"; exit 1
fi
controle "$ZBX"

# GLPI : --single-transaction donne un export cohérent sans bloquer les tables InnoDB.
# Les identifiants sont lus dans l'environnement du conteneur, ils n'apparaissent pas ici.
GLPI="$DEST/glpi_db_${HORODATAGE}.sql.gz"
if ! $DC exec -T glpi-db sh -c \
        'exec mariadb-dump --single-transaction -u"$MARIADB_USER" -p"$MARIADB_PASSWORD" "$MARIADB_DATABASE"' \
        | gzip > "$GLPI"; then
    log "ERREUR : échec de mariadb-dump (GLPI)"; rm -f "$GLPI"; exit 1
fi
controle "$GLPI"

# Copie de la définition des conteneurs pour reconstruire l'hôte à l'identique
tar -czf "$DEST/docker_conf_${HORODATAGE}.tar.gz" -C "$COMPOSE_DIR" compose.yaml .env

# Rotation des anciennes sauvegardes
find "$DEST" -type f -mtime +"$RETENTION_JOURS" -delete

log "OK : sauvegarde terminée (Zabbix $(du -h "$ZBX" | cut -f1), GLPI $(du -h "$GLPI" | cut -f1))"
