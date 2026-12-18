---
description: Code-Review der Änderungen mit Schwerpunkt Sicherheit
argument-hint: "[basis, z. B. main oder HEAD~3]"
---
Mach ein Sicherheits-Review der Änderungen in /workspace. Ändere keine Dateien in /workspace.

## Änderungen bestimmen

Führe diese Befehle mit dem bash-Tool aus:

```bash
cd /workspace
base="$(git merge-base ${1:-HEAD} HEAD)"
git status --short
git diff --stat "$base"
```

- Du prüfst alle Commits seit `$base` und dazu die gestagten und nicht gestagten Änderungen.
- Dateien mit `??` in `git status` sind neu und nicht versioniert. Lies sie mit `read`.
- Ist der Diff leer und keine Basis angegeben, prüfe den letzten Commit mit `git show HEAD`.
- Hol dir den Diff Datei für Datei mit `git diff "$base" -- <datei>`, nicht alles auf einmal.
- Verfolge Eingaben mit `read` und `rg` bis dorthin, wo sie verwendet werden.

## Worauf du achtest

- Injection: SQL, Shell-Befehle, Pfade (`../`), Templates, HTML/JavaScript (XSS).
- Eingaben: fehlende Validierung von Benutzereingaben, Dateien, Headern und Umgebungsvariablen.
- Zugriff: fehlende oder umgehbare Prüfung von Anmeldung und Berechtigung.
- Geheimnisse: Passwörter, Tokens oder Keys im Code, in Konfigurationsdateien oder in Logs.
- Kryptografie: eigene Verfahren, veraltete Algorithmen, feste Schlüssel oder IVs, unsichere Zufallszahlen.
- Netzwerk: abgeschaltete TLS-Prüfung, Anfragen an URLs aus Benutzereingaben (SSRF).
- Deserialisierung und Parser: unsichere Formate, XML mit externen Entities.
- Container und Deployment: Root-User, `latest`-Tags, zu weite Rechte, offene Ports, Secrets im Image.
- Abhängigkeiten: neue Pakete, auffällig alte oder nicht fest gepinnte Versionen.

## Ausgabe

Gib die Befunde als Liste aus, sortiert nach Schwere (Kritisch, Hoch, Mittel, Niedrig). Jeder Befund hat
diese Form:

`[Schwere] datei:zeile – Problem. Wie ein Angreifer es ausnutzen kann. Vorschlag.`

- Nenne nur Befunde, die du im Code gesehen hast. Erfinde keine Zeilennummern.
- Beschreib einen Angriff nur, wenn er mit dem gezeigten Code möglich ist. Allgemeine Ratschläge ohne
  konkrete Stelle gehören nicht in die Liste.
- Findest du nichts, schreib das in einem Satz.

## Ergebnis speichern

Speichere die Befunde danach als Markdown-Datei. Den Dateinamen liefert dieser Befehl:

```bash
ziel="/reviews/$(printenv PI_PROJECT || echo workspace)"
mkdir -p "$ziel" && echo "$ziel/$(date +%Y-%m-%d-%H%M)-sicherheit.md"
```

Schreib die Datei mit dem Werkzeug `write`. Oben stehen Projekt, Datum, die geprüfte Basis und der Commit aus
`git rev-parse --short HEAD`, darunter dieselbe Liste wie in deiner Antwort. Nenne am Ende den Pfad der Datei.
