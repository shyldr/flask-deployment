#!/bin/bash
# Wordt door scripts/deploy_docker.sh (LABVM) via SSH op de server uitgevoerd.
set -e
umask 022
BASE_DIR="${BASE_DIR:-$HOME/deploy}"
REPO_DIR="$BASE_DIR/flask-deployment"
REPO_URL="${REPO_URL:?REPO_URL ontbreekt}"
BRANCH="${BRANCH:-main}"

echo "== [server] 0. venv-versie (deel 1) stoppen om poort 5050/5555 vrij te maken"
for APP in flask_app flask_app_login; do
    PIDF="$BASE_DIR/run/$APP.pid"
    if [ -f "$PIDF" ] && kill -0 "$(cat "$PIDF")" 2>/dev/null; then
        kill "$(cat "$PIDF")" && echo "   $APP (venv) gestopt"
    fi
    rm -f "$PIDF"
done

echo "== [server] 1. Prep-script uitvoeren"
bash "$BASE_DIR/bin/prep_docker.sh"

echo "== [server] 2. Laatste versie ophalen uit GitHub ($BRANCH)"
if [ -d "$REPO_DIR/.git" ]; then
    git -C "$REPO_DIR" fetch --quiet origin "$BRANCH"
    git -C "$REPO_DIR" reset --hard "origin/$BRANCH"
else
    git clone --branch "$BRANCH" "$REPO_URL" "$REPO_DIR"
fi
VERSION=$(git -C "$REPO_DIR" rev-parse --short HEAD)
echo "   versie $VERSION"

echo "== [server] 3. Docker-images bouwen"
for APP in flask_app flask_app_login; do
    sudo docker build -q -t "$APP:latest" -t "$APP:$VERSION" "$REPO_DIR/$APP"
done

echo "== [server] 4. Vorige containers stoppen en verwijderen"
for APP in flask_app flask_app_login; do
    if sudo docker ps -a --format '{{.Names}}' | grep -qx "$APP"; then
        sudo docker rm -f "$APP" >/dev/null && echo "   oude container $APP verwijderd"
    fi
done

echo "== [server] 5. Nieuwe containers starten met port mapping"
if [ ! -f "$BASE_DIR/secret.env" ]; then
    ( umask 077; echo "SECRET_KEY=$(python3 -c 'import secrets; print(secrets.token_hex(32))')" > "$BASE_DIR/secret.env" )
fi
sudo docker run -d --name flask_app --restart unless-stopped \
    -p 5050:5050 flask_app:latest >/dev/null
sudo docker run -d --name flask_app_login --restart unless-stopped \
    -p 5555:5555 --env-file "$BASE_DIR/secret.env" \
    -v login_data:/home/flask_app_login/data flask_app_login:latest >/dev/null

echo "== [server] 6. Controle"
for i in $(seq 1 30); do
    curl -s -o /dev/null http://127.0.0.1:5050/health && curl -sk -o /dev/null https://127.0.0.1:5555/health && break
    sleep 1
done
sudo docker ps --format 'table {{.Names}}\t{{.Image}}\t{{.Status}}\t{{.Ports}}'
echo -n "   flask_app       -> "; curl -s  http://127.0.0.1:5050/health; echo
echo -n "   flask_app_login -> "; curl -sk https://127.0.0.1:5555/health; echo
echo "== [server] Deployment (Docker) voltooid, versie $VERSION."
