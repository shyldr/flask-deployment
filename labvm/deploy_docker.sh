#!/bin/bash
# =====================================================================
# labvm/deploy_docker.sh  -  deployment (docker) gestart VANAF LABVM
# Draait op: LABVM. Voert via SSH server/deploy_docker.sh uit op de server.
# Start:     ./labvm/deploy_docker.sh
# Lokaal draaien enkel ssh en de externe curl-test; al de rest draait op de server.
# =====================================================================
set -e
source "$(dirname "$0")/config.sh"
R="$REPO_DIR_ON_SERVER"

titel "Verbinden met $SERVER_USER@$SERVER_HOST:$SSH_PORT en code ophalen"
op_server "if [ -d $R/.git ]; then git -C $R pull --ff-only origin $BRANCH; else git clone --branch $BRANCH $REPO_URL $R; fi"

titel "server/deploy_docker.sh uitvoeren OP DE SERVER"
op_server "REPO_URL=$REPO_URL BRANCH=$BRANCH bash $R/server/deploy_docker.sh"

titel "Externe test vanaf LABVM (via Static PAT op router-1)"
echo "   http://$ROUTER_EXT_IP:$APP_EXT_PORT/health  -> $(curl -s --max-time 5 http://$ROUTER_EXT_IP:$APP_EXT_PORT/health || echo 'niet bereikbaar')"
echo "   https://$ROUTER_EXT_IP:$LOGIN_EXT_PORT/health -> $(curl -sk --max-time 5 https://$ROUTER_EXT_IP:$LOGIN_EXT_PORT/health || echo 'niet bereikbaar')"
