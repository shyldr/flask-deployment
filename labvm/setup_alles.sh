#!/bin/bash
# =====================================================================
# labvm/setup_alles.sh  -  ALLES VANAF NUL met één script
# Draait op: LABVM / laptop (Git Bash), met de VPN naar de sandbox aan
# Start:     ./labvm/setup_alles.sh              (Docker)
#            ./labvm/setup_alles.sh venv         (Python venv)
#            ./labvm/setup_alles.sh --ja         (bestaand lab zonder vragen wissen)
# Het enige wat je typt: het CML-wachtwoord (of zet het vooraf in CML_PASS).
#
# Stappen:
#   0. CML (REST API): bestaand lab "Flask Deploy Week 8" stoppen, wissen,
#      verwijderen; cml/flask_deploy_lab.yaml importeren en starten.
#      In de YAML zit de startconfiguratie: router-1 (IP's, NAT/PAT, SSH)
#      en ubuntu-te (IP, DNS, gebruiker). Je publieke SSH-sleutel wordt er
#      bij het importeren in gezet -> geen serverwachtwoord nodig.
#   1. wachten tot ubuntu-te bereikbaar is via SSH (10.10.20.201:2222)
#   2. deploy key maken op de server
#   3. deploy key op GitHub zetten met gh (of tonen om te plakken)
#   4. volledige deployment: deploy_docker.sh (of deploy_venv.sh)
# =====================================================================
set -e
source "$(dirname "$0")/config.sh"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
MODE=docker; AUTO_JA=no
for A in "$@"; do
    case "$A" in venv) MODE=venv ;; docker) MODE=docker ;; --ja) AUTO_JA=yes ;; esac
done
REPO_SLUG=$(echo "$REPO_URL" | sed -E 's#^.*github\.com[:/]##; s#\.git$##')
API="https://$CML_HOST/api/v0"

titel "0. CML-lab opnieuw opbouwen op $CML_HOST"
# eigen SSH-sleutel (komt in de cloud-init van ubuntu-te)
[ -f "$HOME/.ssh/id_ed25519" ] || ssh-keygen -q -t ed25519 -N "" -f "$HOME/.ssh/id_ed25519"
MIJN_SLEUTEL=$(cat "$HOME/.ssh/id_ed25519.pub")

# inloggen op de CML-API: wachtwoord vragen (wordt niet getoond, niet bewaard)
if [ -z "$CML_PASS" ]; then read -r -s -p "   CML-wachtwoord voor $CML_USER: " CML_PASS; echo; fi
TOKEN=$(curl -sk -X POST "$API/authenticate" -H "Content-Type: application/json" \
        -d "{\"username\":\"$CML_USER\",\"password\":\"$CML_PASS\"}" | tr -d '"')
case "$TOKEN" in ""|*description*|*code*) echo "   FOUT: inloggen op CML mislukt"; exit 1 ;; esac
cml() { curl -sk -H "Authorization: Bearer $TOKEN" "$@"; }   # curl naar de CML-API met token
echo "   ingelogd op CML"

# bestaand lab met dezelfde naam zoeken
OUD_ID=""
for ID in $(cml "$API/labs?show_all=true" | tr -d '[]" ' | tr ',' ' '); do
    cml "$API/labs/$ID" | grep -q "\"lab_title\": *\"$LAB_TITLE\"" && OUD_ID="$ID"
done
if [ -n "$OUD_ID" ]; then
    if [ "$AUTO_JA" != yes ]; then
        read -r -p "   Lab '$LAB_TITLE' bestaat al. ALLES wissen en opnieuw opbouwen? (ja/nee) " ANTW
        [ "$ANTW" = ja ] || { echo "   gestopt, er is niets gewijzigd"; exit 0; }
    fi
    cml -X PUT "$API/labs/$OUD_ID/stop" >/dev/null
    cml -X PUT "$API/labs/$OUD_ID/wipe" >/dev/null
    cml -X DELETE "$API/labs/$OUD_ID" >/dev/null
    echo "   oud lab gestopt, gewist en verwijderd"
fi

# Lab-bestand kopiëren en mijn publieke sleutel toevoegen aan de cloud-init van ubuntu-te.
# cml/flask_deploy_lab.json = dezelfde topologie als de .yaml, maar in JSON (wat de API verwacht).
TMPLAB=$(mktemp)
sed "s#ssh_pwauth: True\\\\n#ssh_pwauth: True\\\\nssh_authorized_keys:\\\\n  - $MIJN_SLEUTEL\\\\n#" \
    "$ROOT/cml/flask_deploy_lab.json" > "$TMPLAB"
grep -q "ssh_authorized_keys" "$TMPLAB" || { echo "   FOUT: sleutel niet in het lab gezet"; exit 1; }
ANTWOORD=$(cml -X POST "$API/import?title=$(echo "$LAB_TITLE" | sed 's/ /%20/g')" \
           -H "Content-Type: application/json" --data-binary @"$TMPLAB")
rm -f "$TMPLAB"
NIEUW_ID=$(echo "$ANTWOORD" | grep -o '"id": *"[^"]*"' | head -1 | cut -d'"' -f4)
[ -n "$NIEUW_ID" ] || { echo "   FOUT: importeren mislukt: $ANTWOORD"; exit 1; }
cml -X PUT "$API/labs/$NIEUW_ID/start" >/dev/null
echo "   lab geïmporteerd ($NIEUW_ID) en gestart: https://$CML_HOST/lab/$NIEUW_ID"

# nieuwe server = nieuwe SSH-identiteit: oude vermelding vergeten
ssh-keygen -R "[$SERVER_HOST]:$SSH_PORT" >/dev/null 2>&1 || true

titel "1. Wachten tot ubuntu-te opgestart is (kan 3-6 minuten duren)"
for i in $(seq 1 72); do
    if ssh -p "$SSH_PORT" -o BatchMode=yes -o StrictHostKeyChecking=accept-new -o ConnectTimeout=5 \
           "$SERVER_USER@$SERVER_HOST" 'cloud-init status --wait >/dev/null 2>&1; true' 2>/dev/null; then
        echo "   ubuntu-te is bereikbaar zonder wachtwoord"; break
    fi
    [ "$i" = 72 ] && { echo "   FOUT: ubuntu-te niet bereikbaar na 6 minuten"; exit 1; }
    printf '.'; sleep 5
done
op_server 'echo "   verbonden met $(hostname)"; sudo -n true && echo "   sudo zonder wachtwoord: OK"'

titel "2. Deploy key op de server"
PUB=$(op_server '
    mkdir -p ~/.ssh && chmod 700 ~/.ssh
    [ -f ~/.ssh/flask_deploy_key ] || ssh-keygen -q -t ed25519 -N "" -C "ubuntu-te deploy key $(date +%F)" -f ~/.ssh/flask_deploy_key
    grep -q flask_deploy_key ~/.ssh/config 2>/dev/null || printf "Host github.com\n    IdentityFile ~/.ssh/flask_deploy_key\n    IdentitiesOnly yes\n    StrictHostKeyChecking accept-new\n" >> ~/.ssh/config
    chmod 600 ~/.ssh/config
    cat ~/.ssh/flask_deploy_key.pub')
echo "   ${PUB:0:50}..."

titel "3. Deploy key op GitHub ($REPO_SLUG)"
heeft_toegang() { op_server "git ls-remote $REPO_URL >/dev/null 2>&1"; }
if heeft_toegang; then
    echo "   de server kan de repo al lezen"
else
    if command -v gh >/dev/null && gh auth status >/dev/null 2>&1; then
        TMP=$(mktemp); echo "$PUB" > "$TMP"
        gh repo deploy-key add "$TMP" --repo "$REPO_SLUG" --title "ubuntu-te $(date +%F_%H%M)"
        rm -f "$TMP"
    else
        echo "   gh niet beschikbaar: plak deze sleutel op https://github.com/$REPO_SLUG/settings/keys/new"
        echo; echo "$PUB"; echo
        read -r -p "   Druk op Enter zodra hij op GitHub staat... "
    fi
    for i in 1 2 3 4 5; do heeft_toegang && break; sleep 3; done
    heeft_toegang || { echo "   FOUT: de server kan $REPO_URL niet lezen"; exit 1; }
    echo "   OK: de server kan de repo lezen (read-only)"
fi

titel "4. Volledige deployment ($MODE)"
if [ "$MODE" = venv ]; then "$(dirname "$0")/deploy_venv.sh"; else "$(dirname "$0")/deploy_docker.sh"; fi
bash "$(dirname "$0")/test_e2e.sh" "$ROUTER_EXT_IP" "$APP_EXT_PORT" "$LOGIN_EXT_PORT" || true
titel "KLAAR: http://$ROUTER_EXT_IP:$APP_EXT_PORT  en  https://$ROUTER_EXT_IP:$LOGIN_EXT_PORT"
