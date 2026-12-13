---
name: umgebung
description: Beschreibt die Laufzeitumgebung, in der pi gerade läuft (Betriebssystem, pi-Version, Arbeitsverzeichnis, llama.cpp-Server). Verwenden, wenn der User fragt, wo oder womit pi läuft.
---

# Umgebung

Führe diese Befehle mit dem bash-Tool aus:

```bash
uname -srm
pi --version
pwd
echo "${LLAMA_BASE_URL:-nicht gesetzt}"
curl -fsS --max-time 5 "${LLAMA_BASE_URL}/health" || echo "nicht erreichbar"
```

Antworte danach mit einer kurzen Tabelle mit den Spalten "Punkt" und "Wert" und diesen Zeilen:

- Betriebssystem
- pi-Version
- Arbeitsverzeichnis
- llama.cpp-Server (URL)
- llama.cpp-Status (Ausgabe von /health)

Erfinde keine Werte. Schlägt ein Befehl fehl, trage "unbekannt" ein.
