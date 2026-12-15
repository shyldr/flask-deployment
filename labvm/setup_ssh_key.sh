#!/bin/bash
# =====================================================================
# labvm/setup_ssh_key.sh  -  eenmalig: inloggen op de server ZONDER wachtwoord
# Draait op: LABVM
# Start:     ./labvm/setup_ssh_key.sh
# 1. ssh-keygen maakt een sleutelpaar (privé blijft op LABVM, publiek gaat naar de server)
# 2. ssh-copy-id zet de publieke sleutel in ~/.ssh/authorized_keys op de server
#    -> hier typ je ÉÉN keer het wachtwoord van de server
# 3. test: ssh met BatchMode=yes faalt als er toch nog een wachtwoord nodig is
# =====================================================================
set -e
source "$(dirname "$0")/config.sh"
[ -f "$HOME/.ssh/id_ed25519" ] || ssh-keygen -t ed25519 -N "" -f "$HOME/.ssh/id_ed25519"
ssh-copy-id -p "$SSH_PORT" -i "$HOME/.ssh/id_ed25519.pub" "$SERVER_USER@$SERVER_HOST"
ssh -p "$SSH_PORT" -o BatchMode=yes "$SERVER_USER@$SERVER_HOST" 'echo "OK: inloggen zonder wachtwoord werkt op $(hostname)"; sudo -n true && echo "OK: sudo zonder wachtwoord"'
