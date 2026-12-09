# flask-deployment — Automated Deployment of Flask Applications

Portfolio week 8. Twee Flask-applicaties worden vanuit deze **privé** GitHub-repository
automatisch gedeployed op de Linux-server **ubuntu-te** (10.123.0.254) in CML.

| Applicatie | Beschrijving | Poort op server | Extern (Static PAT op router-1) |
|---|---|---|---|
| `flask_app` | Microweb app: IP-gateway van de client, datum/tijd, kaart, weerbericht | 5050 (HTTP) | `http://10.10.20.1:50505` |
| `flask_app_login` | Signup/login (API v1/v2 + webformulieren), SQLite, salted PBKDF2-hashes | 5555 (HTTPS, self-signed) | `https://10.10.20.1:50555` |

Poort 5050 is op router-1 gereserveerd, daarom extern **50505**.

## Topologie

```
LABVM ──(10.10.20.0/24)── router-1  Ethernet0/0 10.10.20.1   (outside)
                          │         Dynamic NAT (PAT) + Static PAT
                          router-1  Ethernet0/1 10.123.0.1   (inside)
                          │
                          SW2 ── ubuntu-te 10.123.0.254  (Flask / Docker)
```

## Inhoud van de repository

```
.
├── flask_app/               app + templates + static + requirements.txt
├── flask_app_login/         app + templates + static + requirements.txt + testscripts
├── scripts/
│   ├── prep_venv.sh         Deel 1: preparation script (op de server)
│   ├── deploy_venv.sh       Deel 1: geautomatiseerde deployment (vanaf LABVM)
│   ├── setup_deploy_key.sh  eenmalig: read-only deploy key voor de privé repo
│   ├── test_e2e.sh          end-to-end test (intern en extern)
│   └── server/              scripts die via SSH op de server lopen
├── network/router-1.ios     Dynamic NAT + Static PAT voor router-1
└── .gitignore               geen venv, logs, databases, .env of sleutels in GitHub
```

## Geheimen en data

- `login.db` staat **niet** in de repo maar in `~/deploy/data/` op de server (`DB_PATH`).
- `SECRET_KEY` wordt op de server gegenereerd in `~/deploy/secret.env` (chmod 600).
- De deploy key (`~/.ssh/flask_deploy_key`) blijft op de server; enkel de publieke sleutel staat in GitHub.
- `.gitignore` sluit `*.db`, `.env`, `*.key`, `*.pem`, `venv/`, `*.log`, `*.pid` uit.

---

# Deel 1 — Deployment met Python venv

### 1. Manueel testen op de LABVM
```bash
cd flask_app
python3 -m venv venv
source venv/bin/activate
pip install -r requirements.txt
python flask_app.py                  # http://localhost:5050
deactivate
```
Idem voor `flask_app_login` (`python flask_app_login.py` → `https://localhost:5555`).

### 2. Eenmalig: toegang tot de privé repo vanaf ubuntu-te
```bash
scp -P 2222 scripts/setup_deploy_key.sh cisco@10.10.20.1:   # ubuntu-te via Static PAT
ssh -p 2222 cisco@10.10.20.1 bash setup_deploy_key.sh       # toont de publieke sleutel
```
Voeg de publieke sleutel toe in GitHub: *Settings → Deploy keys → Add deploy key* (zonder write access).

### 3. Router-1 configureren
Plak [network/router-1.ios](network/router-1.ios) via SSH op router-1.
Controle op ubuntu-te: `ping -c3 8.8.8.8` en `git ls-remote git@github.com:shyldr/flask-deployment.git`.

### 4. Geautomatiseerde deployment (vanaf de LABVM)
```bash
git clone git@github.com:shyldr/flask-deployment.git && cd flask-deployment
./scripts/deploy_venv.sh
```
Het script logt via SSH in op ubuntu-te en:
1. stopt een eventuele vorige versie (PID-bestanden),
2. haalt de laatste versie op uit GitHub (`git clone` of `git fetch` + `reset --hard`),
3. voert `scripts/prep_venv.sh` uit (folders, venv per app, `pip install -r requirements.txt`),
4. start beide apps met `nohup … > log 2>&1 &` en bewaart de PID.

Structuur op de server:
```
~/deploy/
├── flask-deployment/    code uit GitHub
├── venvs/flask_app/     venv (buiten de repo)
├── venvs/flask_app_login/
├── data/login.db        database (chmod 700 map)
├── logs/*.log   run/*.pid   secret.env
```

### 5. Testen
```bash
ssh -p 2222 cisco@10.10.20.1 'ss -lntp | grep -E "5050|5555"'
./scripts/test_e2e.sh 10.123.0.254 5050 5555     # intern (vanaf client-1 / server-1)
./scripts/test_e2e.sh 10.10.20.1 50505 50555     # extern (vanaf de LABVM)
```
Stoppen: `kill $(cat ~/deploy/run/flask_app.pid)`.
