#!/bin/bash
# =====================================================================
# labvm/deploy_venv.sh  -  DEEL 1: geautomatiseerde deployment met Python venv
# Draait op: LABVM. Alles op de server gebeurt via SSH (functie op_server).
# Start:     cd ~/flask-deployment && ./labvm/deploy_venv.sh
#            (of: bash labvm/deploy_venv.sh  als het script geen uitvoerrecht heeft)
#
# Stappen:
#   1. verbinding met de server testen (SSH)
#   2. code ophalen: de eerste keer git clone, daarna git pull
#   3. server/prep_venv.sh uitvoeren op de server
#   4. backup van de database, daarna draaiende apps netjes stoppen
#      (venv via PID-bestand, containers die dezelfde poort gebruiken)
#   5. beide apps starten met nohup ... & en de PID bewaren ($!)
#   6. testen met curl en de commit op de server vergelijken met GitHub
# Lokaal (op LABVM) draaien enkel: echo, curl (externe test) en ssh zelf.
# =====================================================================
set -e
source "$(dirname "$0")/config.sh"
R="$REPO_DIR_ON_SERVER"

titel "1. SSH-verbinding met $SERVER_USER@$SERVER_HOST:$SSH_PORT"
op_server 'echo "   verbonden met $(hostname), gebruiker $(whoami)"'

titel "2. Laatste versie ophalen uit GitHub ($BRANCH)"
op_server "
    set -e
    if [ -d $R/.git ]; then
        echo '   repo bestaat al -> git pull'
        git -C $R pull --ff-only origin $BRANCH
    else
        echo '   eerste keer -> git clone'
        GIT_SSH_COMMAND='ssh -o StrictHostKeyChecking=accept-new' git clone --branch $BRANCH $REPO_URL $R
    fi
    git -C $R log --oneline -1"

titel "3. Preparation script op de server"
op_server "bash $R/server/prep_venv.sh"

titel "4. Backup database en draaiende apps stoppen"
op_server "bash $R/server/backup_db.sh"
op_server "
    set -e
    # containers die poort 5050 of 5555 gebruiken stoppen (niet verwijderen)
    if command -v docker >/dev/null && sudo docker info >/dev/null 2>&1; then
        for P in $APP_PORT $LOGIN_PORT; do
            for C in \$(sudo docker ps -q --filter publish=\$P); do
                sudo docker stop \$C >/dev/null && echo \"   container \$C op poort \$P gestopt\"
            done
        done
    fi
    bash $R/server/stop_venv.sh flask_app
    bash $R/server/stop_venv.sh flask_app_login"

titel "5. Beide apps starten (nohup, op de achtergrond)"
op_server "bash $R/server/start_venv.sh flask_app && bash $R/server/start_venv.sh flask_app_login"

titel "6. Testen"
op_server "
    for i in \$(seq 1 20); do
        curl -s -o /dev/null http://localhost:$APP_PORT/health &&
        curl -sk -o /dev/null https://localhost:$LOGIN_PORT/health && break
        sleep 1
    done
    echo -n '   op de server  flask_app       : '; curl -s  http://localhost:$APP_PORT/health; echo
    echo -n '   op de server  flask_app_login : '; curl -sk https://localhost:$LOGIN_PORT/health; echo
    ss -lntp | grep -E ':($APP_PORT|$LOGIN_PORT) '"
# extern testen vanaf LABVM zelf (via de Static PAT van router-1); 000 = geen verbinding
echo "   extern (vanaf LABVM) http://$ROUTER_EXT_IP:$APP_EXT_PORT  -> HTTP $(curl -s  -o /dev/null -w '%{http_code}' --max-time 5 "http://$ROUTER_EXT_IP:$APP_EXT_PORT/" || true)"
echo "   extern (vanaf LABVM) https://$ROUTER_EXT_IP:$LOGIN_EXT_PORT -> HTTP $(curl -sk -o /dev/null -w '%{http_code}' --max-time 5 "https://$ROUTER_EXT_IP:$LOGIN_EXT_PORT/" || true)"

op_server "
    SERVER_COMMIT=\$(git -C $R rev-parse HEAD)
    GITHUB_COMMIT=\$(git -C $R ls-remote origin refs/heads/$BRANCH | cut -f1)
    echo \"   commit op de server : \$SERVER_COMMIT\"
    echo \"   commit op GitHub    : \$GITHUB_COMMIT\"
    [ \"\$SERVER_COMMIT\" = \"\$GITHUB_COMMIT\" ] && echo '   => gelijk: de server draait de laatste versie' || echo '   => VERSCHILLEND!'"
titel "Deployment (venv) klaar"
