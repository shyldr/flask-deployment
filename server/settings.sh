#!/bin/bash
# =====================================================================
# server/settings.sh  -  gedeelde instellingen voor de server-scripts
# Draait op: de CML-server (ubuntu-te). Wordt NIET apart gestart, maar
# ingeladen door de andere server-scripts met:  source "$(dirname "$0")/settings.sh"
# Alles op één plek: wil je een pad of poort wijzigen, dan doe je het hier.
# =====================================================================

# Map met de code (kopie van de GitHub-repo)
REPO_DIR="$HOME/flask-deployment"

# Map met de virtual environments: BUITEN de repo-map,
# zodat "git pull" of een nieuwe clone ze nooit wist
VENV_DIR="$HOME/venvs"

# Persistente data van de login-app (venv-versie): ook buiten de repo
DATA_DIR="$HOME/flask_data/login"
DB_FILE="$DATA_DIR/users.db"

# Logbestanden, PID-bestanden en backups
LOG_DIR="$HOME/flask_logs"
RUN_DIR="$HOME/flask_run"
BACKUP_DIR="$HOME/flask_backup"

# Geheime sleutel voor de login-app (chmod 600, nooit in git)
SECRET_FILE="$HOME/flask_secret.env"

# Docker: images, containers en het named volume voor de database
APP_IMAGE="flask-app-image"
LOGIN_IMAGE="flask-app-login-image"
APP_CONTAINER="flask-app"
LOGIN_CONTAINER="flask-app-login"
VOLUME="flask_login_data"

# De twee apps en hun poort op de server
APPS="flask_app flask_app_login"
port_of() {
    case "$1" in
        flask_app)       echo 5050 ;;
        flask_app_login) echo 5555 ;;
        *) echo "Onbekende app: $1 (kies flask_app of flask_app_login)" >&2; return 1 ;;
    esac
}
