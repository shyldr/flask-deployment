#!/bin/bash
# =====================================================================
# Deel 1 - Stap 5: Deployment automatiseren (Python venv)
# Draait OP DE LABVM. Voert via SSH op de CML Linux-server uit:
#   1. de laatste versie van de apps ophalen uit GitHub
#   2. het prep-script (scripts/prep_venv.sh) uitvoeren
#   3. beide Flask-applicaties starten in hun virtual environment
#
# Gebruik:  ./scripts/deploy_venv.sh
# Standaard: SSH via Static PAT op router-1 (10.10.20.201:2222 -> ubuntu-te:22)
# Aanpassen: SERVER=10.123.0.254 SSH_PORT=22 ./scripts/deploy_venv.sh
# =====================================================================
set -e
SERVER="${SERVER:-10.10.20.201}"
SSH_PORT="${SSH_PORT:-2222}"
SSH_USER="${SSH_USER:-cisco}"
REPO_URL="${REPO_URL:-git@github.com:shyldr/flask-deployment.git}"   # privé repo -> deploy key
BRANCH="${BRANCH:-main}"
HERE="$(cd "$(dirname "$0")" && pwd)"

# Eén SSH-verbinding hergebruiken (wachtwoord maar één keer typen)
SSH_OPTS=(-p "$SSH_PORT" -o StrictHostKeyChecking=accept-new
          -o ControlMaster=auto -o ControlPath="$HOME/.ssh/cm-%r@%h:%p" -o ControlPersist=120)
mkdir -p "$HOME/.ssh"

echo ">> Deployment (venv) naar $SSH_USER@$SERVER:$SSH_PORT"
ssh "${SSH_OPTS[@]}" "$SSH_USER@$SERVER" "mkdir -p ~/deploy/bin && cat > ~/deploy/bin/deploy_venv_remote.sh" \
    < "$HERE/server/deploy_venv_remote.sh"
ssh -t "${SSH_OPTS[@]}" "$SSH_USER@$SERVER" \
    "REPO_URL='$REPO_URL' BRANCH='$BRANCH' bash ~/deploy/bin/deploy_venv_remote.sh"
echo ">> Klaar. Test: ./scripts/test_e2e.sh"
