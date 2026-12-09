#!/bin/bash
# =====================================================================
# Eenmalig OP DE SERVER: read-only toegang tot de PRIVÉ GitHub-repo.
# Maakt een SSH-sleutel aan die enkel op de server blijft. De PUBLIEKE
# sleutel voeg je toe in GitHub: repo > Settings > Deploy keys > Add
# (Allow write access: UIT). De private sleutel komt nooit in GitHub.
# =====================================================================
set -e
KEY="$HOME/.ssh/flask_deploy_key"
mkdir -p "$HOME/.ssh" && chmod 700 "$HOME/.ssh"
[ -f "$KEY" ] || ssh-keygen -t ed25519 -N "" -C "ubuntu-te deploy key" -f "$KEY"
if ! grep -q "flask_deploy_key" "$HOME/.ssh/config" 2>/dev/null; then
cat >> "$HOME/.ssh/config" <<CFG
Host github.com
    IdentityFile $KEY
    IdentitiesOnly yes
CFG
chmod 600 "$HOME/.ssh/config"
fi
echo "Voeg deze PUBLIEKE sleutel toe als read-only Deploy key in GitHub:"
cat "$KEY.pub"
echo "Test daarna:  ssh -T git@github.com"
