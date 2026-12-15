#!/bin/bash
# =====================================================================
# server/setup_alles.sh  -  NA EEN WIPE: alles terug met één commando
# Draait op: de CML-server (ubuntu-te), in de console van CML
# Start (één regel, de repo hoeft er nog niet te zijn):
#   curl -sL https://raw.githubusercontent.com/shyldr/flask-deployment/main/server/setup_alles.sh | bash
# of, voor deel 1 (venv):
#   curl -sL https://raw.githubusercontent.com/shyldr/flask-deployment/main/server/setup_alles.sh | bash -s venv
#
# Wat er na een wipe nog is: router-1 en ubuntu-te krijgen hun startconfiguratie
# uit het CML-lab (IP's, NAT/PAT, DNS, gebruiker cisco). Dit script doet de rest:
#   1. de repo ophalen van GitHub (git clone, publieke repo via HTTPS)
#   2. server/deploy_docker.sh (of deploy_venv.sh): Docker installeren,
#      images bouwen, containers starten
#   3. end-to-end test (7 tests, ook geldige/ongeldige login)
# =====================================================================
set -e
MODE="${1:-docker}"
REPO_URL="https://github.com/shyldr/flask-deployment.git"
R="$HOME/flask-deployment"

echo "== Internet en GitHub controleren (via NAT op router-1)"
curl -sI --max-time 10 https://github.com | head -1

echo "== Repo ophalen"
command -v git >/dev/null || { sudo apt-get update -q || true; sudo apt-get install -y -q git; }
if [ -d "$R/.git" ]; then git -C "$R" pull --ff-only; else git clone "$REPO_URL" "$R"; fi

if [ "$MODE" = venv ]; then bash "$R/server/deploy_venv.sh"; else bash "$R/server/deploy_docker.sh"; fi

echo; echo "== End-to-end test"
bash "$R/labvm/test_e2e.sh" localhost 5050 5555
