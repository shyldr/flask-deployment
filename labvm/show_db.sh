#!/bin/bash
# =====================================================================
# labvm/show_db.sh  -  toont de gebruikers in de login-database
# Draait op: LABVM (vraagt alles via SSH op aan de server)
# Start:     ./labvm/show_db.sh
#
# Toont beide databases:
#   venv  : ~/flask_data/login/users.db op de server
#   Docker: /app/data/users.db in de container flask-app-login (volume flask_login_data)
# De slim-image heeft geen "sqlite3"-programma, daarom gebruiken we
# python3 -c "import sqlite3 ..." (sqlite3 zit standaard in Python).
#
# Wachtwoorden staan er NIET in: enkel een salt + hash (PBKDF2-SHA256).
# Een hash is een vingerafdruk in één richting: je kan controleren of een
# wachtwoord klopt, maar je kan het wachtwoord er niet uit terugrekenen.
# We tonen alleen de eerste 12 tekens van de hash.
# =====================================================================
source "$(dirname "$0")/config.sh"

PY='import sqlite3, sys
db = sqlite3.connect(sys.argv[1])
rows = db.execute("SELECT USERNAME, ACCOUNT_CREATED, LAST_LOGIN, NUM_LOGINS, HASH FROM USER_HASH").fetchall()
print(f"   {len(rows)} gebruiker(s)")
print("   %-15s %-20s %-20s %-7s %s" % ("gebruiker", "aangemaakt", "laatste login", "logins", "hash (begin)"))
for u, c, l, n, h in rows:
    print("   %-15s %-20s %-20s %-7s %s..." % (u, c, l or "-", n, h[:12]))'

echo "== venv-versie: ~/flask_data/login/users.db"
op_server "test -f ~/flask_data/login/users.db && python3 -c '$PY' ~/flask_data/login/users.db || echo '   (nog geen database)'"

echo
echo "== Docker-versie: container flask-app-login, /app/data/users.db"
op_server "sudo docker exec flask-app-login python3 -c '$PY' /app/data/users.db 2>/dev/null || echo '   (container draait niet)'"
