#!/bin/bash
# =====================================================================
# labvm/status.sh  -  alles in één oogopslag
# Draait op: LABVM (alles wordt via SSH op de server opgevraagd)
# Start:     ./labvm/status.sh
# Geen set -e: een status-script moet ook doorgaan als iets niet draait.
# =====================================================================
source "$(dirname "$0")/config.sh"
R="$REPO_DIR_ON_SERVER"

op_server "
titel() { echo; echo '=================================================================='; echo \"== \$*\"; echo '=================================================================='; }

titel 'GIT: commit op de server en op GitHub'
echo \"server : \$(git -C $R log --oneline -1)\"
echo \"GitHub : \$(git -C $R ls-remote origin refs/heads/$BRANCH | cut -c1-7)\"

titel 'VENV-PROCESSEN (ps) en LUISTERENDE POORTEN (ss -lntp)'
ps -C python,python3 -o pid,user,etime,cmd || echo '(geen python-processen)'
echo
ss -lntp | grep -E 'State|:($APP_PORT|$LOGIN_PORT) '
echo '(geen \"users:\" bij een poort = het proces is van root, bv. docker-proxy)'

titel 'DOCKER: images, containers, poorten en volumes'
sudo docker images | grep -E 'REPOSITORY|flask-app' || true
echo
sudo docker ps -a --format 'table {{.Names}}\t{{.Image}}\t{{.Status}}\t{{.Ports}}'
echo
for C in flask-app flask-app-login; do echo \"docker port \$C: \$(sudo docker port \$C 2>/dev/null | tr '\n' ' ')\"; done
echo
sudo docker volume ls

titel 'LAATSTE 10 LOGREGELS'
for A in flask_app flask_app_login; do
    echo \"--- logbestand ~/flask_logs/\$A.log (venv)\"; tail -n 10 ~/flask_logs/\$A.log 2>/dev/null || echo '(geen)'
done
for C in flask-app flask-app-login; do
    echo \"--- docker logs --tail 10 \$C\"; sudo docker logs --tail 10 \$C 2>&1 || echo '(geen container)'
done

titel 'CURL-TEST (HTTP-statuscode) op de server'
echo \"flask_app       http://localhost:$APP_PORT/    -> \$(curl -s  -o /dev/null -w '%{http_code}' --max-time 5 http://localhost:$APP_PORT/)\"
echo \"flask_app_login https://localhost:$LOGIN_PORT/  -> \$(curl -sk -o /dev/null -w '%{http_code}' --max-time 5 https://localhost:$LOGIN_PORT/)\"

titel 'AANTAL GEBRUIKERS IN DE LOGIN-DATABASE'
echo \"venv   (~/flask_data/login/users.db): \$(python3 -c \"import sqlite3,os; p=os.path.expanduser('~/flask_data/login/users.db'); print(sqlite3.connect(p).execute('SELECT COUNT(*) FROM USER_HASH').fetchone()[0] if os.path.exists(p) else 'geen database')\" 2>&1)\"
echo \"docker (volume flask_login_data)     : \$(sudo docker exec flask-app-login python3 -c \"import sqlite3; print(sqlite3.connect('/app/data/users.db').execute('SELECT COUNT(*) FROM USER_HASH').fetchone()[0])\" 2>/dev/null || echo 'container draait niet')\"
"
echo
echo "Extern (vanaf deze machine):"
echo "  http://$ROUTER_EXT_IP:$APP_EXT_PORT/   -> $(curl -s  -o /dev/null -w '%{http_code}' --max-time 5 http://$ROUTER_EXT_IP:$APP_EXT_PORT/)"
echo "  https://$ROUTER_EXT_IP:$LOGIN_EXT_PORT/  -> $(curl -sk -o /dev/null -w '%{http_code}' --max-time 5 https://$ROUTER_EXT_IP:$LOGIN_EXT_PORT/)"
