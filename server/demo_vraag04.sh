#!/bin/bash
# =====================================================================
# server/demo_vraag04.sh  -  demo: poort van een venv-app vrijmaken voor Docker
#                            zonder de andere app te onderbreken
# Draait op: de CML-server (ubuntu-te)
# Gebruik:
#   bash ~/flask-deployment/server/demo_vraag04.sh demo     -> beginsituatie + demo
#   bash ~/flask-deployment/server/demo_vraag04.sh herstel  -> beginsituatie terugzetten
#   bash ~/flask-deployment/server/demo_vraag04.sh docker   -> (na de vraag) alles terug in Docker
# =====================================================================
S="$HOME/flask-deployment/server"
toon_poorten() { sudo ss -lntp | grep -E ':(5050|5555) ' | sed 's/^/   /'; }
wacht() { sleep 3; }

case "$1" in
demo)
    echo "== 0. Beginsituatie: beide apps als venv-proces"
    sudo docker stop flask-app flask-app-login >/dev/null 2>&1
    [ -x "$HOME/venvs/flask_app/bin/python" ] || bash "$S/prep_venv.sh"
    bash "$S/stop_venv.sh" flask_app >/dev/null; bash "$S/stop_venv.sh" flask_app_login >/dev/null
    bash "$S/start_venv.sh" flask_app; bash "$S/start_venv.sh" flask_app_login
    wacht; toon_poorten

    echo; echo "== 1. PID en proces controleren VOOR het stoppen"
    echo "   PID-bestand ~/flask_run/flask_app.pid = $(cat ~/flask_run/flask_app.pid)"
    ps -o pid,user,etime,cmd -p "$(cat ~/flask_run/flask_app.pid)" | sed 's/^/   /'

    echo; echo "== 2. Enkel flask_app stoppen (stop_venv.sh, via het PID)"
    bash "$S/stop_venv.sh" flask_app

    echo; echo "== 3. Is poort 5050 vrij? (ss -lntp)"
    toon_poorten
    echo "   -> enkel 5555 luistert nog"

    echo; echo "== 4. Werkt de andere app nog?"
    echo -n "   https://localhost:5555/health -> "; curl -sk https://localhost:5555/health; echo

    echo; echo "== 5. Docker gebruikt nu poort 5050"
    sudo docker start flask-app >/dev/null; wacht
    toon_poorten
    echo -n "   http://localhost:5050/health  -> "; curl -s localhost:5050/health; echo
    echo -n "   https://localhost:5555/health -> "; curl -sk https://localhost:5555/health; echo
    echo; echo ">>> Beginsituatie terugzetten: bash ~/flask-deployment/server/demo_vraag04.sh herstel"
    ;;
herstel)
    echo "== Beginsituatie herstellen: container weg van 5050, venv-app terug"
    sudo docker stop flask-app >/dev/null 2>&1
    bash "$S/start_venv.sh" flask_app
    wacht; toon_poorten
    echo -n "   http://localhost:5050/health  -> "; curl -s localhost:5050/health; echo
    echo -n "   https://localhost:5555/health -> "; curl -sk https://localhost:5555/health; echo
    echo "   -> beide apps draaien weer als venv-proces (python op 5050 en 5555)"
    echo; echo ">>> Na de vraag alles terug in Docker: bash ~/flask-deployment/server/demo_vraag04.sh docker"
    ;;
docker)
    bash "$S/stop_venv.sh" flask_app; bash "$S/stop_venv.sh" flask_app_login
    sudo docker start flask-app flask-app-login >/dev/null; wacht
    sudo docker ps --format 'table {{.Names}}\t{{.Status}}\t{{.Ports}}'
    ;;
*)  echo "Gebruik: bash $0 demo | herstel | docker" ;;
esac
