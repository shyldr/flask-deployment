#!/bin/bash
# =====================================================================
# labvm/deploy_docker.sh  -  DEEL 2: geautomatiseerde deployment met Docker
# Draait op: LABVM. Alles op de server gebeurt via SSH (functie op_server).
# Start:     cd ~/flask-deployment && ./labvm/deploy_docker.sh
#
# Volgorde:
#   1. server/prep_docker.sh uitvoeren
#   2. laatste versie ophalen (clone of pull)
#   3. images bouwen: flask-app-image en flask-app-login-image
#   4. backup database; venv-apps stoppen (zelfde poorten)
#   5. oude containers stoppen en verwijderen, ALLEEN als ze bestaan
#      -> een tweede uitvoering geeft geen fout ("name already in use")
#   6. nieuwe containers starten (docker run -d --restart unless-stopped)
#   7. docker ps, docker port en curl-test van beide apps
# De database zit in het named volume flask_login_data: docker rm wist ze NIET.
# =====================================================================
set -e
source "$(dirname "$0")/config.sh"
R="$REPO_DIR_ON_SERVER"

titel "0. SSH-verbinding met $SERVER_USER@$SERVER_HOST:$SSH_PORT"
op_server 'echo "   verbonden met $(hostname)"'

titel "1+2. Laatste versie ophalen en preparation script uitvoeren"
op_server "
    set -e
    if [ -d $R/.git ]; then git -C $R pull --ff-only origin $BRANCH
    else GIT_SSH_COMMAND='ssh -o StrictHostKeyChecking=accept-new' git clone --branch $BRANCH $REPO_URL $R; fi
    git -C $R log --oneline -1
    bash $R/server/prep_docker.sh"

titel "3. Docker-images bouwen"
op_server "
    set -e
    cd $R
    VERSIE=\$(git rev-parse --short HEAD)
    sudo docker build -t flask-app-image:latest       -t flask-app-image:\$VERSIE       flask_app
    sudo docker build -t flask-app-login-image:latest -t flask-app-login-image:\$VERSIE flask_app_login
    sudo docker images | grep -E 'REPOSITORY|flask-app'"

titel "4. Backup database en venv-apps stoppen"
op_server "bash $R/server/backup_db.sh"
op_server "bash $R/server/stop_venv.sh flask_app; bash $R/server/stop_venv.sh flask_app_login"

titel "5. Oude containers stoppen en verwijderen (alleen als ze bestaan)"
op_server "
    set -e
    # flask_app / flask_app_login = namen uit mijn eerste versie (9 dec)
    for C in flask-app flask-app-login flask_app flask_app_login; do
        if sudo docker ps -a --format '{{.Names}}' | grep -qx \$C; then
            sudo docker rm -f \$C >/dev/null && echo \"   oude container \$C verwijderd\"
        fi
    done
    # Eenmalige migratie: oud volume login_data (user.db) -> nieuw volume flask_login_data (users.db)
    if ! sudo docker volume inspect flask_login_data >/dev/null 2>&1 &&
         sudo docker volume inspect login_data >/dev/null 2>&1; then
        sudo docker volume create flask_login_data >/dev/null
        OUD=\$(sudo docker volume inspect -f '{{ .Mountpoint }}' login_data)
        NIEUW=\$(sudo docker volume inspect -f '{{ .Mountpoint }}' flask_login_data)
        sudo cp \$OUD/user.db \$NIEUW/users.db 2>/dev/null && echo '   oude accounts overgezet naar volume flask_login_data' || true
    fi"

titel "6. Nieuwe containers starten"
op_server "
    set -e
    sudo docker run -d --name flask-app --restart unless-stopped \
        -p $APP_PORT:5050 flask-app-image
    sudo docker run -d --name flask-app-login --restart unless-stopped \
        -p $LOGIN_PORT:5555 \
        -v flask_login_data:/app/data \
        -e DATABASE_PATH=/app/data/users.db \
        --env-file ~/flask_secret.env \
        flask-app-login-image"

titel "7. Controle"
op_server "
    for i in \$(seq 1 20); do
        curl -s -o /dev/null http://localhost:$APP_PORT/health &&
        curl -sk -o /dev/null https://localhost:$LOGIN_PORT/health && break
        sleep 1
    done
    sudo docker ps --format 'table {{.Names}}\t{{.Image}}\t{{.Status}}\t{{.Ports}}'
    echo '   docker port flask-app      :' \$(sudo docker port flask-app)
    echo '   docker port flask-app-login:' \$(sudo docker port flask-app-login)
    echo -n '   curl flask_app       : '; curl -s  http://localhost:$APP_PORT/health; echo
    echo -n '   curl flask_app_login : '; curl -sk https://localhost:$LOGIN_PORT/health; echo
    echo \"   commit op de server: \$(git -C $R rev-parse --short HEAD)  GitHub: \$(git -C $R ls-remote origin refs/heads/$BRANCH | cut -c1-7)\""
echo -n "   extern http://$ROUTER_EXT_IP:$APP_EXT_PORT/health -> "
curl -s --max-time 5 "http://$ROUTER_EXT_IP:$APP_EXT_PORT/health" || echo "niet bereikbaar vanaf deze machine"
echo
titel "Deployment (Docker) klaar"
