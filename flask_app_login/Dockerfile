# Dockerfile voor flask_app_login (registratie/login, HTTPS op poort 5555)
# Bouwen (in de map flask_app_login):  sudo docker build -t flask-app-login-image .
# Starten:
#   sudo docker run -d --name flask-app-login -p 5555:5555 \
#        -v flask_login_data:/app/data -e DATABASE_PATH=/app/data/users.db \
#        --env-file ~/flask_secret.env flask-app-login-image

# Basis-image: kleine Debian-Linux met Python 3.12
FROM python:3.12-slim

# Werkmap in de container
WORKDIR /app

# Logs meteen tonen in "docker logs"; standaardpad van de database in de container
ENV PYTHONUNBUFFERED=1 \
    DATABASE_PATH=/app/data/users.db

# Eerst requirements (build-cache: deze laag blijft herbruikbaar zolang requirements.txt gelijk blijft)
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# Daarna de code; .dockerignore houdt databases, venv, logs en .env buiten het image
COPY . .

# Map voor de database. Bij het starten koppelen we hier het named volume
# flask_login_data aan (-v flask_login_data:/app/data): de data leeft dan
# BUITEN de container en overleeft docker rm en een nieuwe deployment.
RUN mkdir -p /app/data

# Documentatie: de app luistert op 5555 (HTTPS). Publiceren gebeurt met -p.
EXPOSE 5555

# Startcommando van de container
CMD ["python", "flask_app_login.py"]
