#!/bin/bash
# =====================================================================
# server/start_venv.sh <appnaam>  -  start ÉÉN app op de achtergrond in haar venv
# Draait op: de CML-server
# Start:     bash ~/flask-deployment/server/start_venv.sh flask_app
#
# nohup  : de app blijft draaien als de SSH-sessie sluit (negeert het "ophang"-signaal)
# -u     : python schrijft zijn output meteen weg (unbuffered) -> direct in de log
# > log 2>&1 : gewone output (1) én foutmeldingen (2) naar hetzelfde logbestand
# &      : op de achtergrond starten;  $! = PID van dat achtergrondproces
# Er is geen "source activate" nodig: we roepen de python van de venv rechtstreeks aan.
# =====================================================================
set -e
source "$(dirname "$0")/settings.sh"

APP="$1"
[ -n "$APP" ] || { echo "Gebruik: $0 flask_app|flask_app_login"; exit 1; }
PORT=$(port_of "$APP")

if ss -lntH "sport = :$PORT" | grep -q .; then
    echo "   FOUT: poort $PORT is al in gebruik. Stop eerst: bash $REPO_DIR/server/stop_venv.sh $APP"
    exit 1
fi

if [ "$APP" = "flask_app_login" ]; then
    # Database buiten de repo + geheime sleutel uit het bestand (niet in git)
    export DATABASE_PATH="$DB_FILE"
    set -a; source "$SECRET_FILE"; set +a
fi

cd "$REPO_DIR/$APP"
nohup "$VENV_DIR/$APP/bin/python" -u "$APP.py" > "$LOG_DIR/$APP.log" 2>&1 &
echo $! > "$RUN_DIR/$APP.pid"
echo "   $APP gestart: PID $(cat "$RUN_DIR/$APP.pid"), poort $PORT, log $LOG_DIR/$APP.log"
