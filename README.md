# flask-deployment: Automated Deployment of Flask Applications

Twee Flask-apps, automatisch gedeployed vanuit deze (publieke) GitHub-repo op de
Linux-server **ubuntu-te** (10.123.0.254) in Cisco CML, eerst met een **Python venv**
(deel 1) en daarna met **Docker** (deel 2). De login-database blijft bewaard bij elke
nieuwe deployment (persistente data).

| App | Wat ze doet | Poort op de server | Extern (Static PAT op router-1) |
|---|---|---|---|
| `flask_app` | startpagina met IP van de client, versienummer, datum/tijd, weer, kaart | 5050 (HTTP) | `http://10.10.20.201:50505` |
| `flask_app_login` | account aanmaken, inloggen, wachtwoord wijzigen (SQLite, gehashte wachtwoorden) | 5555 (HTTPS, zelf-ondertekend) | `https://10.10.20.201:50555` |

Poort 5050 is extern gereserveerd in CML, daarom gebruikt de cursus extern **50505**.

## Netwerk

```
LABVM / laptop (VPN) ──> router-1 Ethernet0/0 10.10.20.201 (buiten)
                         router-1 Ethernet0/1 10.123.0.1/24 (binnen)
                              │  Dynamic PAT (overload) + Static PAT
                              SW2
                           ┌──┴───────────────┐
            ubuntu-te 10.123.0.254      client-1 10.123.0.10 (Alpine)
```
De volledige topologie staat in [`cml/flask_deploy_lab.yaml`](cml/flask_deploy_lab.yaml)
(importeren in CML: Dashboard → Import). De routerconfiguratie met uitleg staat in
[`router/router-1_nat.txt`](router/router-1_nat.txt).

## Mappenstructuur

```
flask_app/              app + templates + static + requirements.txt + Dockerfile + .dockerignore
flask_app_login/        idem (database NIET in de repo)
server/                 scripts die OP DE SERVER draaien
  setup_alles.sh        NA EEN WIPE: repo ophalen + deploy_docker.sh + test (1 commando)
  deploy_venv.sh        deel 1: volledige deployment (venv) op de server zelf
  deploy_docker.sh      deel 2: volledige deployment (Docker) op de server zelf
  settings.sh           alle paden, poorten en namen op één plek
  prep_venv.sh          deel 1: software, mappen, venv's, pip install
  prep_docker.sh        deel 2: Docker installeren/starten/testen
  start_venv.sh <app>   één app starten met nohup (PID in ~/flask_run)
  stop_venv.sh  <app>   één app stoppen via het PID-bestand
  backup_db.sh          backup van users.db (venv én Docker-volume)
  show_db.sh            gebruikers in de login-database (venv én Docker)
labvm/                  scripts die OP LABVM draaien (en via SSH de server besturen)
  config.sh             IP's, poorten, repo-URL, SSH-instellingen
  setup_alles.sh        ALLES VANAF NUL: CML-lab wissen/importeren/starten + deployment
  setup_ssh_key.sh      eenmalig: inloggen zonder wachtwoord (ssh-keygen + ssh-copy-id)
  deploy_venv.sh        deel 1: voert server/deploy_venv.sh uit via SSH
  deploy_docker.sh      deel 2: voert server/deploy_docker.sh uit via SSH
  status.sh             alles in één oogopslag
  show_db.sh            gebruikers in de login-database
  test_e2e.sh           end-to-end test (intern of extern)
router/router-1_nat.txt Cisco IOS NAT/PAT-commando's met uitleg
cml/flask_deploy_lab.yaml  CML-topologie
docs/                   UITLEG.md, TESTRESULTATEN.md, DEMO_SPIEKBRIEF.md
```

## Na een wipe: alles terug met één commando

Na **Wipe** (of Stop + Wipe + Start) van het lab in CML krijgen router-1 en ubuntu-te hun
startconfiguratie terug uit het lab (IP's, NAT/PAT, DNS, gebruiker `cisco`). Open dan de
**console van ubuntu-te** in CML en typ:

```bash
curl -sL https://raw.githubusercontent.com/shyldr/flask-deployment/main/server/setup_alles.sh | bash
```
(deel 1 met venv: `... | bash -s venv`)

Het script haalt de repo op, installeert Docker, bouwt de images, start de containers en
doet de end-to-end test. Daarna werken `http://10.10.20.201:50505` en `https://10.10.20.201:50555`.

Bestaat het lab zelf niet meer: CML → Import → `cml/flask_deploy_lab.yaml` → Start Lab,
of vanaf LABVM `./labvm/setup_alles.sh` (importeert het lab via de CML REST API en deployt).

## Installatie met Python venv (deel 1)

Op LABVM (Linux of Git Bash op Windows):
```bash
git clone https://github.com/shyldr/flask-deployment.git && cd flask-deployment
./labvm/setup_ssh_key.sh      # eenmalig, vraagt 1x het serverwachtwoord
./labvm/deploy_venv.sh
```
Manueel op een server (wat het script doet):
```bash
git clone https://github.com/shyldr/flask-deployment.git ~/flask-deployment
bash ~/flask-deployment/server/prep_venv.sh            # venv's in ~/venvs/<app>
bash ~/flask-deployment/server/start_venv.sh flask_app
bash ~/flask-deployment/server/start_venv.sh flask_app_login
```

## Installatie met Docker (deel 2)

```bash
./labvm/deploy_docker.sh
```
Manueel op de server:
```bash
cd ~/flask-deployment
sudo docker build -t flask-app-image flask_app
sudo docker build -t flask-app-login-image flask_app_login
sudo docker run -d --name flask-app --restart unless-stopped -p 5050:5050 flask-app-image
sudo docker run -d --name flask-app-login --restart unless-stopped -p 5555:5555 \
     -v flask_login_data:/app/data -e DATABASE_PATH=/app/data/users.db \
     --env-file ~/flask_secret.env flask-app-login-image
```

## Persistente data (login-database)

Bij een nieuwe deployment wordt de code opnieuw opgehaald en wordt een container
verwijderd en opnieuw gemaakt. Stond de database in de repo-map of in de container,
dan waren alle accounts weg. Daarom:

| | Waar staat `users.db`? | Hoe? |
|---|---|---|
| venv | `~/flask_data/login/users.db` (buiten de repo) | `DATABASE_PATH` in `server/start_venv.sh` |
| Docker | named volume `flask_login_data`, in de container `/app/data/users.db` | `-v flask_login_data:/app/data` |

- `docker rm` verwijdert de container, **niet** het volume: de accounts blijven.
- `docker volume rm flask_login_data` verwijdert de data echt (alleen voor de persistentietest; eerst backup!).
- `server/backup_db.sh` maakt backups in `~/flask_backup/` vóór elke deployment.
- Bekijken: `./labvm/show_db.sh`

## Geheimen

- `SECRET_KEY` staat in `~/flask_secret.env` op de server (chmod 600), nooit in git.
- De repo is publiek en bevat geen geheimen; de server haalt hem op via HTTPS (geen sleutel nodig).
- `.gitignore` (wat niet in GitHub gaat) en `.dockerignore` (wat niet in het image gaat)
  sluiten databases, `.env`, sleutels, venv's, logs en PID-bestanden uit.

## Opmerkingen over de DevNet-sandbox

- De sandbox laat enkel DNS via OpenDNS toe (208.67.222.222): staat in netplan en op de router.
- Het filter blokkeert `security.ubuntu.com` (daarom `apt-get update || true`) en
  `api.open-meteo.com` (flask_app valt terug op de weer-API van MET Norway).
- Op de seriële console van ubuntu-te is automatisch inloggen aangezet (enkel voor het lab).

Meer uitleg: [`docs/UITLEG.md`](docs/UITLEG.md) · Tests: [`docs/TESTRESULTATEN.md`](docs/TESTRESULTATEN.md) · Demo: [`docs/DEMO_SPIEKBRIEF.md`](docs/DEMO_SPIEKBRIEF.md)
