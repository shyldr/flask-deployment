#!/bin/bash
# =====================================================================
# server/backup_db.sh  -  backup van de login-database (venv én Docker)
# Draait op: de CML-server
# Start:     bash ~/flask-deployment/server/backup_db.sh
# De deploy-scripts roepen dit aan VOOR ze iets stoppen of verwijderen.
# Backups komen in ~/flask_backup/ met datum en tijd in de naam.
# =====================================================================
set -e
source "$(dirname "$0")/settings.sh"
mkdir -p "$BACKUP_DIR"
STAMP=$(date +%Y%m%d_%H%M%S)

# venv-versie: gewoon het bestand kopiëren
if [ -f "$DB_FILE" ]; then
    cp "$DB_FILE" "$BACKUP_DIR/users_venv_$STAMP.db"
    echo "   backup venv-database -> $BACKUP_DIR/users_venv_$STAMP.db"
fi

# Docker-versie: het volume staat op de host in een map van Docker (Mountpoint)
if command -v docker >/dev/null && sudo docker info >/dev/null 2>&1 && sudo docker volume inspect "$VOLUME" >/dev/null 2>&1; then
    MP=$(sudo docker volume inspect -f '{{ .Mountpoint }}' "$VOLUME")
    if sudo test -f "$MP/users.db"; then
        sudo cp "$MP/users.db" "$BACKUP_DIR/users_docker_$STAMP.db"
        sudo chown "$(id -u):$(id -g)" "$BACKUP_DIR/users_docker_$STAMP.db"
        echo "   backup Docker-database -> $BACKUP_DIR/users_docker_$STAMP.db"
    fi
fi
ls -1t "$BACKUP_DIR" 2>/dev/null | head -4 | sed 's/^/   /'
