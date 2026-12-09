#!/bin/bash
# =====================================================================
# Deel 2 - Stap 3: Preparation script (Docker)
# Draait OP de Linux-server (ubuntu-te):
#   1. de nodige folders creëren
#   2. Docker installeren indien nodig (+ git)
#   3. de Docker-service activeren en starten
#   4. de werking van Docker controleren (docker info + hello-world)
# Gebruik:  bash prep_docker.sh
# =====================================================================
set -e
umask 022
BASE_DIR="${BASE_DIR:-$HOME/deploy}"

echo "== [prep-docker] 1. Folders creëren onder $BASE_DIR"
mkdir -p "$BASE_DIR" "$BASE_DIR/bin" "$BASE_DIR/logs"

echo "== [prep-docker] 2. Software controleren"
NEED=""
command -v git    >/dev/null || NEED="$NEED git"
command -v docker >/dev/null || NEED="$NEED docker.io"
if [ -n "$NEED" ]; then
    echo "   ontbreekt:$NEED -> installeren met apt"
    sudo apt-get update -y -q
    sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -q $NEED
else
    echo "   git en docker zijn al geïnstalleerd"
fi

echo "== [prep-docker] 3. Docker-service activeren en starten"
if [ -d /run/systemd/system ]; then
    sudo systemctl enable --now docker
    systemctl is-active docker
elif ! sudo docker info >/dev/null 2>&1; then   # systemen zonder systemd
    sudo service docker start 2>/dev/null || \
        sudo sh -c "nohup dockerd > $BASE_DIR/logs/dockerd.log 2>&1 &"
fi
for i in $(seq 1 30); do sudo docker info >/dev/null 2>&1 && break; sleep 1; done
ME="${USER:-$(id -un)}"
id -nG "$ME" | grep -qw docker || sudo usermod -aG docker "$ME"

echo "== [prep-docker] 4. Werking van Docker controleren"
sudo docker version --format '   Client {{.Client.Version}} / Server {{.Server.Version}}'
sudo docker info --format '   Containers: {{.Containers}}  Images: {{.Images}}  Storage: {{.Driver}}'
sudo docker run --rm hello-world | grep -m1 "Hello from Docker"
echo "== [prep-docker] Klaar."
