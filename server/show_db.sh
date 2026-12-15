#!/bin/bash
# =====================================================================
# server/show_db.sh  -  toont de gebruikers in de login-database
# Draait op: de CML-server (ubuntu-te), rechtstreeks in de console
# Start:     bash ~/flask-deployment/server/show_db.sh
# (labvm/show_db.sh doet hetzelfde vanaf LABVM via SSH)
#
#   venv  : ~/flask_data/login/users.db
#   Docker: /app/data/users.db in de container flask-app-login (volume flask_login_data)
# De slim-image heeft geen "sqlite3"-programma, daarom python3 -c "import sqlite3 ...".
# Wachtwoorden staan er NIET in, enkel salt + hash; we tonen het begin van de hash.
# =====================================================================
PY='import sqlite3, sys
db = sqlite3.connect(sys.argv[1])
rows = db.execute("SELECT USERNAME, ACCOUNT_CREATED, LAST_LOGIN, NUM_LOGINS, HASH FROM USER_HASH").fetchall()
print(f"   {len(rows)} gebruiker(s)")
print("   %-15s %-20s %-20s %-7s %s" % ("gebruiker", "aangemaakt", "laatste login", "logins", "hash (begin)"))
for u, c, l, n, h in rows:
    print("   %-15s %-20s %-20s %-7s %s..." % (u, c, l or "-", n, h[:12]))'

echo "== venv-versie: ~/flask_data/login/users.db"
if [ -f ~/flask_data/login/users.db ]; then python3 -c "$PY" ~/flask_data/login/users.db
else echo "   (nog geen database)"; fi

echo
echo "== Docker-versie: container flask-app-login, /app/data/users.db"
sudo docker exec flask-app-login python3 -c "$PY" /app/data/users.db 2>/dev/null || echo "   (container draait niet)"
