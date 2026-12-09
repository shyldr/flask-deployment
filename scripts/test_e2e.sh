#!/bin/bash
# =====================================================================
# Stap 6: End-to-end testing (deel 1 en deel 2)
#   intern  (vanuit 10.123.0.0/24):  ./test_e2e.sh 10.123.0.254 5050 5555
#   extern  (vanuit LABVM, via PAT): ./test_e2e.sh 10.10.20.201 50505 50555
# =====================================================================
HOST="${1:-10.10.20.201}"
P_APP="${2:-50505}"
P_LOGIN="${3:-50555}"
APP="http://$HOST:$P_APP"
LOGIN="https://$HOST:$P_LOGIN"
C="curl -sk --max-time 10"
PASS=0; FAIL=0
check() {
    if eval "$2" >/dev/null 2>&1; then echo "  OK    $1"; PASS=$((PASS+1))
    else echo "  FOUT  $1"; FAIL=$((FAIL+1)); fi
}
echo "End-to-end test tegen $HOST  (flask_app :$P_APP, flask_app_login :$P_LOGIN)"
check "flask_app bereikbaar (/health)"          "$C -f $APP/health"
check "flask_app hoofdpagina (IP gateway)"      "$C $APP/ | grep -q 'Called via IP Gateway'"
check "flask_app /time en /map"                 "$C -f $APP/time && $C $APP/map | grep -qi leaflet"
check "flask_app_login bereikbaar (HTTPS)"      "$C -f $LOGIN/health"
U="e2e$RANDOM"
check "API signup v2 (salted hash)"             "$C -F username=$U -F password=Test12345 $LOGIN/signup/v2 | grep -q successful"
check "API login v2 juist wachtwoord"           "$C -F username=$U -F password=Test12345 $LOGIN/login/v2  | grep -q successful"
check "API login v2 fout wachtwoord geweigerd"  "$C -F username=$U -F password=fout      $LOGIN/login/v2  | grep -q Invalid"
JAR=$(mktemp); W="web$RANDOM"
check "web signup + login (sessie)"             "$C -c $JAR -b $JAR -L -d 'username=$W&password=Test12345!&confirm=Test12345!' $LOGIN/signup >/dev/null && $C -c $JAR -b $JAR -L -d 'username=$W&password=Test12345!' $LOGIN/login | grep -q num_logins"
rm -f "$JAR"
echo "Resultaat: $PASS geslaagd, $FAIL mislukt"
[ "$FAIL" -eq 0 ]
