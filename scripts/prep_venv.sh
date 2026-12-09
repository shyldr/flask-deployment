#!/bin/bash
# =====================================================================
# Deel 1 - Stap 3: Preparation script (Python venv)
# Draait OP de Linux-server (ubuntu-te) en bereidt die voor op het
# uitvoeren van flask_app en flask_app_login:
#   1. de nodige folders creëren
#   2. per applicatie een Python virtual environment (venv) creëren
#   3. Flask en de overige dependencies installeren uit requirements.txt
#   4. de werking controleren
# Gebruik:  bash scripts/prep_venv.sh            (vanuit de repo-map)
# =====================================================================
set -e
umask 022                                           # geen world-writable mappen

BASE_DIR="${BASE_DIR:-$HOME/deploy}"                # alles van de deployment
REPO_DIR="${REPO_DIR:-$BASE_DIR/flask-deployment}"  # GitHub-repo (code)
VENV_ROOT="$BASE_DIR/venvs"                         # venvs NIET in de repo
APPS="flask_app flask_app_login"

echo "== [prep] 0. Benodigde software controleren"
NEED=""
command -v git     >/dev/null || NEED="$NEED git"
command -v python3 >/dev/null || NEED="$NEED python3"
python3 -c "import ensurepip" 2>/dev/null || NEED="$NEED python3-venv python3-pip"
if [ -n "$NEED" ]; then
    echo "   ontbreekt:$NEED -> installeren met apt"
    sudo apt-get update -y
    sudo apt-get install -y $NEED
fi
git --version; python3 --version

echo "== [prep] 1. Folders creëren onder $BASE_DIR"
mkdir -p "$BASE_DIR" "$VENV_ROOT" "$BASE_DIR/run" "$BASE_DIR/logs" "$BASE_DIR/data"
chmod 700 "$BASE_DIR/data"          # login-database: enkel voor deze gebruiker

for APP in $APPS; do
    VENV="$VENV_ROOT/$APP"
    echo "== [prep] 2. venv voor $APP -> $VENV"
    [ -x "$VENV/bin/python" ] || python3 -m venv "$VENV"

    echo "== [prep] 3. Dependencies installeren ($APP/requirements.txt)"
    "$VENV/bin/python" -m pip install --quiet --upgrade pip
    if [ ! -f "$REPO_DIR/$APP/requirements.txt" ]; then
        echo "   LET OP: $REPO_DIR/$APP/requirements.txt niet gevonden (repo nog niet gecloned?) -> overgeslagen"
        continue
    fi
    "$VENV/bin/python" -m pip install --quiet -r "$REPO_DIR/$APP/requirements.txt"

    echo "== [prep] 4. Controle $APP"
    "$VENV/bin/python" -c "import flask, importlib.metadata as m; print('   Flask', m.version('flask'), 'OK in', '$VENV')"
done

echo "== [prep] Klaar. Structuur:"
ls -la "$BASE_DIR"
