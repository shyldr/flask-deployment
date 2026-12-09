#!/bin/bash
# Wordt door scripts/deploy_venv.sh (LABVM) via SSH op de server uitgevoerd.
set -e
umask 022                                           # geen world-writable mappen
BASE_DIR="${BASE_DIR:-$HOME/deploy}"
REPO_DIR="$BASE_DIR/flask-deployment"
REPO_URL="${REPO_URL:?REPO_URL ontbreekt}"
BRANCH="${BRANCH:-main}"
APPS="flask_app flask_app_login"
mkdir -p "$BASE_DIR/run" "$BASE_DIR/logs"

echo "== [server] Draaiende versie stoppen (indien aanwezig)"
for APP in $APPS; do
    PIDF="$BASE_DIR/run/$APP.pid"
    if [ -f "$PIDF" ] && kill -0 "$(cat "$PIDF")" 2>/dev/null; then
        kill "$(cat "$PIDF")" && echo "   $APP gestopt (PID $(cat "$PIDF"))"
    fi
    rm -f "$PIDF"
done
sleep 1

echo "== [server] 1. Laatste versie ophalen uit GitHub ($BRANCH)"
command -v git >/dev/null || { sudo apt-get update -y && sudo apt-get install -y git; }
if [ -d "$REPO_DIR/.git" ]; then
    git -C "$REPO_DIR" fetch --quiet origin "$BRANCH"
    git -C "$REPO_DIR" reset --hard "origin/$BRANCH"
else
    git clone --branch "$BRANCH" "$REPO_URL" "$REPO_DIR"
fi
git -C "$REPO_DIR" log --oneline -1

echo "== [server] 2. Prep-script uitvoeren"
BASE_DIR="$BASE_DIR" REPO_DIR="$REPO_DIR" bash "$REPO_DIR/scripts/prep_venv.sh"

echo "== [server] 3. Beide Flask-applicaties starten in hun venv"
# SECRET_KEY eenmalig genereren en buiten de repo bewaren (chmod 600)
if [ ! -f "$BASE_DIR/secret.env" ]; then
    ( umask 077; echo "SECRET_KEY=$(python3 -c 'import secrets; print(secrets.token_hex(32))')" > "$BASE_DIR/secret.env" )
fi
set -a; . "$BASE_DIR/secret.env"; set +a
export DB_PATH="$BASE_DIR/data/login.db"            # database buiten de repo

for APP in $APPS; do
    cd "$REPO_DIR/$APP"
    nohup "$BASE_DIR/venvs/$APP/bin/python" "$APP.py" > "$BASE_DIR/logs/$APP.log" 2>&1 &
    echo $! > "$BASE_DIR/run/$APP.pid"
    echo "   $APP gestart, PID $(cat "$BASE_DIR/run/$APP.pid"), log $BASE_DIR/logs/$APP.log"
done

echo "== [server] 4. Controle"
for i in $(seq 1 20); do
    curl -s  -o /dev/null http://127.0.0.1:5050/health && curl -sk -o /dev/null https://127.0.0.1:5555/health && break
    sleep 1
done
ss -lntp | grep -E ':(5050|5555)\b' || true
echo -n "   flask_app       http://localhost:5050/health  -> "; curl -s  http://127.0.0.1:5050/health; echo
echo -n "   flask_app_login https://localhost:5555/health -> "; curl -sk https://127.0.0.1:5555/health; echo
echo "== [server] Deployment (venv) voltooid."
