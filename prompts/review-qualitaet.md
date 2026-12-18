---
description: Code-Review der Änderungen mit Schwerpunkt Codequalität
argument-hint: "[basis, z. B. main oder HEAD~3]"
---
Mach ein Code-Review der Änderungen in /workspace. Schwerpunkt ist die Codequalität. Ändere keine Dateien in
/workspace.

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
- Lies bei Bedarf den umgebenden Code mit `read`, um den Zusammenhang zu verstehen.

## Worauf du achtest

- Korrektheit: Logikfehler, Grenzfälle, falsche Bedingungen, Off-by-one, `null` oder leere Werte.
- Fehlerbehandlung: verschluckte Fehler, fehlende Prüfungen, unklare Fehlermeldungen.
- Lesbarkeit: Namen, zu lange Funktionen, tiefe Verschachtelung, irreführende Kommentare.
- Wartbarkeit: doppelter Code, unnötige Komplexität, toter Code, harte Werte statt Konfiguration.
- Stil: Passt der neue Code zum vorhandenen Code im Projekt?
- Tests: Fehlen Tests für neues oder geändertes Verhalten?

## Ausgabe

Gib die Befunde als Liste aus, sortiert nach Schwere (Hoch, Mittel, Niedrig). Jeder Befund hat diese Form:

`[Schwere] datei:zeile – Problem. Vorschlag.`

- Nenne nur Befunde, die du im Code gesehen hast. Erfinde keine Zeilennummern.
- Keine Befunde zu Dingen, die der Diff nicht berührt.
- Findest du nichts, schreib das in einem Satz.

## Ergebnis speichern

Speichere die Befunde danach als Markdown-Datei. Den Dateinamen liefert dieser Befehl:

```bash
ziel="/reviews/$(printenv PI_PROJECT || echo workspace)"
mkdir -p "$ziel" && echo "$ziel/$(date +%Y-%m-%d-%H%M)-qualitaet.md"
```

Schreib die Datei mit dem Werkzeug `write`. Oben stehen Projekt, Datum, die geprüfte Basis und der Commit aus
`git rev-parse --short HEAD`, darunter dieselbe Liste wie in deiner Antwort. Nenne am Ende den Pfad der Datei.
