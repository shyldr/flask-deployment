#!/bin/bash
# =====================================================================
# labvm/setup_alles.sh  -  ALLES VANAF NUL met één script
# Draait op: LABVM (of laptop met Git Bash + VPN naar de sandbox)
# Start:     ./labvm/setup_alles.sh            (Docker, standaard)
#            ./labvm/setup_alles.sh venv       (Python venv)
#
# Vooraf (eenmalig per sandbox, in CML): lab cml/flask_deploy_lab.yaml
# importeren en starten. Router-1 en ubuntu-te krijgen dan automatisch
# hun IP's, NAT/PAT, DNS en gebruiker (startconfiguratie in de YAML).
#
# Dit script doet daarna de rest:
#   1. SSH-sleutel van LABVM op de server zetten (inloggen zonder wachtwoord)
#      -> enkel de allereerste keer vraagt ssh-copy-id het serverwachtwoord
#   2. op de server een deploy key maken (read-only toegang tot de privé repo)
#   3. die deploy key op GitHub zetten met de GitHub CLI (gh), of je toont
#      hem en voegt hem zelf toe als gh er niet is
#   4. de volledige deployment starten (deploy_docker.sh of deploy_venv.sh)
# Bestaat iets al (sleutel, toegang), dan wordt die stap overgeslagen:
# het script mag je dus meerdere keren uitvoeren.
# =====================================================================
set -e
source "$(dirname "$0")/config.sh"
MODE="${1:-docker}"
# eigenaar/naam van de repo uit de URL halen: git@github.com:shyldr/flask-deployment.git -> shyldr/flask-deployment
REPO_SLUG=$(echo "$REPO_URL" | sed -E 's#^.*github\.com[:/]##; s#\.git$##')

titel "1. Inloggen op de server zonder wachtwoord ($SERVER_USER@$SERVER_HOST:$SSH_PORT)"
[ -f "$HOME/.ssh/id_ed25519" ] || ssh-keygen -q -t ed25519 -N "" -f "$HOME/.ssh/id_ed25519"
if ssh -p "$SSH_PORT" -o BatchMode=yes -o StrictHostKeyChecking=accept-new -o ConnectTimeout=10 \
       "$SERVER_USER@$SERVER_HOST" true 2>/dev/null; then
    echo "   sleutel staat al op de server"
else
    echo "   sleutel kopiëren met ssh-copy-id -> typ EENMALIG het wachtwoord van de server"
    if command -v ssh-copy-id >/dev/null; then
        ssh-copy-id -p "$SSH_PORT" -i "$HOME/.ssh/id_ed25519.pub" "$SERVER_USER@$SERVER_HOST"
    else
        # Git Bash op Windows heeft soms geen ssh-copy-id: zelfde werk met ssh + cat
        ssh -p "$SSH_PORT" -o StrictHostKeyChecking=accept-new "$SERVER_USER@$SERVER_HOST" \
            'mkdir -p ~/.ssh && chmod 700 ~/.ssh && cat >> ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys' \
            < "$HOME/.ssh/id_ed25519.pub"
    fi
fi
op_server 'echo "   OK: verbonden met $(hostname) zonder wachtwoord"; sudo -n true && echo "   OK: sudo zonder wachtwoord"'

titel "2. Deploy key op de server"
PUB=$(op_server '
    mkdir -p ~/.ssh && chmod 700 ~/.ssh
    [ -f ~/.ssh/flask_deploy_key ] || ssh-keygen -q -t ed25519 -N "" -C "ubuntu-te deploy key $(date +%F)" -f ~/.ssh/flask_deploy_key
    grep -q flask_deploy_key ~/.ssh/config 2>/dev/null || printf "Host github.com\n    IdentityFile ~/.ssh/flask_deploy_key\n    IdentitiesOnly yes\n    StrictHostKeyChecking accept-new\n" >> ~/.ssh/config
    chmod 600 ~/.ssh/config
    cat ~/.ssh/flask_deploy_key.pub')
echo "   publieke sleutel: ${PUB:0:40}..."

titel "3. Toegang van de server tot GitHub ($REPO_SLUG)"
heeft_toegang() { op_server "git ls-remote $REPO_URL >/dev/null 2>&1"; }
if heeft_toegang; then
    echo "   de server kan de repo al lezen"
else
    if command -v gh >/dev/null && gh auth status >/dev/null 2>&1; then
        TMP=$(mktemp); echo "$PUB" > "$TMP"
        gh repo deploy-key add "$TMP" --repo "$REPO_SLUG" --title "ubuntu-te $(date +%F_%H%M)"
        rm -f "$TMP"
        echo "   deploy key (read-only) toegevoegd met gh"
    else
        echo "   gh (GitHub CLI) niet beschikbaar of niet ingelogd. Voeg deze sleutel zelf toe:"
        echo "   https://github.com/$REPO_SLUG/settings/keys/new  (Allow write access: UIT)"
        echo
        echo "$PUB"
        echo
        read -r -p "   Druk op Enter zodra de sleutel op GitHub staat... "
    fi
    for i in 1 2 3 4 5; do heeft_toegang && break; sleep 3; done
    heeft_toegang || { echo "   FOUT: de server kan $REPO_URL nog niet lezen"; exit 1; }
    echo "   OK: de server kan de repo lezen"
fi

titel "4. Volledige deployment ($MODE)"
if [ "$MODE" = "venv" ]; then
    "$(dirname "$0")/deploy_venv.sh"
else
    "$(dirname "$0")/deploy_docker.sh"
fi
titel "KLAAR: open http://$ROUTER_EXT_IP:$APP_EXT_PORT en https://$ROUTER_EXT_IP:$LOGIN_EXT_PORT"
