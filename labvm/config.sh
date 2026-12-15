#!/bin/bash
# =====================================================================
# labvm/config.sh  -  instellingen voor ALLE scripts in labvm/
# Draait op: LABVM (of je laptop met VPN naar de sandbox)
# Wordt niet apart gestart: de andere scripts laden het in met "source".
# Elke waarde kan je bij het starten overschrijven, bv.:
#   SERVER_HOST=10.123.0.254 SSH_PORT=22 ./labvm/deploy_venv.sh
# =====================================================================

# SSH naar de CML-server. In de DevNet-sandbox bereik je ubuntu-te via
# Static PAT op router-1: 10.10.20.201:2222 -> 10.123.0.254:22
SERVER_USER="${SERVER_USER:-cisco}"
SERVER_HOST="${SERVER_HOST:-10.10.20.201}"
SSH_PORT="${SSH_PORT:-2222}"

# CML-controller van de sandbox (REST API) en de naam van het lab
CML_HOST="${CML_HOST:-10.10.20.161}"
CML_USER="${CML_USER:-developer}"
LAB_TITLE="${LAB_TITLE:-Flask Deploy Week 8}"

# Adressen voor de tests
SERVER_IP="${SERVER_IP:-10.123.0.254}"          # intern adres van ubuntu-te
ROUTER_EXT_IP="${ROUTER_EXT_IP:-10.10.20.201}"  # buiten-adres van router-1

# Poorten: intern (op de server) en extern (Static PAT op de router)
APP_PORT=5050;   APP_EXT_PORT=50505      # 5050 is extern gereserveerd in CML -> 50505
LOGIN_PORT=5555; LOGIN_EXT_PORT=50555

# GitHub-repo (publiek): de server haalt de code op via HTTPS, zonder sleutel.
# Er staan geen geheimen in de repo (zie .gitignore): database en SECRET_KEY
# blijven op de server.
REPO_URL="${REPO_URL:-https://github.com/shyldr/flask-deployment.git}"
BRANCH="${BRANCH:-main}"
REPO_DIR_ON_SERVER='~/flask-deployment'

# SSH-opties: één verbinding hergebruiken (ControlMaster), zodat je een
# eventueel wachtwoord maar één keer typt en het script sneller loopt.
mkdir -p "$HOME/.ssh"
SSH_OPTS=(-p "$SSH_PORT" -o StrictHostKeyChecking=accept-new)
# ControlMaster werkt niet in Git Bash op Windows (MINGW/MSYS): daar zonder
case "$(uname -s)" in
    MINGW*|MSYS*|CYGWIN*) ;;
    *) SSH_OPTS+=(-o ControlMaster=auto -o ControlPath="$HOME/.ssh/cm-%r@%h:%p" -o ControlPersist=120) ;;
esac

# op_server <commando>: voert een commando uit OP DE SERVER (via SSH)
op_server() {
    ssh "${SSH_OPTS[@]}" "$SERVER_USER@$SERVER_HOST" "$@"
}

# titel <tekst>: duidelijke blokken in de uitvoer
titel() {
    echo
    echo "=================================================================="
    echo "== $*"
    echo "=================================================================="
}
