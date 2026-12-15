#!/bin/bash
# =====================================================================
# server/deploy_venv.sh  -  DEEL 1: volledige deployment met Python venv
# Draait op: de CML-server (ubuntu-te), rechtstreeks in de console
# Start:     bash ~/flask-deployment/server/deploy_venv.sh
# (labvm/deploy_venv.sh doet exact hetzelfde, maar dan via SSH vanaf LABVM)
#
#   1. laatste versie ophalen (git clone de eerste keer, anders git pull)
#   2. prep_venv.sh (software, mappen, venv's, pip install)
#   3. backup van de database; draaiende apps stoppen (venv + containers op 5050/5555)
#   4. beide apps starten met nohup ... & en PID bewaren ($!)
#   5. testen met curl en commit vergelijken met GitHub
# =====================================================================
set -e
REPO_URL="${REPO_URL:-https://github.com/shyldr/flask-deployment.git}"
BRANCH="${BRANCH:-main}"
R="$HOME/flask-deployment"
titel() { echo; echo "=================================================================="; echo "== $*"; echo "=================================================================="; }

titel "1. Laatste versie ophalen uit GitHub ($BRANCH)"
if [ -d "$R/.git" ]; then git -C "$R" pull --ff-only origin "$BRANCH"
else git clone --branch "$BRANCH" "$REPO_URL" "$R"; fi
git -C "$R" log --oneline -1

titel "2. Preparation script"
bash "$R/server/prep_venv.sh"

titel "3. Backup database en draaiende apps stoppen"
bash "$R/server/backup_db.sh"
if command -v docker >/dev/null && sudo docker info >/dev/null 2>&1; then
    for P in 5050 5555; do
        for C in $(sudo docker ps -q --filter publish=$P); do
            sudo docker stop "$C" >/dev/null && echo "   container $C op poort $P gestopt"
        done
    done
fi
bash "$R/server/stop_venv.sh" flask_app
bash "$R/server/stop_venv.sh" flask_app_login

titel "4. Beide apps starten (nohup, op de achtergrond)"
bash "$R/server/start_venv.sh" flask_app
bash "$R/server/start_venv.sh" flask_app_login

titel "5. Testen"
for i in $(seq 1 20); do
    curl -s -o /dev/null http://localhost:5050/health && curl -sk -o /dev/null https://localhost:5555/health && break
    sleep 1
done
echo -n "   flask_app       : "; curl -s  http://localhost:5050/health; echo
echo -n "   flask_app_login : "; curl -sk https://localhost:5555/health; echo
ss -lntp | grep -E ':(5050|5555) '
echo "   commit server: $(git -C "$R" rev-parse --short HEAD)   GitHub: $(git -C "$R" ls-remote origin "refs/heads/$BRANCH" | cut -c1-7)"
titel "Deployment (venv) klaar"
