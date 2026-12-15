# flask_app - Microweb app (Lab 6.2.7), uitgebreid met:
#   1. huidige datum en tijd
#   2. landkaart (OpenStreetMap / Leaflet)
#   3. actueel weerbericht (Open-Meteo API, geen API-key nodig;
#      fallback: MET Norway API wanneer Open-Meteo niet bereikbaar is)
# Gebaseerd op: https://github.com/yroosel/PythonExperiments/tree/main/flask_app
#
# Deployment:
#   - luistert op 0.0.0.0 (alle netwerkkaarten), poort 5050 (zoals sample_app van de cursus)
#   - debug=False: de debug-reloader start 2 processen, dan klopt het PID-bestand niet meer
#   - APP_VERSION hieronder is de zichtbare versie op de startpagina
#     (demo: "Versie 1" -> "Versie 2", commit + push, opnieuw deployen)
import datetime
import os
from zoneinfo import ZoneInfo

import requests
from flask import Flask, render_template, request

microweb_app = Flask(__name__)

# Zichtbaar versienummer op de startpagina en in /health
APP_VERSION = "Versie 2"

# Standaardlocatie: Brussel (aan te passen via ?city=..&lat=..&lon=..)
DEFAULT_CITY = os.environ.get("CITY", "Brussel")
DEFAULT_LAT = float(os.environ.get("LAT", "50.8503"))
DEFAULT_LON = float(os.environ.get("LON", "4.3517"))
TZ = ZoneInfo(os.environ.get("APP_TZ", "Europe/Brussels"))
# MET Norway vraagt een identificerende User-Agent
USER_AGENT = os.environ.get("WEATHER_UA", "flask-deployment-lab/1.0 github.com/shyldr")

WEATHER_CODES = {
    0: "Helder", 1: "Overwegend helder", 2: "Half bewolkt", 3: "Bewolkt",
    45: "Mist", 48: "Rijpmist", 51: "Lichte motregen", 53: "Motregen",
    55: "Zware motregen", 61: "Lichte regen", 63: "Regen", 65: "Zware regen",
    71: "Lichte sneeuw", 73: "Sneeuw", 75: "Zware sneeuw", 80: "Regenbuien",
    81: "Hevige regenbuien", 82: "Zeer hevige regenbuien", 95: "Onweer",
    96: "Onweer met hagel", 99: "Zwaar onweer met hagel",
}


MET_SYMBOLS = {
    "clearsky": "Helder", "fair": "Overwegend helder", "partlycloudy": "Half bewolkt",
    "cloudy": "Bewolkt", "fog": "Mist", "lightrain": "Lichte regen", "rain": "Regen",
    "heavyrain": "Zware regen", "lightrainshowers": "Lichte regenbuien",
    "rainshowers": "Regenbuien", "heavyrainshowers": "Hevige regenbuien",
    "lightsnow": "Lichte sneeuw", "snow": "Sneeuw", "heavysnow": "Zware sneeuw",
    "sleet": "Natte sneeuw", "lightsleet": "Lichte natte sneeuw",
    "rainandthunder": "Onweer met regen",
}


def _open_meteo(lat, lon):
    r = requests.get(
        "https://api.open-meteo.com/v1/forecast",
        params={
            "latitude": lat,
            "longitude": lon,
            "current": "temperature_2m,relative_humidity_2m,wind_speed_10m,weather_code",
            "timezone": "Europe/Brussels",
        },
        timeout=5,
    )
    r.raise_for_status()
    cur = r.json()["current"]
    return {
        "temperature": cur["temperature_2m"],
        "humidity": cur["relative_humidity_2m"],
        "wind": cur["wind_speed_10m"],
        "description": WEATHER_CODES.get(cur["weather_code"], "Onbekend"),
        "source": "Open-Meteo",
    }


def _met_norway(lat, lon):
    r = requests.get(
        "https://api.met.no/weatherapi/locationforecast/2.0/compact",
        params={"lat": round(lat, 4), "lon": round(lon, 4)},
        headers={"User-Agent": USER_AGENT},
        timeout=5,
    )
    r.raise_for_status()
    now = r.json()["properties"]["timeseries"][0]["data"]
    det = now["instant"]["details"]
    symbol = (now.get("next_1_hours") or now.get("next_6_hours") or {}) \
        .get("summary", {}).get("symbol_code", "")
    base = symbol.split("_")[0]
    return {
        "temperature": det["air_temperature"],
        "humidity": det.get("relative_humidity"),
        "wind": round(det.get("wind_speed", 0) * 3.6, 1),   # m/s -> km/u
        "description": MET_SYMBOLS.get(base, base or "Onbekend"),
        "source": "MET Norway",
    }


def get_weather(lat, lon):
    """Client API-request (REST, JSON): eerst Open-Meteo, anders MET Norway."""
    for provider in (_open_meteo, _met_norway):
        try:
            return provider(lat, lon)
        except Exception as exc:  # geen internet, timeout, geblokkeerd, ...
            microweb_app.logger.warning("Weer via %s mislukt: %s", provider.__name__, exc)
    return None


def location():
    return (
        request.args.get("city", DEFAULT_CITY),
        request.args.get("lat", DEFAULT_LAT, type=float),
        request.args.get("lon", DEFAULT_LON, type=float),
    )


@microweb_app.route("/")
def main():
    city, lat, lon = location()
    return render_template(
        "index.html",
        datetime_now=datetime.datetime.now(TZ).strftime("%d/%m/%Y %H:%M:%S"),
        version=APP_VERSION,
        city=city, lat=lat, lon=lon,
        weather=get_weather(lat, lon),
    )


@microweb_app.route("/time")
def time():
    return render_template("time.html")


@microweb_app.route("/map")
def map():
    city, lat, lon = location()
    return render_template("map.html", city=city, lat=lat, lon=lon)


@microweb_app.route("/weather")
def weather():
    city, lat, lon = location()
    return render_template("weather.html", city=city, lat=lat, lon=lon,
                           weather=get_weather(lat, lon))


@microweb_app.route("/health")
def health():
    return {"status": "ok", "app": "flask_app", "version": APP_VERSION}


if __name__ == "__main__":
    # 0.0.0.0 = luister op alle netwerkkaarten. Met 127.0.0.1 zou de app enkel
    # bereikbaar zijn vanop de machine zelf (of, in Docker, vanuit de container zelf).
    microweb_app.run(host="0.0.0.0", port=int(os.environ.get("PORT", 5050)), debug=False)
