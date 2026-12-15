#!/bin/bash
# =====================================================================
# server/prep_docker.sh  -  DEEL 2, preparation script (Docker)
# Draait op: de CML-server (ubuntu-te)
# Start:     bash ~/flask-deployment/server/prep_docker.sh
#            (labvm/deploy_docker.sh doet dit automatisch via SSH)
#
# Wat het doet:
#   1. mappen maken
#   2. controleren of git en Docker er zijn (command -v), anders installeren (docker.io)
#   3. de Docker-service activeren en starten (systemctl enable --now docker)
#   4. Docker testen met "docker info" en "docker run --rm hello-world"
#   5. geheime sleutel voor de login-app (eenmalig)
# Mag meerdere keren draaien: alles wat al in orde is, blijft ongewijzigd.
# =====================================================================
set -e
source "$(dirname "$0")/settings.sh"

echo "== [prep_docker] 1. Mappen maken"
mkdir -p "$LOG_DIR" "$BACKUP_DIR"

echo "== [prep_docker] 2. Software controleren"
NEED=""
command -v git    >/dev/null || NEED="$NEED git"
command -v docker >/dev/null || NEED="$NEED docker.io"
if [ -n "$NEED" ]; then
    echo "   ontbreekt:$NEED -> installeren met apt"
    sudo apt-get update -q || true      # sandbox-filter blokkeert security.ubuntu.com (zie README)
    sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -q $NEED
else
    echo "   git en docker zijn al geïnstalleerd: $(command -v docker)"
fi

echo "== [prep_docker] 3. Docker-service activeren en starten"
# enable = ook automatisch starten na een reboot; --now = nu meteen starten
sudo systemctl enable --now docker
echo "   docker-service: $(systemctl is-active docker)"

echo "== [prep_docker] 4. Werking van Docker controleren"
sudo docker info --format '   Docker {{.ServerVersion}}, containers: {{.Containers}}, images: {{.Images}}'
sudo docker run --rm hello-world | grep "Hello from Docker"

echo "== [prep_docker] 5. Geheime sleutel voor de login-app"
if [ -f "$SECRET_FILE" ]; then
    echo "   $SECRET_FILE bestaat al"
else
    ( umask 077; echo "SECRET_KEY=$(python3 -c 'import secrets; print(secrets.token_hex(32))')" > "$SECRET_FILE" )
    echo "   $SECRET_FILE aangemaakt (chmod 600)"
fi
echo "== [prep_docker] Klaar."
