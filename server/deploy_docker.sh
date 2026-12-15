#!/bin/bash
# =====================================================================
# server/deploy_docker.sh  -  DEEL 2: volledige deployment met Docker
# Draait op: de CML-server (ubuntu-te), rechtstreeks in de console
# Start:     bash ~/flask-deployment/server/deploy_docker.sh
# (labvm/deploy_docker.sh doet exact hetzelfde, maar dan via SSH vanaf LABVM)
#
#   1. laatste versie ophalen (clone of pull)
#   2. prep_docker.sh (Docker installeren indien nodig, starten, testen)
#   3. images bouwen: flask-app-image en flask-app-login-image
#   4. backup database; venv-apps stoppen (zelfde poorten)
#   5. oude containers verwijderen, ALLEEN als ze bestaan (geen fout bij 2e keer)
#   6. nieuwe containers starten (-d, --restart unless-stopped, -p, -v volume)
#   7. docker ps, docker port, curl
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

titel "2. Preparation script (Docker)"
bash "$R/server/prep_docker.sh"

titel "3. Docker-images bouwen"
VERSIE=$(git -C "$R" rev-parse --short HEAD)
sudo docker build -t flask-app-image:latest       -t "flask-app-image:$VERSIE"       "$R/flask_app"
sudo docker build -t flask-app-login-image:latest -t "flask-app-login-image:$VERSIE" "$R/flask_app_login"
sudo docker images | grep -E 'REPOSITORY|flask-app'

titel "4. Backup database en venv-apps stoppen"
bash "$R/server/backup_db.sh"
bash "$R/server/stop_venv.sh" flask_app
bash "$R/server/stop_venv.sh" flask_app_login

titel "5. Oude containers verwijderen (alleen als ze bestaan)"
for C in flask-app flask-app-login flask_app flask_app_login; do
    if sudo docker ps -a --format '{{.Names}}' | grep -qx "$C"; then
        sudo docker rm -f "$C" >/dev/null && echo "   oude container $C verwijderd"
    fi
done

titel "6. Nieuwe containers starten"
sudo docker run -d --name flask-app --restart unless-stopped \
    -p 5050:5050 flask-app-image
sudo docker run -d --name flask-app-login --restart unless-stopped \
    -p 5555:5555 \
    -v flask_login_data:/app/data \
    -e DATABASE_PATH=/app/data/users.db \
    --env-file "$HOME/flask_secret.env" \
    flask-app-login-image

titel "7. Controle"
for i in $(seq 1 20); do
    curl -s -o /dev/null http://localhost:5050/health && curl -sk -o /dev/null https://localhost:5555/health && break
    sleep 1
done
sudo docker ps --format 'table {{.Names}}\t{{.Image}}\t{{.Status}}\t{{.Ports}}'
echo "   docker port flask-app      : $(sudo docker port flask-app | tr '\n' ' ')"
echo "   docker port flask-app-login: $(sudo docker port flask-app-login | tr '\n' ' ')"
echo -n "   curl flask_app       : "; curl -s  http://localhost:5050/health; echo
echo -n "   curl flask_app_login : "; curl -sk https://localhost:5555/health; echo
echo "   commit server: $VERSIE   GitHub: $(git -C "$R" ls-remote origin "refs/heads/$BRANCH" | cut -c1-7)"
titel "Deployment (Docker) klaar: extern http://10.10.20.201:50505 en https://10.10.20.201:50555"
