# Testresultaten (15 december 2026, DevNet CML-sandbox, lab "Flask Deploy Week 8")

Server `ubuntu-te` 10.123.0.254 (Ubuntu 24.04.1), router-1 buiten 10.10.20.201.
**Let op:** de `labvm/`-scripts zijn hier uitgevoerd vanop ubuntu-te zelf met
`SERVER_HOST=127.0.0.1 SSH_PORT=22` (SSH naar zichzelf), omdat Claude niet in de terminal
van LABVM kon typen. De scripts draaien dus echt via SSH; alleen de "LABVM" was de server zelf.
Daardoor geven de externe curl-tests in de scripts `000` (geen hairpin-NAT); de externe tests
zijn apart gedaan vanuit Chrome op de laptop (via VPN).

| # | Test | Commando | Verwacht | Werkelijk | |
|---|---|---|---|---|---|
| 1 | Router: interfaces en NAT | [ROUTER] `show ip int brief`, `show run \| include ip nat\|ip route` | E0/0 10.10.20.201 up, E0/1 10.123.0.1 up, 4 NAT-regels, route via .254 | zoals verwacht; `ping 10.10.20.254` 100 % | OK |
| 2 | Server: gateway, DNS, GitHub | [SERVER] `ip route; ping -c2 10.123.0.1; curl -sI https://github.com` | default via 10.123.0.1, HTTP 200 | `HTTP/2 200` | OK |
| 3 | sudo zonder wachtwoord | `sudo -n true && echo SUDO_OK` | SUDO_OK | SUDO_OK | OK |
| 4 | Deploy key (read-only) | `git clone git@github.com:shyldr/flask-deployment.git` | clone lukt | clone lukt | OK |
| 5 | deploy_venv.sh, 1e keer | `./labvm/deploy_venv.sh` | clone, venv's, apps gestart, commit gelijk | exit 0, PID's 3636/3642, "gelijk" | OK |
| 6 | Apps op de server (venv) | `ss -lntp \| grep -E ':5050\|:5555'` | python op 0.0.0.0:5050 en :5555 | zoals verwacht | OK |
| 7 | Intern (server-IP) | `bash labvm/test_e2e.sh 10.123.0.254 5050 5555` | 7× OK | 7 OK, 0 NIET OK | OK |
| 8 | Geldige vs ongeldige login | (in test 7) `/login/v2` | 200 "successful" vs 401 "Invalid" | zoals verwacht | OK |
| 9 | Extern flask_app (venv) | Chrome `http://10.10.20.201:50505/health` | `"version":"Versie 1"` | `{"app":"flask_app","status":"ok","version":"Versie 1"}` + weer + kaart | OK |
| 10 | deploy_venv.sh, 2e keer | `./labvm/deploy_venv.sh` | geen fout, "bestaat al", oude PID's gestopt | exit 0, "Already up to date", venv hergebruikt | OK |
| 11 | Persistentie venv | account `demo` → 2e deploy → login | "V2 login successful" | "V2 login successful (secure)" | OK |
| 12 | deploy_docker.sh, 1e keer | `./labvm/deploy_docker.sh` | 2 containers Up, docker port, curl ok | exit 0, `5050/tcp -> 0.0.0.0:5050`, `5555/tcp -> 0.0.0.0:5555` | OK |
| 13 | deploy_docker.sh, 2e keer | idem | geen "name already in use" | exit 0, "oude container … verwijderd" | OK |
| 14 | Persistentie Docker | account `dockerdemo` → 2e deploy → login | successful | "V2 login successful (secure)" | OK |
| 15 | Volume tonen | `sudo docker volume ls; sudo docker volume inspect flask_login_data` | volume + Mountpoint | `/var/lib/docker/volumes/flask_login_data/_data` | OK |
| 16 | Persistentietest volume rm | backup → `docker rm -f` + `docker volume rm` → deploy → login | login faalt (data weg) | "Invalid username or password" | OK |
| 17 | Backup terugzetten | stop container, `cp backup $Mountpoint/users.db`, start | login lukt weer | "V2 login successful (secure)" | OK |
| 18 | Update via GitHub | "Versie 1"→"Versie 2", commit + push, `deploy_docker.sh` | extern Versie 2, login werkt | `{"version":"Versie 2"}` via 10.10.20.201:50505, commit d3886a9 = GitHub, dockerdemo login OK | OK |
| 19 | `set -e` | `bash -c 'set -e; false; echo "dit zie je niet"'; echo $?` | geen tekst, exitcode 1 | exitcode 1 | OK |
| 20 | Eén venv-app stoppen | `server/stop_venv.sh flask_app` | 5555 blijft luisteren | (getest in testomgeving) 5555 bleef | OK |
| 21 | Syntax van alle scripts | `bash -n` + shellcheck | geen fouten | geen fouten (enkel "unused variable" in de config-bestanden) | OK |

## Nog zelf te doen (Claude kon dit niet)

| Test | Waar | Commando |
|---|---|---|
| NAT-vertalingen tonen | [ROUTER] | `show ip nat translations` en `show ip nat statistics` (eerst op de server `curl -sI https://github.com`) |
| Interne client | [CLIENT] client-1 (login cisco/cisco) | `wget -qO- http://10.123.0.254:5050/health` · `wget -qO- --no-check-certificate https://10.123.0.254:5555/health` |
| Login-app in de browser | laptop | `https://10.10.20.201:50555` → Geavanceerd → Doorgaan |
| Deploy echt vanaf LABVM | [LABVM] | `./labvm/setup_ssh_key.sh` (1× wachtwoord) en `./labvm/deploy_docker.sh` |
| Extern volledige test | [LABVM] | `bash labvm/test_e2e.sh 10.10.20.201 50505 50555` |

## Niet getest
- De Dockerfiles konden niet in Claudes eigen testomgeving gebouwd worden (geen toegang tot Docker Hub); ze zijn wel gebouwd en getest op ubuntu-te (tests 12-18).
- Ping naar 8.8.8.8 faalt altijd in de sandbox (ICMP naar buiten geblokkeerd); TCP werkt.
