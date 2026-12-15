# Demo-spiekbrief (evaluatie 16 december)

## Vóór de evaluatie klaarzetten (15 min)
1. VPN naar de sandbox aan (Cisco Secure Client) · CML openen: `https://10.10.20.161` → lab **Flask Deploy Week 8** → alle nodes groen.
   Is de sandbox nieuw? Dashboard → **Import** → `cml/flask_deploy_lab.yaml` → **Start Lab**, of gewoon op LABVM: `./labvm/setup_alles.sh` (wist en importeert het lab via de CML-API, deploy key, deployment).
2. Drie consoles openen in CML: **router-1** (`enable`), **ubuntu-te** (logt automatisch in), **client-1** (cisco/cisco).
3. Op LABVM/laptop (Git Bash): `cd ~/flask-deployment && git pull`
4. Beginsituatie controleren [SERVER]: `cd ~/flask-deployment && git pull && ./labvm/status.sh`
   → 2 containers Up, images aanwezig, volume `flask_login_data`, curl 200.
   Draait er niets? `SERVER_HOST=127.0.0.1 SSH_PORT=22 ./labvm/deploy_docker.sh` (op de server) of `./labvm/deploy_docker.sh` (LABVM).
5. Browser-tabs: `http://10.10.20.201:50505`, `https://10.10.20.201:50555` (certificaat al aanvaard), GitHub-repo.
6. `docs/UITLEG.md` open: per vraag de commando's.

## Volgorde van de demo (± 10 min)
| # | Waar | Commando | Wat zeg/toon je |
|---|---|---|---|
| 1 | browser | beide apps | werken extern via 50505/50555 |
| 2 | [ROUTER] | `show run \| include nat` · `show ip nat translations` | Dynamic PAT + Static PAT |
| 3 | [SERVER] | `ip route; curl -sI https://github.com \| head -1` | server heeft internet |
| 4 | [LABVM] | `ls -l labvm server` · `less labvm/deploy_docker.sh` | scripts, set -e, stappen |
| 5 | [SERVER] | `cat flask_app/Dockerfile` | build-cache, EXPOSE vs -p |
| 6 | [SERVER] | `sudo docker images; sudo docker ps; sudo docker port flask-app` | image vs container |
| 7 | [SERVER] | `./labvm/show_db.sh` · `sudo docker volume inspect flask_login_data` | persistente data, hash |
| 8 | [LABVM] | versie verhogen in `flask_app/flask_app.py` (`APP_VERSION`), `git commit -am "Versie 3" && git push`, `./labvm/deploy_docker.sh` | wijziging via GitHub |
| 9 | browser/[LABVM] | `curl -s http://10.10.20.201:50505/health` | nieuwe versie extern, login werkt nog |
| 10 | [LABVM] | `bash labvm/test_e2e.sh 10.10.20.201 50505 50555` | 7× OK (geldig/ongeldig) |

## Snelle redmiddelen
- Container weg/gestopt: `sudo docker ps -a` → `sudo docker logs <naam>` → `sudo docker start <naam>` of opnieuw `deploy_docker.sh`.
- Poort bezet: `sudo ss -lntp | grep 5050` → venv-app? `bash server/stop_venv.sh flask_app`.
- Terug naar venv: `./labvm/deploy_venv.sh` (stopt de containers op die poorten). Terug naar Docker: `./labvm/deploy_docker.sh`.
- Database-backup: `bash server/backup_db.sh` → `~/flask_backup/`.
- `set -e`-test: `bash -c 'set -e; false; echo "dit zie je niet"'; echo $?`

## Huidige toestand (15 dec, 17:20)
Docker draait **Versie 2** (commit d3886a9). Accounts: `dockerdemo` (Docker-volume), `demo` (venv-database). Wachtwoord van beide testaccounts: `Demo12345`.
