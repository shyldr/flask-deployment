#!/bin/bash
# =====================================================================
# server/prep_venv.sh  -  DEEL 1, preparation script (Python venv)
# Draait op: de CML-server (ubuntu-te)
# Start:     bash ~/flask-deployment/server/prep_venv.sh
#            (labvm/deploy_venv.sh doet dit automatisch via SSH)
#
# Wat het doet:
#   1. git, python3, pip en venv installeren, ENKEL als ze ontbreken
#   2. de nodige mappen maken (mkdir -p)
#   3. per app een venv maken buiten de repo-map (~/venvs/<app>)
#   4. de dependencies installeren met python -m pip install -r requirements.txt
#   5. een geheime sleutel maken voor de login-app (eenmalig)
#
# Mag je meerdere keren draaien:
#   mkdir -p  -> bestaande map: geen fout, er verandert niets
#   venv      -> bestaat al: wordt niet opnieuw gemaakt
#   pip       -> pakket al aanwezig in de juiste versie: "Requirement already satisfied"
# =====================================================================

# set -e: stop het script meteen als een commando mislukt (exitcode niet 0).
# Zo start de app nooit met een half geïnstalleerde omgeving.
set -e
source "$(dirname "$0")/settings.sh"

echo "== [prep_venv] 1. Software controleren"
NEED=""
command -v git     >/dev/null || NEED="$NEED git"
command -v python3 >/dev/null || NEED="$NEED python3"
python3 -m pip --version >/dev/null 2>&1 || NEED="$NEED python3-pip"
python3 -c "import ensurepip" 2>/dev/null || NEED="$NEED python3-venv"
if [ -n "$NEED" ]; then
    echo "   ontbreekt:$NEED -> installeren met apt"
    # "|| true" bij update: in de DevNet-sandbox blokkeert het filter security.ubuntu.com;
    # de pakketten zelf komen van archive.ubuntu.com en lukken wel. install MOET slagen.
    sudo apt-get update -q || true
    sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -q $NEED
else
    echo "   git, python3, pip en venv zijn al aanwezig -> niets te installeren"
fi
git --version
python3 --version

echo "== [prep_venv] 2. Mappen maken"
mkdir -p "$VENV_DIR" "$DATA_DIR" "$LOG_DIR" "$RUN_DIR" "$BACKUP_DIR"
chmod 700 "$DATA_DIR"            # database: enkel leesbaar voor deze gebruiker
ls -ld "$VENV_DIR" "$DATA_DIR" "$LOG_DIR" "$RUN_DIR" "$BACKUP_DIR"

# Eenmalige migratie: mijn eerste versie (9 dec) bewaarde de database in ~/deploy/data/login.db
if [ ! -f "$DB_FILE" ] && [ -f "$HOME/deploy/data/login.db" ]; then
    cp "$HOME/deploy/data/login.db" "$DB_FILE"
    echo "   oude database ~/deploy/data/login.db gekopieerd naar $DB_FILE"
fi

for APP in $APPS; do
    echo "== [prep_venv] 3. venv voor $APP ($VENV_DIR/$APP)"
    if [ -x "$VENV_DIR/$APP/bin/python" ]; then
        echo "   venv bestaat al -> hergebruiken"
    else
        python3 -m venv "$VENV_DIR/$APP"
        echo "   venv aangemaakt"
    fi

    echo "== [prep_venv] 4. dependencies voor $APP"
    # Altijd de python UIT de venv gebruiken, dan komen de pakketten in de venv terecht
    "$VENV_DIR/$APP/bin/python" -m pip install -q --upgrade pip
    "$VENV_DIR/$APP/bin/python" -m pip install -q -r "$REPO_DIR/$APP/requirements.txt"
    "$VENV_DIR/$APP/bin/python" -c "import sys, flask, importlib.metadata as m; print('   python:', sys.executable, '| Flask', m.version('flask'))"
done

echo "== [prep_venv] 5. Geheime sleutel voor de login-app"
if [ -f "$SECRET_FILE" ]; then
    echo "   $SECRET_FILE bestaat al -> blijft dezelfde (sessies blijven geldig)"
else
    ( umask 077; echo "SECRET_KEY=$(python3 -c 'import secrets; print(secrets.token_hex(32))')" > "$SECRET_FILE" )
    echo "   $SECRET_FILE aangemaakt (chmod 600)"
fi

echo "== [prep_venv] Klaar."
