# Dockerfile voor flask_app (microweb app met datum/tijd, weer en kaart)
# Bouwen (in de map flask_app):  sudo docker build -t flask-app-image .
# Starten:                       sudo docker run -d --name flask-app -p 5050:5050 flask-app-image
# Naamgeving zoals in de cursus (sample-app-image / sample-app).

# Basis-image: een kleine Debian-Linux met Python 3.12 al geïnstalleerd
FROM python:3.12-slim

# Werkmap in de container; alle volgende commando's draaien hier
WORKDIR /app

# Python-output niet bufferen: print/log verschijnt meteen in "docker logs"
ENV PYTHONUNBUFFERED=1

# Eerst ENKEL requirements.txt kopiëren en installeren.
# Docker bewaart elke stap als laag (build-cache): zolang requirements.txt niet
# wijzigt, hergebruikt een nieuwe build deze laag en moet pip niets opnieuw downloaden.
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# Daarna de rest van de code (app, templates, static). Wijzigt enkel de code,
# dan wordt alleen vanaf hier opnieuw gebouwd. .dockerignore houdt rommel buiten.
COPY . .

# Documenteert dat de app op poort 5050 luistert (publiceert NIETS; dat doet "docker run -p")
EXPOSE 5050

# Het commando dat draait bij het STARTEN van de container (niet bij het bouwen)
CMD ["python", "flask_app.py"]
