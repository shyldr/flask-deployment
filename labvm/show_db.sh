#!/bin/bash
# =====================================================================
# labvm/show_db.sh  -  toont de gebruikers in de login-database, vanaf LABVM
# Draait op: LABVM; voert via SSH server/show_db.sh uit op de server.
# Start:     ./labvm/show_db.sh
# Op de server zelf: bash ~/flask-deployment/server/show_db.sh
# =====================================================================
source "$(dirname "$0")/config.sh"
op_server "bash $REPO_DIR_ON_SERVER/server/show_db.sh"
