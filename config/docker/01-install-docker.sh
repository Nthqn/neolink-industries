#!/usr/bin/env bash
# SRV-DOCKER, installation Docker Engine (dépôt officiel) avec stockage dans /srv
# Source : https://docs.docker.com/engine/install/debian/ et https://docs.docker.com/engine/daemon/
set -euo pipefail

# 1. Paquets non officiels éventuels
sudo apt remove -y $(dpkg --get-selections docker.io docker-compose docker-doc docker-buildx podman-docker containerd runc 2>/dev/null | cut -f1) || true

# 2. Dépôt Docker
sudo apt update
sudo apt install -y ca-certificates curl
sudo install -m 0755 -d /etc/apt/keyrings
sudo curl -fsSL https://download.docker.com/linux/debian/gpg -o /etc/apt/keyrings/docker.asc
sudo chmod a+r /etc/apt/keyrings/docker.asc
sudo tee /etc/apt/sources.list.d/docker.sources > /dev/null <<EOT
Types: deb
URIs: https://download.docker.com/linux/debian
Suites: $(. /etc/os-release && echo "$VERSION_CODENAME")
Components: stable
Architectures: $(dpkg --print-architecture)
Signed-By: /etc/apt/keyrings/docker.asc
EOT
sudo apt update

# 3. Installation
sudo apt install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

# 4. Arrêt avant de déplacer le stockage (aucune donnée encore)
sudo systemctl stop docker.socket docker containerd

# 5. Docker : data-root dans /srv + rotation des journaux des conteneurs
sudo mkdir -p /srv/docker /srv/containerd
sudo tee /etc/docker/daemon.json > /dev/null <<'EOT'
{
  "data-root": "/srv/docker",
  "log-driver": "json-file",
  "log-opts": { "max-size": "10m", "max-file": "3" }
}
EOT

# 6. containerd : depuis Engine 29 les images sont dans le stockage containerd, data-root ne suffit pas
sudo sed -i '1i root = "/srv/containerd"' /etc/containerd/config.toml

# 7. Redémarrage et contrôles
sudo systemctl start containerd docker
sudo docker info --format '{{.DockerRootDir}} | {{.Driver}}'
sudo docker run --rm hello-world
sudo du -sh /srv/docker /srv/containerd
