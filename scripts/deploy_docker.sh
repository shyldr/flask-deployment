#!/bin/bash
# =====================================================================
# Deel 2 - Stap 5: Deployment automatiseren (Docker)
# Draait OP DE LABVM. Voert via SSH op de CML Linux-server uit:
#   1. het prep-script (scripts/prep_docker.sh) uitvoeren
#   2. de laatste versie van de GitHub-repository ophalen
#   3. de Docker-images bouwen
#   4. eventuele vorige containers stoppen en verwijderen
#   5. de nieuwe containers starten met port mapping 5050:5050 en 5555:5555
#
# Gebruik:  ./scripts/deploy_docker.sh
# =====================================================================
set -e
SERVER="${SERVER:-10.10.20.201}"
SSH_PORT="${SSH_PORT:-2222}"
SSH_USER="${SSH_USER:-cisco}"
REPO_URL="${REPO_URL:-git@github.com:shyldr/flask-deployment.git}"   # privé repo -> deploy key
BRANCH="${BRANCH:-main}"
HERE="$(cd "$(dirname "$0")" && pwd)"

SSH_OPTS=(-p "$SSH_PORT" -o StrictHostKeyChecking=accept-new
          -o ControlMaster=auto -o ControlPath="$HOME/.ssh/cm-%r@%h:%p" -o ControlPersist=120)
mkdir -p "$HOME/.ssh"

echo ">> Deployment (Docker) naar $SSH_USER@$SERVER:$SSH_PORT"
# het prep-script moet vóór de git-stap draaien (installeert o.a. git en Docker)
ssh "${SSH_OPTS[@]}" "$SSH_USER@$SERVER" "mkdir -p ~/deploy/bin && cat > ~/deploy/bin/prep_docker.sh" < "$HERE/prep_docker.sh"
ssh "${SSH_OPTS[@]}" "$SSH_USER@$SERVER" "cat > ~/deploy/bin/deploy_docker_remote.sh" < "$HERE/server/deploy_docker_remote.sh"
ssh -t "${SSH_OPTS[@]}" "$SSH_USER@$SERVER" \
    "REPO_URL='$REPO_URL' BRANCH='$BRANCH' bash ~/deploy/bin/deploy_docker_remote.sh"
echo ">> Klaar. Test: ./scripts/test_e2e.sh"
