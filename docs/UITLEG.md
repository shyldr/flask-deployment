# Uitleg: Automated Deployment of Flask Applications

Afkortingen bij de commando's (waar typ je ze?):
- **[LABVM]**: terminal op LABVM, in de projectmap `~/flask-deployment` (op Windows: Git Bash)
- **[SERVER]**: console van `ubuntu-te` in CML, of `ssh -p 2222 cisco@10.10.20.201`
- **[ROUTER]**: console van `router-1` in CML (`enable` eerst)
- **[CLIENT]**: console van `client-1` (Alpine, interne client)

---

## 1. Het hele project in 10 zinnen

1. Ik heb twee Flask-apps: `flask_app` (startpagina met versie, tijd, weer en kaart) en `flask_app_login` (accounts met gehashte wachtwoorden in SQLite).
2. De code staat in een publieke GitHub-repo (zonder geheimen); de server haalt ze op via HTTPS.
3. De server is `ubuntu-te` (10.123.0.254) in CML, achter `router-1`.
4. Router-1 geeft de server internet met Dynamic PAT (overload) en maakt de apps van buitenaf bereikbaar met Static PAT (50505 → 5050, 50555 → 5555).
5. Deel 1: `labvm/deploy_venv.sh` logt via SSH in op de server, haalt de code op (clone/pull), maakt per app een venv en start de apps met `nohup … &`.
6. Deel 2: `labvm/deploy_docker.sh` bouwt per app een Docker-image en start er een container van met een poortkoppeling (`-p`).
7. De login-database staat altijd buiten de code: bij venv in `~/flask_data/login/users.db`, bij Docker in het named volume `flask_login_data`.
8. Daardoor blijven accounts bestaan als ik opnieuw deploy of een container verwijder.
9. Alle scripts gebruiken `set -e` en kunnen meerdere keren na elkaar draaien zonder fout.
10. Met `labvm/status.sh`, `labvm/show_db.sh` en `labvm/test_e2e.sh` toon ik in één keer dat alles werkt.

## 2. Het netwerkpad (externe client → Flask in een container)

```
 Externe client (LABVM/laptop via VPN, bv. 192.168.254.x)
        │  http://10.10.20.201:50505
        ▼
 router-1  Ethernet0/0  10.10.20.201  (ip nat outside)
        │  Static PAT: tcp 10.10.20.201:50505  ->  10.123.0.254:5050
        │  (bestemmingsadres en -poort worden vervangen)
 router-1  Ethernet0/1  10.123.0.1    (ip nat inside)
        │
       SW2 (switch, 10.123.0.0/24)
        │
 ubuntu-te  10.123.0.254:5050          (host)
        │  Docker -p 5050:5050  (docker-proxy / iptables)
        ▼
 container flask-app  172.17.0.x:5050   (Docker-netwerk bridge)
        │
 Flask  app.run(host="0.0.0.0", port=5050)
```
Het antwoord gaat dezelfde weg terug; router-1 zet het bronadres terug naar 10.10.20.201:50505.
Bij de venv-versie valt de Docker-stap weg: Flask luistert rechtstreeks op 10.123.0.254:5050.

Uitgaand (server → GitHub): 10.123.0.254:hoge poort → router-1 **Dynamic PAT** →
10.10.20.201:andere hoge poort → gateway 10.10.20.254 → internet.

## 3. De scripts, blok per blok

### server/settings.sh
Geen eigen taak: alle paden en namen staan hier (repo `~/flask-deployment`, venv's `~/venvs`,
database `~/flask_data/login/users.db`, logs `~/flask_logs`, PID's `~/flask_run`, backups
`~/flask_backup`, sleutel `~/flask_secret.env`, image- en containernamen, volume).
`port_of` geeft de poort van een app (5050 of 5555). De andere server-scripts laden het in met `source`.

### server/prep_venv.sh (deel 1, op de server)
- `set -e`: stop bij de eerste fout, zodat de app nooit start met een half geïnstalleerde omgeving.
- **Blok 1** `command -v git`, `python3 -m pip --version`, `import ensurepip`: wat ontbreekt, komt in `$NEED`; alleen dan `apt-get install`.
- **Blok 2** `mkdir -p`: maakt de mappen; bestaat de map al, dan gebeurt er niets (geen fout).
- **Blok 3** `python3 -m venv ~/venvs/<app>`: alleen als `~/venvs/<app>/bin/python` nog niet bestaat.
- **Blok 4** `~/venvs/<app>/bin/python -m pip install -r requirements.txt`: de python *uit de venv*, dus de pakketten komen in de venv. Bij een tweede keer: "Requirement already satisfied".
- **Blok 5** `SECRET_KEY` eenmalig maken in `~/flask_secret.env` met `umask 077` (alleen leesbaar voor mij).

### server/start_venv.sh <app>
- Controleert met `ss -lnt` dat de poort vrij is, anders stopt het met een duidelijke fout.
- Voor de login-app: `export DATABASE_PATH=~/flask_data/login/users.db` en `SECRET_KEY` inlezen (`set -a; source …`).
- `nohup ~/venvs/<app>/bin/python -u <app>.py > ~/flask_logs/<app>.log 2>&1 &`
  - `nohup`: blijft draaien na het sluiten van SSH; `-u`: logs meteen wegschrijven
  - `> log 2>&1`: stdout én stderr in hetzelfde bestand; `&`: achtergrond
- `echo $! > ~/flask_run/<app>.pid`: `$!` = PID van het laatst gestarte achtergrondproces.

### server/stop_venv.sh <app>
Leest het PID-bestand en doet `kill <PID>` (alleen die ene app). Geen PID-bestand? Dan zoekt het
met `ss -lntp` het python-proces op de poort. Wacht tot de poort vrij is.

### server/backup_db.sh
Kopieert `~/flask_data/login/users.db` en (met `docker volume inspect -f '{{ .Mountpoint }}'`)
het bestand uit het volume naar `~/flask_backup/users_<soort>_<datum>.db`.

### server/prep_docker.sh (deel 2, op de server)
`command -v docker` → zo niet `apt-get install docker.io`; `systemctl enable --now docker`
(nu starten én bij elke boot); `docker info` en `docker run --rm hello-world` als test; `SECRET_KEY` maken.

### labvm/config.sh
IP's, poorten, repo-URL en de functie `op_server`: `ssh -p 2222 cisco@10.10.20.201 "<commando>"`.
`ControlMaster` hergebruikt één SSH-verbinding (sneller, eventueel wachtwoord maar één keer).

### labvm/deploy_venv.sh
1. SSH-test → 2. `git clone` (eerste keer) of `git pull --ff-only` → 3. `prep_venv.sh` →
4. `backup_db.sh`, containers op 5050/5555 stoppen (`docker ps -q --filter publish=5050`), `stop_venv.sh` ×2 →
5. `start_venv.sh` ×2 → 6. `curl` op de server en extern + `git rev-parse HEAD` vs `git ls-remote origin`.
**Lokaal** draaien alleen `ssh`, `echo` en de externe `curl`; al de rest draait **op de server**.

### labvm/deploy_docker.sh
clone/pull + `prep_docker.sh` → `docker build` (tag `latest` + commit-ID) → backup → venv-apps stoppen →
oude containers alleen verwijderen **als ze bestaan** (`docker ps -a --format '{{.Names}}' | grep -qx naam`) →
`docker run -d --restart unless-stopped …` → `docker ps`, `docker port`, `curl`.
Zonder die controle geeft een tweede uitvoering: *"Conflict. The container name is already in use"*.

### labvm/setup_alles.sh (alles vanaf nul)
0. **CML REST API** (`curl` naar `https://10.10.20.161/api/v0`): `POST /authenticate` (token), lab zoeken (`GET /labs`, `lab_title`), `PUT stop`, `PUT wipe`, `DELETE`, dan `POST /import` met `cml/flask_deploy_lab.json` (mijn publieke sleutel wordt in de cloud-init van ubuntu-te gezet) en `PUT start`.
1. Wachten tot `ssh -p 2222 cisco@10.10.20.201` werkt (BatchMode = zonder wachtwoord).
2. Controleren dat de server de repo kan lezen (`git ls-remote https://github.com/...`): bewijst dat NAT en DNS werken.
3. `deploy_docker.sh` (of `deploy_venv.sh`) en `test_e2e.sh` tegen het externe adres.
Het enige wat je typt is het CML-wachtwoord (`read -s`: niet zichtbaar, niet bewaard).

### labvm/status.sh · labvm/show_db.sh · labvm/test_e2e.sh
Status: commits, processen, poorten, images, containers, volumes, logs, curl-codes, aantal gebruikers.
show_db: gebruikers + begin van de hash (via `python3 -c "import sqlite3…"`, want de slim-image heeft geen `sqlite3`-programma).
test_e2e: bereikbaarheid, versie, kaart, HTTPS, account aanmaken, geldige login (200) en ongeldige login (401).

## 4. De Dockerfile, regel per regel

| Regel | Wanneer? | Wat |
|---|---|---|
| `FROM python:3.12-slim` | bouwen | basis-image: kleine Debian met Python 3.12 |
| `WORKDIR /app` | bouwen | werkmap in de container (wordt aangemaakt) |
| `ENV PYTHONUNBUFFERED=1` | bouwen (geldt bij starten) | output meteen in `docker logs` |
| `COPY requirements.txt .` | bouwen | eerst enkel de lijst met pakketten |
| `RUN pip install --no-cache-dir -r requirements.txt` | bouwen | pakketten installeren; `--no-cache-dir` = kleiner image |
| `COPY . .` | bouwen | de rest van de code (minus `.dockerignore`) |
| `RUN mkdir -p /app/data` (login) | bouwen | map waar het volume komt |
| `EXPOSE 5050` | documentatie | zegt *op welke poort de app luistert*, publiceert niets |
| `CMD ["python", "flask_app.py"]` | **starten** | het commando bij `docker run` |

**Build-cache:** elke regel is een laag. Wijzigt enkel de code, dan hergebruikt Docker de laag met
`pip install` (staat vóór `COPY . .`) en bouwt alleen vanaf `COPY . .` opnieuw → veel sneller.

**EXPOSE vs `-p`:** `EXPOSE 5050` is informatie in het image. Pas `docker run -p 5050:5050`
koppelt hostpoort 5050 aan containerpoort 5050. Zonder `-p` is de app van buitenaf onbereikbaar, met of zonder EXPOSE.

## 5. venv versus container

| | Python venv | Docker-container |
|---|---|---|
| Isoleert | enkel de Python-pakketten | bestanden, processen, netwerk, pakketten |
| Python zelf | die van de server (`python3`) | in het image (3.12) |
| Nodig op de server | git, python3, pip, venv | git, Docker Engine |
| Starten | `nohup python -u app.py &` | `docker run -d` |
| Stoppen | `kill <PID>` | `docker stop` |
| Logs | `~/flask_logs/app.log` | `docker logs` |
| Na reboot | stopt (geen service) | start opnieuw (`--restart unless-stopped`) |
| Poort | Flask luistert rechtstreeks | `-p host:container` |
| Data | bestand buiten de repo | named volume |
| Draagbaar | beperkt (hangt af van de server) | hoog (zelfde image overal) |

## 6. De 5 reflectievragen

1. **Verschil venv en container?** Een venv is een map met een eigen set Python-pakketten; de app draait verder gewoon op de server, met de Python en de bestanden van de server. Een container pakt de hele runtime in (Linux-bestanden, Python, pakketten, code) en draait geïsoleerd met eigen processen en een eigen netwerk.
2. **Voordelen van Docker?** Het image is overal identiek (geen "bij mij werkt het"), een nieuwe versie is één `build` + `run`, terug naar een vorige versie kan met de oude image-tag, en de server heeft alleen Docker nodig.
3. **Software op de server?** venv: git, python3, python3-pip, python3-venv. Docker: git en Docker Engine (docker.io). Beide: SSH-server en curl om te testen.
4. **Verkeer extern → container?** Client → 10.10.20.201:50505 → Static PAT op router-1 → 10.123.0.254:5050 → Docker `-p 5050:5050` → container:5050 → Flask (luistert op 0.0.0.0).
5. **Meerdere apps op meerdere servers?** Docker: één image bouwen en op elke server dezelfde `docker run` uitvoeren, gestuurd door een script (zoals `deploy_docker.sh` in een lus over servers). Bij veel servers kies je in de praktijk voor orchestratie, maar dat valt buiten deze cursus.

---

## 7. De 31 evaluatievragen

### Linux en serverbeheer

**1. Start beide apps manueel in LABVM en toon dat ze werken (ook de login).**
(a) [LABVM]
```bash
cd ~/flask-deployment/flask_app && python3 -m venv .venv && .venv/bin/python -m pip install -r requirements.txt
nohup .venv/bin/python -u flask_app.py > app.log 2>&1 &
cd ../flask_app_login && python3 -m venv .venv && .venv/bin/python -m pip install -r requirements.txt
DATABASE_PATH=$HOME/flask_data_labvm/users.db nohup .venv/bin/python -u flask_app_login.py > app.log 2>&1 &
curl http://localhost:5050/health
bash ../labvm/test_e2e.sh localhost 5050 5555
```
(b) `{"status":"ok","version":"Versie 1"}` en 7× OK (incl. geldige login OK, ongeldige 401).
(c) Elke app draait in haar eigen venv. De login-app krijgt een databasepad buiten de repo. De test maakt een account, logt geldig en ongeldig in en toont het verschil.
(d) *Waarom HTTPS op 5555?* De login-app stuurt wachtwoorden; met `ssl_context="adhoc"` maakt Flask een zelf-ondertekend certificaat (zoals in het voorbeeld van de docent).

**2. Welk proces luistert op elke poort? Waar staan de foutmeldingen?**
(a) [SERVER]
```bash
ss -lntp | grep -E ':5050|:5555'
cat ~/flask_run/flask_app.pid; ps -fp $(cat ~/flask_run/flask_app.pid)
tail ~/flask_logs/flask_app.log ~/flask_logs/flask_app_login.log
sudo docker logs --tail 20 flask-app          # bij Docker
```
(b) `LISTEN … 0.0.0.0:5050 … users:(("python",pid=1234,…))`; bij Docker staat er `docker-proxy` (root, dus `sudo ss -lntp`).
(c) `ss -lntp`: **l**istening, **n**umeriek, **t**cp, **p**roces. Het PID uit `ss` moet gelijk zijn aan het PID-bestand. Fouten staan in het logbestand (venv) of in `docker logs` (container).
(d) *Waarom zie je geen proces bij Docker zonder sudo?* `docker-proxy` draait als root; als gewone gebruiker zie je enkel je eigen processen.

**3. Waar staat je script, welke rechten? Uitvoeren zonder uitvoerrecht? `./script.sh` vs `bash script.sh`?**
(a) [LABVM]
```bash
ls -l labvm/ server/
chmod -x labvm/status.sh; ./labvm/status.sh      # Permission denied
bash labvm/status.sh                               # werkt wel
chmod +x labvm/status.sh
```
(b) `-rwxr-xr-x` (x = uitvoerbaar); zonder x: `Permission denied`.
(c) `./script.sh` vraagt het besturingssysteem het bestand uit te voeren → x-recht nodig, en de shebang `#!/bin/bash` kiest de interpreter. `bash script.sh` start bash zelf en geeft het bestand als invoer → enkel leesrecht nodig.
(d) *Wat doet `#!/bin/bash`?* De shebang zegt welk programma het script uitvoert bij `./script.sh`.

**4. Poort van een venv-app vrijmaken voor Docker zonder de andere app te onderbreken; daarna herstellen.**
(a) [SERVER]
```bash
bash ~/flask-deployment/server/stop_venv.sh flask_app
ss -lnt | grep -E ':5050|:5555'                  # 5555 draait nog
sudo docker start flask-app || sudo docker run -d --name flask-app -p 5050:5050 flask-app-image
curl -s localhost:5050/health; curl -sk https://localhost:5555/health
# herstellen
sudo docker stop flask-app
bash ~/flask-deployment/server/start_venv.sh flask_app
```
(b) Na stap 1 luistert enkel 5555; daarna 5050 via docker-proxy; na herstel opnieuw python op 5050.
(c) `stop_venv.sh` stopt alleen het PID uit `flask_app.pid`; de login-app heeft een eigen PID-bestand en blijft draaien.
(d) *Wat als je beide op 5050 probeert?* Docker geeft "port is already allocated" / "address already in use".

**5. HTTP-aanvraag terugvinden in de serverlog. Hoe komen fouten in hetzelfde bestand?**
(a) [LABVM] `curl -s http://10.10.20.201:50505/map > /dev/null` · [SERVER]
```bash
tail -3 ~/flask_logs/flask_app.log          # venv
sudo docker logs --tail 3 flask-app          # Docker
```
(b) `192.168.254.x - - [16/Dec/2026 10:01:02] "GET /map HTTP/1.1" 200 -`
(c) Werkzeug logt per aanvraag: IP, tijd, methode + pad, statuscode. In `> app.log 2>&1` stuurt `>` stdout naar het bestand en `2>&1` stuurt stderr (2) naar dezelfde plaats als stdout (1).
(d) *Waarom zie je het IP van de router/VPN en niet 10.10.20.201?* Static PAT vertaalt alleen het bestemmingsadres; het bronadres van de client blijft.

### GitHub en Python venv

**6. Welke bestanden heeft iemand nodig om je apps op een nieuwe server te installeren?**
(a) Browser: `https://github.com/shyldr/flask-deployment` → README.md, `flask_app/` (flask_app.py, templates/, static/, requirements.txt, Dockerfile), `flask_app_login/` (idem), `server/`, `labvm/`.
(b) Alle code, geen `.db`, geen `.env`, geen venv.
(c) README = instructies; requirements.txt = pakketten met vaste versies; templates/static = HTML/CSS; Dockerfile voor deel 2; scripts automatiseren alles.
(d) *Waarom vaste versies (`Flask==3.1.3`)?* Reproduceerbaar: elke server installeert exact dezelfde versie.

**7. `git clone` vs `git pull`; welke commit staat op de server vs GitHub?**
(a) [SERVER]
```bash
git -C ~/flask-deployment log --oneline -3
git -C ~/flask-deployment rev-parse HEAD
git -C ~/flask-deployment ls-remote origin refs/heads/main
```
(b) Twee keer dezelfde hash.
(c) `clone` = eerste keer de hele repo kopiëren (maakt de map + `.git`). `pull` = in een bestaande kopie alleen de nieuwe commits ophalen en toepassen. Het script kiest met `[ -d ~/flask-deployment/.git ]`.
(d) *Wat doet `--ff-only`?* Alleen bijwerken als het kan zonder merge; lokale wijzigingen op de server geven een duidelijke fout in plaats van een rommelige merge.

**8. Maak een venv. Bewijs dat je de juiste Python gebruikt.**
(a) [SERVER]
```bash
python3 -m venv /tmp/testvenv && source /tmp/testvenv/bin/activate
which python; python -c "import sys; print(sys.executable, sys.prefix)"
deactivate; which python3
~/venvs/flask_app/bin/python -c "import sys, flask; print(sys.executable, flask.__file__)"
```
(b) `/tmp/testvenv/bin/python`; na `deactivate` `/usr/bin/python3`; Flask uit `~/venvs/flask_app/lib/…`.
(c) `activate` zet de venv vooraan in `PATH`. Mijn scripts gebruiken het volledige pad `~/venvs/<app>/bin/python`, dan is activeren niet nodig.
(d) *Staat de venv in GitHub?* Nee, in `.gitignore`; een venv hoort bij één machine.

**9. Hoe installeert je script de dependencies? Hoe herken je een ontbrekende module?**
(a) [SERVER]
```bash
grep -n "pip install" ~/flask-deployment/server/prep_venv.sh
python3 -m venv /tmp/leeg && /tmp/leeg/bin/python ~/flask-deployment/flask_app/flask_app.py
```
(b) `ModuleNotFoundError: No module named 'flask'`
(c) `python -m pip install -r requirements.txt` met de python van de venv. Ontbreekt een pakket, dan crasht de app meteen bij `import`, met die fout in de log.
(d) *Waarom `python -m pip` en niet `pip`?* Zo weet je zeker dat pip van díe Python (de venv) gebruikt wordt.

**10. Installatie-instructies voor beide methodes. Wat laat je buiten de Docker-build en waarom?**
(a) README.md (secties venv en Docker); `cat flask_app/.dockerignore .gitignore`
(b) `.dockerignore`: venv/, __pycache__/, data/, *.db, *.log, *.pid, .env, .git/
(c) `.gitignore` = wat niet in GitHub gaat; `.dockerignore` = wat `COPY . .` niet in het image zet. Een database of `.env` in een image zou in elke container (en bij iedereen met het image) zitten; een venv in het image is nutteloos (verkeerde paden) en groot.
(d) *Waarom staat `Dockerfile` zelf in .dockerignore?* Hij is niet nodig in de container.

### Scripting en automatisering

**11. Voer het prep-script opnieuw uit. Wat gebeurt er?**
(a) [SERVER] `bash ~/flask-deployment/server/prep_venv.sh`
(b) "niets te installeren", "venv bestaat al -> hergebruiken", geen pip-downloads, "bestaat al".
(c) `mkdir -p` geeft geen fout op een bestaande map; de venv wordt niet opnieuw gemaakt; pip ziet dat de juiste versies er zijn ("Requirement already satisfied"). Zo'n script noem je *idempotent*.
(d) *Wanneer installeert pip wel iets?* Als requirements.txt een andere versie vraagt.

**12. Start de deployment vanuit LABVM. Wat draait lokaal, wat op de server?**
(a) [LABVM] `./labvm/deploy_venv.sh`
(b) Blokken 1-6, op het einde "=> gelijk: de server draait de laatste versie".
(c) Lokaal: `source config.sh`, `ssh`, `echo`, externe `curl`. Op de server (alles na `op_server`): git, prep_venv, backup, stop/start, interne curl, rev-parse.
(d) *Hoe zonder wachtwoord?* `setup_alles.sh` zet mijn publieke SSH-sleutel in de cloud-init van ubuntu-te bij het importeren (of manueel: `labvm/setup_ssh_key.sh` met `ssh-copy-id`).

**13. Waar stopt je script als installatie mislukt? Toon `set -e`.**
(a)
```bash
bash -c 'set -e; false; echo "dit zie je niet"'; echo "exitcode: $?"
bash -c 'false; echo "zonder set -e zie je dit wel"'
```
(b) Eerste: niets + `exitcode: 1`; tweede: de tekst.
(c) Met `set -e` stopt het script bij het eerste commando met exitcode ≠ 0, bv. een mislukte `apt-get install` of `pip install`. Dan mag de app niet starten: ze zou crashen of een oude/halve versie draaien.
(d) *Waarom heeft status.sh geen `set -e`?* Een status moet alles tonen, ook als één container niet draait.

**14. Achtergrond en PID (`&`, `$!`, `nohup`)? Wat na `deactivate` en na sluiten van SSH?**
(a) [SERVER] `cat ~/flask-deployment/server/start_venv.sh` en dan `exit` (SSH sluiten), opnieuw inloggen: `ps -fp $(cat ~/flask_run/flask_app.pid)`
(b) Het proces draait nog.
(c) `&` = achtergrond, `$!` = PID daarvan, bewaard in `~/flask_run/<app>.pid`. `nohup` negeert SIGHUP (het "ophangsignaal" bij het sluiten van SSH). `deactivate` verandert alleen het PATH van je shell, niet een draaiend proces.
(d) *Hoe stop je het?* `kill $(cat ~/flask_run/flask_app.pid)` of `server/stop_venv.sh flask_app`.

**15. Hoe vervangt je script een container? Geen conflict bij tweede uitvoering?**
(a) [LABVM] `./labvm/deploy_docker.sh` twee keer na elkaar; `grep -n "grep -qx" labvm/deploy_docker.sh`
(b) Tweede keer: "oude container flask-app verwijderd" en geen fout.
(c) Het script kijkt met `docker ps -a --format '{{.Names}}' | grep -qx flask-app` of de container bestaat en doet dan `docker rm -f` (stop + verwijder). Daarna `docker run` met dezelfde naam. Het volume blijft.
(d) *Waarom niet gewoon `docker run`?* "The container name "/flask-app" is already in use".

### Netwerk en NAT/PAT

**16. Toon dat de server GitHub bereikt. Welke routerinstellingen zijn nodig?**
(a) [SERVER] `ip route; resolvectl dns; ping -c3 10.123.0.1; curl -sI https://github.com | head -1; git ls-remote https://github.com/shyldr/flask-deployment.git HEAD`
[ROUTER] `show ip interface brief`, `show ip route`, `show running-config | include nat|name-server`
(b) `default via 10.123.0.1`, `HTTP/2 200`, een commit-hash + HEAD
(c) Server: gateway 10.123.0.1 en DNS (OpenDNS). Router: route `0.0.0.0/0 via 10.10.20.254`, `ip nat inside` (E0/1) / `ip nat outside` (E0/0), `access-list 1` + `overload` (PAT).
(d) *Waarom werkt `ping 8.8.8.8` niet?* De sandbox blokkeert ICMP naar buiten; TCP (curl) werkt wel.

**17. Uitgaand verkeer genereren en vertaling tonen.**
(a) [SERVER] `curl -sI https://github.com` · [ROUTER] `show ip nat translations` en `show ip nat statistics`
(b) `tcp 10.10.20.201:1024 10.123.0.254:45678 140.82.x.x:443 140.82.x.x:443` + hits stijgen.
(c) Kolommen: Inside global (buitenadres van de router), Inside local (server), Outside local/global (GitHub). PAT onderscheidt sessies met de poort.
(d) *Wat zijn de vaste regels in de tabel?* De Static PAT-regels (50505, 50555, 2222) zonder buitenkant.

**18. Beide apps vanaf een externe client. Waarom verschillen de poorten?**
(a) [LABVM] `bash labvm/test_e2e.sh 10.10.20.201 50505 50555` of browser `http://10.10.20.201:50505`, `https://10.10.20.201:50555`
(b) 7× OK.
(c) Static PAT vertaalt buitenpoort naar binnenpoort. 5050 is extern gereserveerd in CML, dus 50505. Eén buiten-IP kan zo veel interne diensten bedienen.
(d) *Kan een tweede server ook 5050 gebruiken?* Ja, intern wel; extern krijgt hij een andere buitenpoort.

**19. Volg één aanvraag tot in de container.**
(a) [LABVM] `curl http://10.10.20.201:50505/health` · [ROUTER] `show ip nat translations | include 50505` · [SERVER] `sudo docker port flask-app; sudo docker inspect -f '{{.NetworkSettings.IPAddress}}' flask-app; sudo docker logs --tail 1 flask-app`
(b) Zie schema in §2, met het container-IP 172.17.0.x.
(c) 10.10.20.201:50505 → 10.123.0.254:5050 (router) → 172.17.0.x:5050 (Docker) → Flask.
(d) *Wie doet de vertaling op de server?* Docker (iptables-regels + docker-proxy) door `-p`.

**20. Alleen de externe poort van één app wijzigen.**
(a) [ROUTER]
```
configure terminal
no ip nat inside source static tcp 10.123.0.254 5050 interface Ethernet0/0 50505
ip nat inside source static tcp 10.123.0.254 5050 interface Ethernet0/0 50506
end
```
[LABVM] `APP_EXT_PORT=50506 bash labvm/test_e2e.sh 10.10.20.201 50506 50555`
(b) Nieuwe poort werkt, de login-app werkt nog op 50555.
(c) Alleen de router verandert; server, Flask en Docker blijven op 5050.
(d) *Waarom eerst `no …`?* Eén inside-poort kan maar één static-regel hebben.

### Docker en containerbeheer

**21. Vergelijk de twee Dockerfiles.**
(a) `diff flask_app/Dockerfile flask_app_login/Dockerfile`
(b) Verschil: ENV DATABASE_PATH, `mkdir -p /app/data`, EXPOSE 5050 vs 5555, CMD.
(c) Bouwen: FROM, WORKDIR, ENV, COPY, RUN. Starten: alleen CMD.
(d) *Wat als je CMD weglaat?* Dan start de standaard van python:3.12-slim (een Python-prompt) en stopt de container meteen.

**22. Controle of Docker geïnstalleerd is en werkt.**
(a) `sed -n '/2. Software/,/hello-world/p' server/prep_docker.sh` · [SERVER] `command -v docker; systemctl is-active docker; sudo docker info | head; sudo docker run --rm hello-world`
(b) `/usr/bin/docker`, `active`, "Hello from Docker!"
(c) `command -v` = bestaat het programma; `systemctl is-active` = draait de service; hello-world = kan Docker echt een image downloaden en starten.
(d) *Verschil enable en start?* start = nu; enable = ook na reboot; `--now` = beide.

**23. Image + container tonen; tweede container uit hetzelfde image.**
(a) [SERVER]
```bash
sudo docker images | grep flask-app; sudo docker ps
sudo docker run -d --name flask-app-2 -p 5060:5050 flask-app-image
curl -s localhost:5060/health
sudo docker rm -f flask-app-2
```
(b) Twee containers van hetzelfde image, op 5050 en 5060.
(c) Image = sjabloon (alleen-lezen), container = draaiend exemplaar. Andere naam en vrije **host**poort; binnenin blijft het 5050.
(d) *Extern bereikbaar?* Niet zonder extra Static PAT voor 5060.

**24. Poortkoppelingen; EXPOSE vs `-p`.**
(a) [SERVER] `sudo docker port flask-app; sudo docker port flask-app-login; sudo docker inspect -f '{{.Config.ExposedPorts}}' flask-app-image`
(b) `5050/tcp -> 0.0.0.0:5050`
(c) Zie §4.
(d) *`-p 8080:5050`?* Dan is de app op de host bereikbaar via 8080, de container luistert nog op 5050.

**25. Eén container stoppen/starten; inspect, logs, bereikbaarheid.**
(a) [SERVER]
```bash
sudo docker stop flask-app; curl -sk https://localhost:5555/health; curl -s localhost:5050 || echo weg
sudo docker start flask-app
sudo docker inspect -f '{{.State.Status}} {{.RestartCount}} {{.HostConfig.PortBindings}}' flask-app
sudo docker logs --tail 5 flask-app; curl -s localhost:5050/health
```
(b) Login-app blijft ok; flask-app weg en na start terug.
(c) Containers zijn onafhankelijk; `inspect` toont status, poorten, volumes en env.
(d) *Komt een gestopte container terug na reboot?* Niet met `unless-stopped` als jij hem stopte.

### Testen en technisch inzicht

**26. Werkt via localhost maar niet extern: waar loopt het vast?**
(a) Stap per stap: [SERVER] `ss -lntp | grep 5050` (0.0.0.0 of 127.0.0.1?), `curl 10.123.0.254:5050`, `sudo ufw status` · [CLIENT] `curl 10.123.0.254:5050` · [ROUTER] `show ip nat translations`, `show ip interface brief`, `show run | include nat` · [LABVM] `curl 10.10.20.201:50505`
(b) De eerste stap die faalt, is de plek van de fout.
(c) Luistert de app op 127.0.0.1, dan werkt enkel localhost. Dan intern netwerk, dan router (inside/outside, static-regel, poort), dan route/VPN van de client.
(d) *Waarom werkt 127.0.0.1 niet in een container?* Dat is de loopback van de container zelf; Docker stuurt verkeer naar het IP van de container.

**27. Container staat niet in `docker ps`.**
(a) [SERVER] `sudo docker ps -a --filter name=flask-app; sudo docker inspect -f '{{.State.Status}} exit={{.State.ExitCode}} {{.State.Error}}' flask-app; sudo docker logs flask-app`
(b) Niet in `ps -a` = nooit gemaakt; `exited (0)` = gestopt; `exited (1)` + traceback = gecrasht.
(c) Exitcode en logs vertellen waarom.
(d) *Oefening:* een fout in de code → `Exited (1)` met `SyntaxError` in de logs.

**28. Zichtbare wijziging via GitHub uitrollen.**
(a) [LABVM]
```bash
sed -i 's/APP_VERSION = "Versie 1"/APP_VERSION = "Versie 2"/' flask_app/flask_app.py
git commit -am "flask_app: Versie 2" && git push
./labvm/deploy_docker.sh
curl -s http://10.10.20.201:50505/health
```
(b) `"version":"Versie 2"`, commit op server = GitHub, startpagina toont Versie 2, login werkt nog (accounts bestaan nog).
(c) De keten: commit → push → pull op de server → nieuwe build → nieuwe container.
(d) *Hoe terug naar Versie 1?* `git revert` + deploy, of `docker run` met de oude image-tag (commit-ID).

**29. Testresultaten intern en extern; login geldig en ongeldig.**
(a) [SERVER] `bash ~/flask-deployment/labvm/test_e2e.sh 10.123.0.254 5050 5555` · [CLIENT] `wget -qO- http://10.123.0.254:5050/health` · [LABVM] `bash labvm/test_e2e.sh 10.10.20.201 50505 50555`
(b) 7× OK; geldige login "successful" (200), ongeldige "Invalid" (401).
(c) Zie `docs/TESTRESULTATEN.md`.
(d) *Waar zit het verschil in de code?* `verify_v2` vergelijkt de hash met `hmac.compare_digest`.

**30. venv vs container; welke voor tien servers?**
(a) Tabel §5; `./labvm/status.sh`
(c) Docker: één image, overal identiek, makkelijk updaten en terugdraaien, alleen Docker nodig. Een venv hangt af van de Python en de pakketten van elke server.
(d) *Nadeel van Docker?* Extra laag om te leren en te beheren; images nemen schijfruimte in.

### Extra (16 december): persistente data

**31. Waar staat de database? Account blijft na een nieuwe deployment? `docker rm` vs `docker volume rm`?**
(a) [LABVM]
```bash
curl -sk -F username=demo -F password=Demo12345 https://10.10.20.201:50555/signup/v2
./labvm/deploy_docker.sh
curl -sk -F username=demo -F password=Demo12345 https://10.10.20.201:50555/login/v2
./labvm/show_db.sh
```
[SERVER]
```bash
sudo docker volume ls; sudo docker volume inspect flask_login_data
sudo docker rm -f flask-app-login                 # data blijft
bash ~/flask-deployment/server/backup_db.sh       # eerst backup!
sudo docker volume rm flask_login_data            # data weg (alleen in de test)
```
(b) Login blijft "successful" na deploy; `Mountpoint: /var/lib/docker/volumes/flask_login_data/_data`.
(c) venv: `~/flask_data/login/users.db` buiten de repo. Docker: volume buiten de container. `docker rm` wist de container, niet het volume. `docker volume rm` wist de data (kan pas als geen container het gebruikt).
(d) *Backup terugzetten?* Volume opnieuw maken, bestand kopiëren naar het Mountpoint (zie `docs/TESTRESULTATEN.md`, persistentietest).
