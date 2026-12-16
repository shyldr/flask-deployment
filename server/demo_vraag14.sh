#!/bin/bash
# =====================================================================
# server/demo_vraag14.sh  -  demo: app op de achtergrond, PID, deactivate, afmelden
# Draait op: de CML-server (ubuntu-te)
# Gebruik:
#   bash ~/flask-deployment/server/demo_vraag14.sh start    -> app starten, PID tonen
#   exit                                                    -> afmelden (console logt opnieuw in)
#   bash ~/flask-deployment/server/demo_vraag14.sh check    -> draait ze nog? daarna stoppen
# De demo gebruikt poort 5060, zodat de Docker-apps op 5050/5555 blijven draaien.
# =====================================================================
PORT=5060
PIDFILE=/tmp/demo14.pid
LOG=/tmp/demo14.log
APPDIR="$HOME/flask-deployment/flask_app"
VENV="$HOME/venvs/flask_app"

case "$1" in
start)
    [ -x "$VENV/bin/python" ] || bash "$HOME/flask-deployment/server/prep_venv.sh"
    # oude demo opruimen, zodat er maar één app draait
    [ -f "$PIDFILE" ] && kill "$(cat "$PIDFILE")" 2>/dev/null; sleep 1

    echo "== 1. Zo doet mijn deploy-script het (server/start_venv.sh):"
    grep -n 'nohup\|\$!' "$HOME/flask-deployment/server/start_venv.sh"

    echo; echo "== 2. venv activeren en de app op de achtergrond starten"
    source "$VENV/bin/activate"
    echo "   python = $(which python)"
    cd "$APPDIR"
    echo "   PORT=$PORT nohup python -u flask_app.py > $LOG 2>&1 &"
    PORT=$PORT nohup python -u flask_app.py > "$LOG" 2>&1 &
    echo $! > "$PIDFILE"
    echo "   \$! = PID $(cat "$PIDFILE")  -> bewaard in $PIDFILE"

    echo; echo "== 3. deactivate"
    deactivate
    echo "   python nu = $(which python3)  (alleen het PATH van mijn shell is veranderd)"
    sleep 2
    echo -n "   app antwoordt nog: "; curl -s localhost:$PORT/health; echo
    ps -o pid,ppid,tty,etime,cmd -p "$(cat "$PIDFILE")"

    echo; echo ">>> Typ nu:  exit   (afmelden), en daarna:"
    echo ">>> bash ~/flask-deployment/server/demo_vraag14.sh check"
    ;;
check)
    [ -f "$PIDFILE" ] || { echo "Eerst: bash $0 start"; exit 1; }
    echo "== 4. Na het afmelden: draait de app nog?"
    ps -o pid,ppid,tty,etime,cmd -p "$(cat "$PIDFILE")" || echo "   proces niet gevonden"
    echo -n "   app antwoordt: "; curl -s localhost:$PORT/health || echo "geen antwoord"; echo
    echo "   (PPID 1 = overgenomen door systemd, TTY ? = hangt aan geen terminal meer)"

    echo; echo "== 5. Stoppen met de bewaarde PID"
    echo "   kill $(cat "$PIDFILE")"
    kill "$(cat "$PIDFILE")"; sleep 1
    echo -n "   app antwoordt: "; curl -s localhost:$PORT/health || echo "geen antwoord meer -> gestopt"
    rm -f "$PIDFILE"
    ;;
*)
    echo "Gebruik: bash $0 start   |   bash $0 check"
    ;;
esac
