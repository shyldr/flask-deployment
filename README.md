# flask-deployment — Automated Deployment of Flask Applications

Portfolio week 8. Twee Flask-applicaties worden vanuit deze **privé** GitHub-repository
automatisch gedeployed op de Linux-server **ubuntu-te** (10.123.0.254) in CML.

| Applicatie | Beschrijving | Poort op server | Extern (Static PAT op router-1) |
|---|---|---|---|
| `flask_app` | Microweb app: IP-gateway van de client, datum/tijd, kaart, weerbericht | 5050 (HTTP) | `http://10.10.20.201:50505` |
| `flask_app_login` | Signup/login (API v1/v2 + webformulieren), SQLite, salted PBKDF2-hashes | 5555 (HTTPS, self-signed) | `https://10.10.20.201:50555` |

Poort 5050 is op router-1 gereserveerd, daarom extern **50505**.

## Topologie

```
LABVM ──(10.10.20.0/24)── router-1  Ethernet0/0 10.10.20.201   (outside)
                          │         Dynamic NAT (PAT) + Static PAT
                          router-1  Ethernet0/1 10.123.0.1   (inside)
                          │
                          SW2 ── ubuntu-te 10.123.0.254  (Flask / Docker)
```

## Inhoud van de repository

```
.
├── flask_app/               app + templates + static + requirements.txt + Dockerfile + .dockerignore
├── flask_app_login/         idem + testscripts
├── scripts/
│   ├── prep_venv.sh         Deel 1: preparation script (op de server)
│   ├── deploy_venv.sh       Deel 1: geautomatiseerde deployment (vanaf LABVM)
│   ├── setup_deploy_key.sh  eenmalig: read-only deploy key voor de privé repo
│   ├── prep_docker.sh       Deel 2: preparation script Docker (op de server)
│   ├── deploy_docker.sh     Deel 2: geautomatiseerde Docker-deployment (vanaf LABVM)
│   ├── test_e2e.sh          end-to-end test (intern en extern)
│   └── server/              scripts die via SSH op de server lopen
├── network/router-1.ios     Dynamic NAT + Static PAT voor router-1
└── .gitignore               geen venv, logs, databases, .env of sleutels in GitHub
```

## Opmerkingen DevNet CML-sandbox (9 december)

- Outside-adres van router-1 is **10.10.20.201** (niet 10.10.20.1).
- Ethernet0/1 heeft primair 192.168.10.1/24; ubuntu-te zit in 10.123.0.0/24, daarom `ip address 10.123.0.1 255.255.255.0 secondary`.
- De sandbox laat enkel DNS via OpenDNS toe: op ubuntu-te `DNS=208.67.222.222 208.67.220.220` in `/etc/systemd/resolved.conf.d/lab-dns.conf`.
- Het filter blokkeert `security.ubuntu.com` en `api.open-meteo.com` (weerbericht toont daarom "niet beschikbaar").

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
scp -P 2222 scripts/setup_deploy_key.sh cisco@10.10.20.201:   # ubuntu-te via Static PAT
ssh -p 2222 cisco@10.10.20.201 bash setup_deploy_key.sh       # toont de publieke sleutel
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
ssh -p 2222 cisco@10.10.20.201 'ss -lntp | grep -E "5050|5555"'
./scripts/test_e2e.sh 10.123.0.254 5050 5555     # intern (vanaf client-1 / server-1)
./scripts/test_e2e.sh 10.10.20.201 50505 50555     # extern (vanaf de LABVM)
```
Stoppen: `kill $(cat ~/deploy/run/flask_app.pid)`.

---

# Deel 2 — Deployment met Docker

### 1. Manueel op de LABVM
```bash
cd flask_app
docker build -t flask_app:latest .                       # mind the dot
docker run -d --name flask_app -p 5050:5050 flask_app:latest
cd ../flask_app_login
docker build -t flask_app_login:latest .
docker run -d --name flask_app_login -p 5555:5555 \
  -e SECRET_KEY=$(openssl rand -hex 32) \
  -v login_data:/home/flask_app_login/data flask_app_login:latest
docker ps ; curl localhost:5050/health ; curl -k https://localhost:5555/health
```
De Dockerfiles gebruiken `python:3.12-slim`, installeren eerst `requirements.txt` (aparte cache-laag),
kopiëren daarna de code en draaien als niet-root gebruiker `appuser`.
`.dockerignore` houdt `venv/`, `data/`, `*.db`, `.env` en sleutels uit het image.

### 2. Preparation script (op de server)
`scripts/prep_docker.sh`: folders aanmaken, `docker.io` en `git` installeren indien nodig,
de Docker-service activeren en starten, en Docker testen met `docker info` en `docker run --rm hello-world`.

### 3. Netwerk en port mapping
```
Externe client ──> 10.10.20.201:50505 ──(Static PAT router-1)──> 10.123.0.254:5050
                                      ──(Docker -p 5050:5050)──> container flask_app:5050
Externe client ──> 10.10.20.201:50555 ──> 10.123.0.254:5555 ──(-p 5555:5555)──> container flask_app_login:5555
```
De router-config blijft dezelfde als in deel 1, want de containers publiceren dezelfde poorten.

### 4. Geautomatiseerde deployment (vanaf de LABVM)
```bash
./scripts/deploy_docker.sh
```
1. stopt de venv-versie van deel 1 (poorten vrijmaken),
2. voert `prep_docker.sh` uit,
3. haalt de laatste versie op uit GitHub,
4. bouwt beide images (tag `latest` én de git-commit, bv. `flask_app:a1b2c3d`),
5. verwijdert de vorige containers (`docker rm -f`),
6. start nieuwe containers met `-p 5050:5050` en `-p 5555:5555`, `--restart unless-stopped`,
   `SECRET_KEY` uit `~/deploy/secret.env` en de database in het volume `login_data`.

### 5. Testen en een nieuwe versie uitrollen
```bash
./scripts/test_e2e.sh 10.10.20.201 50505 50555            # extern
# wijziging maken -> git commit -> git push -> opnieuw:
./scripts/deploy_docker.sh
```

### Container management
| Actie | Commando |
|---|---|
| draaiende containers | `sudo docker ps` |
| logs | `sudo docker logs -f flask_app` |
| port mapping | `sudo docker port flask_app` |
| shell in container | `sudo docker exec -it flask_app sh` |
| stoppen / starten | `sudo docker stop flask_app` / `sudo docker start flask_app` |
| images | `sudo docker images` |

---

# Reflectievragen

**Wat zijn de verschillen tussen een virtual environment en een container?**
Een venv isoleert enkel de Python-pakketten; de interpreter, systeembibliotheken, het netwerk en het
bestandssysteem worden gedeeld met de server. Een container isoleert een volledige userspace (eigen
bestandssysteem, processen, netwerk via namespaces, resources via cgroups) en deelt alleen de kernel.

**Welke voordelen biedt Docker voor een reproduceerbare deployment?**
Het image bevat alles (OS-laag, Python, dependencies, code) en is onveranderlijk: wat op de LABVM werkt,
werkt identiek op ubuntu-te. Het Dockerfile staat in GitHub (infrastructure as code), images zijn te
taggen per versie (terugrollen = oude tag starten) en apps op dezelfde host zitten elkaar niet in de weg.

**Welke software moet op de Linux-server geïnstalleerd zijn?**
venv: `git`, `python3`, `python3-venv`, `python3-pip` (Flask komt in de venv).
Docker: `git` en de Docker Engine (`docker.io`); Python en Flask zitten in het image.
In beide gevallen: `openssh-server` voor de geautomatiseerde deployment.

**Hoe verloopt het netwerkverkeer van een externe client tot de Flask-applicatie in een container?**
Client → `10.10.20.201:50505` (outside router-1) → Static PAT vertaalt naar `10.123.0.254:5050` →
via SW2 naar ubuntu-te → Docker DNAT-regel (`-p 5050:5050`) stuurt het naar het IP van de container
op de `docker0`-bridge → Flask luistert op `0.0.0.0:5050`. Het antwoord gaat dezelfde weg terug en
router-1 vertaalt het bronadres terug naar `10.10.20.201:50505`.

**Welke deploymentmethode is het meest geschikt voor meerdere applicaties op verschillende servers?**
Containers: één keer bouwen, in een registry zetten en op elke server `docker pull` + `run`. Voor
meerdere containers op één host Docker Compose, over meerdere servers een orchestrator zoals
Kubernetes, aangestuurd door een CI/CD-pipeline. Een venv vraagt per server dezelfde OS- en Python-versie.
