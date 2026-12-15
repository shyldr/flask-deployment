#!/bin/bash
# =====================================================================
# labvm/test_e2e.sh  -  end-to-end test van beide apps
# Draait op: eender welke machine met curl (LABVM, de server, de Alpine-client)
# Start:
#   extern (LABVM, via router):   bash labvm/test_e2e.sh 10.10.20.201 50505 50555
#   intern (op de server/Alpine): bash labvm/test_e2e.sh 10.123.0.254 5050 5555
#   op de server zelf:            bash labvm/test_e2e.sh localhost 5050 5555
# Test: bereikbaarheid, startpagina met versie, kaart, HTTPS login-app,
#       account aanmaken, geldige login (OK) en ongeldige login (geweigerd).
# =====================================================================
HOST="${1:-10.10.20.201}"
P_APP="${2:-50505}"
P_LOGIN="${3:-50555}"
APP="http://$HOST:$P_APP"
LOGIN="https://$HOST:$P_LOGIN"
C="curl -sk --max-time 10"          # -k: zelf-ondertekend certificaat aanvaarden
PASS=0; FAIL=0
check() {
    if eval "$2" >/dev/null 2>&1; then echo "  OK      $1"; PASS=$((PASS+1))
    else echo "  NIET OK $1"; FAIL=$((FAIL+1)); fi
}
echo "End-to-end test tegen $HOST  (flask_app :$P_APP, flask_app_login :$P_LOGIN)"
echo "  versie flask_app: $($C $APP/health)"
check "flask_app bereikbaar (/health)"            "$C -f $APP/health"
check "flask_app startpagina met versienummer"     "$C $APP/ | grep -q 'Versie'"
check "flask_app /map (kaart)"                     "$C $APP/map | grep -qi leaflet"
check "flask_app_login bereikbaar (HTTPS)"         "$C -f $LOGIN/health"
U="test$RANDOM"
check "account aanmaken ($U)"                      "$C -F username=$U -F password=Test12345 $LOGIN/signup/v2 | grep -q successful"
check "geldige login -> successful (200)"          "$C -F username=$U -F password=Test12345 $LOGIN/login/v2 | grep -q successful"
check "ongeldige login -> geweigerd (401)"         "[ \$($C -o /dev/null -w '%{http_code}' -F username=$U -F password=fout $LOGIN/login/v2) = 401 ]"
echo "Resultaat: $PASS OK, $FAIL NIET OK  (testaccount $U blijft in de database staan)"
[ "$FAIL" -eq 0 ]
