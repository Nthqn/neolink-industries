#!/usr/bin/env bash
# 10 - Mises à jour hebdomadaires d'un serveur Debian 13, tracées dans syslog (SRV-RSYSLOG)
# root, cron : 0 6 * * 2 /usr/local/sbin/update_debian.sh   (ajouter --reboot pour redémarrer si besoin)
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

apt-get update -q
PAQUETS=$(apt-get -s upgrade | awk '/^Inst/ {print $2}' | tr '\n' ' ')
[ -z "$PAQUETS" ] && { logger -t update_debian "Aucune mise à jour"; exit 0; }
logger -t update_debian "Mise à jour : $PAQUETS"

# --force-confold garde les fichiers de configuration modifiés localement
apt-get -y -q -o Dpkg::Options::="--force-confold" upgrade
apt-get -y -q autoremove --purge

if [ -f /var/run/reboot-required ]; then
    if [ "${1:-}" = "--reboot" ]; then
        logger -t update_debian "Redémarrage dans 1 minute"; shutdown -r +1
    else
        logger -t update_debian "Redémarrage nécessaire, à planifier"
    fi
fi
