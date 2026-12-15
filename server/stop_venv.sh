#!/bin/bash
# =====================================================================
# server/stop_venv.sh <appnaam>  -  stopt ÉÉN venv-app, de andere blijft draaien
# Draait op: de CML-server
# Start:     bash ~/flask-deployment/server/stop_venv.sh flask_app
#            bash ~/flask-deployment/server/stop_venv.sh flask_app_login
#
# Hoe: lees het PID uit ~/flask_run/<app>.pid en stuur "kill" (SIGTERM) naar
# dat proces. Geen PID-bestand (bv. app manueel gestart)? Dan zoeken we het
# python-proces dat op de poort van de app luistert (ss -lntp).
# =====================================================================
set -e
source "$(dirname "$0")/settings.sh"

APP="$1"
[ -n "$APP" ] || { echo "Gebruik: $0 flask_app|flask_app_login"; exit 1; }
PORT=$(port_of "$APP")
PIDFILE="$RUN_DIR/$APP.pid"

if [ -f "$PIDFILE" ] && kill -0 "$(cat "$PIDFILE")" 2>/dev/null; then
    PID=$(cat "$PIDFILE")
    kill "$PID"
    echo "   $APP gestopt (PID $PID uit $PIDFILE)"
else
    # zoek een python-proces op de poort (enkel processen van deze gebruiker zijn zichtbaar)
    PID=$(ss -lntpH "sport = :$PORT" 2>/dev/null | grep -o 'python[^,]*",pid=[0-9]*' | grep -o '[0-9]*$' | head -1 || true)
    if [ -n "$PID" ]; then
        kill "$PID"
        echo "   $APP gestopt (PID $PID gevonden via poort $PORT)"
    else
        echo "   $APP draaide niet als venv-proces -> niets te stoppen"
    fi
fi
rm -f "$PIDFILE"

# even wachten tot de poort echt vrij is
for i in 1 2 3 4 5 6 7 8 9 10; do
    ss -lntH "sport = :$PORT" | grep -q . || break
    sleep 1
done
