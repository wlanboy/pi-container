# pi-container

Container-Image und Helm-Chart für den [pi coding agent](https://docs.pi.dev/latest). pi nutzt dabei einen
llama.cpp-Server, der woanders läuft.

pi ist ein Terminal-Programm ohne Netzwerk-Port. Im Cluster wartet der Pod deshalb im Leerlauf, und pi wird
per `kubectl exec` gestartet.

## Image bauen

```bash
docker build -t ghcr.io/wlanboy/pi:1.10.0 .
# andere pi-Version:
docker build --build-arg PI_VERSION=1.10.0 -t ghcr.io/wlanboy/pi:1.10.0 .
```

Für einen llama.cpp-Server auf dem Host muss der Server auf der Docker-Bridge lauschen, zum Beispiel mit
`llama-server --host 172.17.0.1 --port 8080 -m <modell>.gguf`. Der Container erreicht den Host dann über
`host.docker.internal`.

Ein `llama-server` mit festem Modell braucht eine `models.json`. Der eingebaute Provider `llama.cpp` zeigt
nur Modelle aus dem Router-Modus von `llama serve` an (siehe unten), ohne `models.json` meldet pi deshalb
„No models available“. Eine Vorlage liegt in [local/models.json](local/models.json). Darin müssen `id` und
`contextWindow` zum eigenen Server passen, die Werte stehen in `GET <server>/v1/models`.

```bash
PI_REPO=~/git/pi-container
docker run --rm -it \
  --add-host=host.docker.internal:host-gateway \
  -e COLORTERM \
  -v "$PWD:/workspace" -v pi-agent:/home/node/.pi \
  --mount type=bind,src="$PI_REPO/local/models.json",dst=/home/node/.pi/agent/models.json,readonly \
  --mount type=bind,src="$PI_REPO/local/AGENTS.md",dst=/home/node/.pi/agent/AGENTS.md,readonly \
  --mount type=bind,src="$PI_REPO/skills",dst=/opt/pi/skills,readonly \
  ghcr.io/wlanboy/pi:1.10.0
```

[local/AGENTS.md](local/AGENTS.md) sagt pi, dass das Projekt in `/workspace` liegt und dass es Dateien
selbst lesen soll, statt nach ihrem Inhalt zu fragen. Im Helm-Chart steht derselbe Text in `agentsMd`.
Der Mount ist optional, pi läuft auch ohne die Datei. Eine `AGENTS.md` im Projekt selbst ersetzt die Datei nicht,
pi lädt beide. Das Modell muss Tool-Calls beherrschen, sonst kann es die Dateien nicht lesen. Sehr kleine
Modelle ignorieren die Anweisung trotzdem. In einem Test hat LFM2.5-1.2B weiter nach dem Dockerfile
gefragt, Qwen3.5-2B und gemma-4-E2B haben es selbst gelesen und erklärt.

`-e COLORTERM` reicht den Wert des Host-Terminals durch, meist `truecolor`. Fehlt die Variable im
Container, erkennt pi kein Truecolor und rechnet die Farben auf 256 Farben herunter. Bleibt die Anzeige
trotzdem grob, erzwingt `-e PI_TRUE_COLOR=1` Truecolor.

`--mount` bricht ab, wenn die Quelle fehlt, etwa weil `PI_REPO` in der aktuellen Shell nicht gesetzt ist.
`-v` würde stattdessen ein leeres Verzeichnis anlegen, und pi meldet dann `EISDIR` für die `models.json`.

Für jedes `--mount`-Ziel im Volume `pi-agent` legt Docker eine leere Datei an, die root gehört. Diese
Dateien bleiben im Volume, auch wenn spätere Starts ohne den Mount laufen. pi läuft als UID 1000 und kann
sie nicht löschen. Wer danach ohne `models.json` arbeiten will, etwa im Router-Modus (siehe unten), räumt
das Volume vorher auf:

```bash
docker run --rm -u 0 -v pi-agent:/data alpine rm -f /data/agent/models.json /data/agent/AGENTS.md
```

Gibt es noch keine `settings.json` im Agent-Verzeichnis, kopiert das Entrypoint-Skript beim Start
[container/settings.json](container/settings.json) dorthin. Die Datei trägt Skills, Themes und die
Anzeigeoptionen ein (siehe [Terminal und Shell](#terminal-und-shell)). Eine vorhandene `settings.json`
bleibt unverändert, weil pi zur Laufzeit selbst hineinschreibt. Ein Volume, das schon vor dieser Version
benutzt wurde, bekommt die neuen Einstellungen deshalb erst, wenn die alte Datei weg ist:

```bash
docker run --rm -u 0 -v pi-agent:/data alpine rm -f /data/agent/settings.json
```

Die Skills aus `skills/` liegen schon im Image unter `/opt/pi/skills`. Der Mount von `$PI_REPO/skills` ist
optional und überdeckt die Skills im Image mit dem aktuellen Stand aus dem Repo. So wirken Änderungen an
Skills ohne neuen Build.

Lauscht llama-server nur auf `127.0.0.1`, braucht der Container `--network host`, und in der `models.json`
muss `http://127.0.0.1:8080/v1` als `baseUrl` stehen. Dann erreichen pi und jeder Befehl, den das Modell
ausführt, alle Dienste, die auf dem Host an `127.0.0.1` gebunden sind, also auch Datenbanken oder
Dev-Server.

Für den Router-Modus von `llama serve` entfällt die `models.json`. Stattdessen setzt
`-e LLAMA_BASE_URL=http://host.docker.internal:9931` den eingebauten Provider auf den Server. Lag vorher
eine `models.json` per Mount im Volume, bleibt dort eine leere Datei zurück, siehe oben.

## Deployment mit Helm

Die Modell-ID steht im Feld `id` der Antwort von `GET <server>/v1/models`:

```bash
curl -s http://llama.example.internal:8080/v1/models | jq -r '.data[].id'
```

`my-values.yaml`:

```yaml
llamacpp:
  baseUrl: "http://llama.example.internal:8080"
  apiKey: ""               # oder existingSecret / existingSecretKey
  models:
    - id: "/models/Qwen3-Coder-30B-A3B-Instruct-Q4_K_M.gguf"
      name: "Qwen3-Coder-30B"
      contextWindow: 32768
      maxTokens: 8192
```

```bash
helm upgrade --install pi chart/pi -n pi --create-namespace -f my-values.yaml
kubectl -n pi exec -it deploy/pi -- pi
kubectl -n pi exec deploy/pi -- pi -p "Fasse die README zusammen"
```

`kubectl exec` gibt `COLORTERM` nicht an den Pod weiter. Das Chart setzt deshalb `PI_TRUE_COLOR=1` unter
`env`, damit pi Truecolor statt 256 Farben ausgibt. Für ein Terminal ohne Truecolor kommt dort `"0"` hin.

## Wie pi den Server findet

Das Chart konfiguriert zwei Wege:

1. **`models.json`**, wenn `llamacpp.models` gesetzt ist. Das Chart legt einen OpenAI-kompatiblen Provider
   (`llamacpp.providerId`, Standard `llamacpp`) mit der Basis-URL `<baseUrl>/v1` an. Das passt zu einem
   einfachen `llama-server` mit festem Modell und funktioniert in der TUI und im Print-Mode (`pi -p`).
   Provider und erstes Modell werden automatisch als Standard in `settings.json` eingetragen.
2. **`LLAMA_BASE_URL` und `LLAMA_API_KEY`** als Umgebungsvariablen. Damit arbeitet der eingebaute Provider
   `llama.cpp`, der für den Router-Modus von `llama serve` gedacht ist. Er lädt die Modellliste vom Server
   und bietet `/llama` zum Laden und Entladen von Modellen. In pi 1.10.0 holt er die Liste nur in der
   interaktiven TUI, im Print-Mode nicht.

Hat jemand im Pod `/login llama.cpp` ausgeführt, steht die URL in `auth.json` und hat Vorrang vor
`LLAMA_BASE_URL`. Mit `pi auth logout llama.cpp` wird der Eintrag wieder entfernt.

`PI_OFFLINE=1` nicht setzen: Die Variable blockiert auch das Laden der Modellliste vom llama.cpp-Router.

## Skills

Der Ordner [skills/](skills/) enthält [Skills](https://docs.pi.dev/latest/skills) für pi. Jeder Skill ist
ein Unterordner mit einer `SKILL.md`, die im Frontmatter `name` und `description` angibt. Das Dockerfile
kopiert den Ordner nach `/opt/pi/skills`, und das Chart trägt diesen Pfad unter `skills` in `settings.json`
ein.

Mitgeliefert ist der Beispiel-Skill [umgebung](skills/umgebung/SKILL.md). Er liest Betriebssystem,
pi-Version, Arbeitsverzeichnis und den Status des llama.cpp-Servers aus. pi lädt ihn selbst, wenn eine
Frage dazu passt, oder ausdrücklich mit `/skill:umgebung`. Der Skill braucht ein Modell, das Tool-Calls
beherrscht.

Neuer Skill:

```bash
mkdir skills/mein-skill
$EDITOR skills/mein-skill/SKILL.md   # Frontmatter: name: mein-skill, description: ...
docker build -t ghcr.io/wlanboy/pi:1.10.0 .
```

Bei `docker run` trägt die Default-`settings.json` aus dem Image den Pfad ein. Bei einer älteren
`settings.json` im Volume fehlt er, dann hilft `pi --skill /opt/pi/skills` beim Start.

## Terminal und Shell

pi nutzt das Theme `light/nachtschicht`. Auf einem hellen Terminal zeigt pi das eingebaute Theme `light`,
auf einem dunklen das mitgelieferte [nachtschicht](themes/nachtschicht.json) mit Petrol als Akzentfarbe
und Bernstein für Überschriften. `/settings` wechselt das Theme für die laufende Installation,
`pi --use-theme system` nur für einen Start. Mit `system` übernimmt pi die Farben des Terminals.

Eigene Themes kommen als JSON-Datei nach [themes/](themes/), der Dateiname entspricht dem Feld `name`. Das
Dockerfile kopiert den Ordner nach `/opt/pi/themes`, die `settings.json` trägt ihn unter `themes` ein.
Format und Farbrollen beschreibt die [Theme-Doku](https://docs.pi.dev/latest/themes).

Die `settings.json` setzt außerdem zwei Anzeigeoptionen:

- `editorPaddingX: 1` lässt im Eingabefeld ein Zeichen Abstand zum Rahmen.
- `terminal.showTerminalProgress: true` zeigt im Terminal-Tab an, dass pi gerade arbeitet.
  Das Terminal muss dafür OSC 9;4 unterstützen, zum Beispiel Windows Terminal.

Im Helm-Chart stehen die Werte unter `settings.content`, bei `docker run` in
[container/settings.json](container/settings.json).

Eine Shell im Container (`kubectl -n pi exec -it deploy/pi -- bash` oder `docker run ... bash`) hat einen
farbigen Prompt mit Arbeitsverzeichnis und Git-Branch sowie die Aliase `ll`, `ls`, `grep` und `tree` mit
Farben. Die Einstellungen stehen in [container/bash.bashrc](container/bash.bashrc), das Dockerfile hängt sie
an `/etc/bash.bashrc` an. Die Befehle, die pi ausführt, laufen in einer nicht interaktiven Shell und
bekommen davon nichts mit.

Zusätzlich zu `git`, `rg` und `curl` enthält das Image `bat`, `fd`, `fzf`, `jq`, `less`, `nano`, `ps` und
`tree`. Das Modell kann sie ebenfalls benutzen.

Für Commits braucht git Name und E-Mail. `start.sh` übernimmt `user.name` und `user.email` aus der
Git-Konfiguration des Hosts und setzt damit `GIT_AUTHOR_*` und `GIT_COMMITTER_*`. Bei `docker run` geht
das von Hand mit `-e GIT_AUTHOR_NAME=... -e GIT_COMMITTER_NAME=...` und den passenden `*_EMAIL`-Variablen,
im Helm-Chart über `git.userName` und `git.userEmail`. Das Image trägt `/workspace` als `safe.directory`
ein. Deshalb funktioniert git auch dann, wenn der Projektordner nicht UID 1000 gehört. Zugangsdaten für
`git push` bringt der Container nicht mit. `EDITOR=nano` gilt auch für den externen Editor von pi,
`LANG=C.UTF-8` sorgt für Umlaute in Shell und Werkzeugen.

## Speicher und Konfiguration

| Pfad im Pod | Inhalt | Volume |
|---|---|---|
| `/workspace` | Arbeitsverzeichnis | PVC `<release>-workspace` |
| `/home/node/.pi/agent` | `settings.json`, `models.json`, `auth.json`, Sessions | PVC `<release>-agent` |
| `/home/node`, `/tmp` | Rest des Home-Verzeichnisses, temporäre Dateien | `emptyDir` |

Beide PVCs tragen `helm.sh/resource-policy: keep` und bleiben bei `helm uninstall` erhalten.

Ein Init-Container kopiert bei jedem Start die Dateien aus der ConfigMap in das Agent-Verzeichnis:

- `models.json` wird immer aus den Values geschrieben und gelöscht, wenn `llamacpp.models` leer ist.
- `AGENTS.md` wird gelöscht, wenn `agentsMd` leer ist.
- `settings.json` und `AGENTS.md` werden mit `settings.overwrite: true` (Standard) bei jedem Start
  überschrieben. Was pi zur Laufzeit dort ändert, geht beim Neustart verloren. Mit `false` werden die Dateien
  nur angelegt, wenn sie fehlen.

Der Container läuft als UID 1000 mit read-only Root-Dateisystem, ohne Capabilities und ohne
ServiceAccount-Token.

## Sicherheit

pi führt Shell-Befehle mit den Rechten des Containers aus. Alles, was der Pod erreichen kann (Netzwerk,
gemountete Volumes, Umgebungsvariablen), kann auch das Modell erreichen. Das Chart bringt keine
NetworkPolicy mit. Eine eigene Policy, die nur den llama.cpp-Server und die nötigen Paketquellen freigibt,
begrenzt den Netzwerkzugriff des Pods.

`LLAMA_API_KEY` steht als Umgebungsvariable im Container. Jeder Prozess dort kann ihn lesen, auch Befehle,
die das Modell ausführt. Der Key sollte deshalb nur für den llama.cpp-Server gelten und für nichts anderes.

Die Sessions im Agent-Verzeichnis enthalten den kompletten Verlauf, also auch Zugangsdaten, die pi gelesen
oder ausgegeben hat. Vor dem Export oder der Weitergabe einer Session den Inhalt prüfen.

pi schreibt direkt in `/workspace`. Ein Git-Repo dort oder ein Snapshot des Volumes vor größeren Aufgaben
macht Änderungen nachvollziehbar und lässt sich zurückrollen.

Siehe auch [Security](https://docs.pi.dev/latest/security) und
[Containerization](https://docs.pi.dev/latest/containerization).
