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

Lokal gegen einen llama.cpp-Server auf dem Host:

```bash
docker run --rm -it --network host \
  -v "$PWD:/workspace" -v pi-agent:/home/node/.pi \
  -e LLAMA_BASE_URL=http://127.0.0.1:8080 \
  ghcr.io/wlanboy/pi:1.10.0
```

Ohne `models.json` sieht pi dabei nur den eingebauten Provider `llama.cpp` (siehe unten).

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

Ohne Chart, also bei `docker run`, fehlt der Eintrag in `settings.json`. Dann den Pfad beim Start angeben:
`pi --skill /opt/pi/skills`.

## Speicher und Konfiguration

| Pfad im Pod | Inhalt | Volume |
|---|---|---|
| `/workspace` | Arbeitsverzeichnis | PVC `<release>-workspace` |
| `/home/node/.pi/agent` | `settings.json`, `models.json`, `auth.json`, Sessions | PVC `<release>-agent` |
| `/home/node`, `/tmp` | Rest des Home-Verzeichnisses, temporäre Dateien | `emptyDir` |

Beide PVCs tragen `helm.sh/resource-policy: keep` und bleiben bei `helm uninstall` erhalten.

Ein Init-Container kopiert bei jedem Start die Dateien aus der ConfigMap in das Agent-Verzeichnis:

- `models.json` wird immer aus den Values geschrieben und gelöscht, wenn `llamacpp.models` leer ist.
- `settings.json` und `AGENTS.md` werden mit `settings.overwrite: true` (Standard) bei jedem Start
  überschrieben. Was pi zur Laufzeit dort ändert, geht beim Neustart verloren. Mit `false` werden die Dateien
  nur angelegt, wenn sie fehlen.

Der Container läuft als UID 1000 mit read-only Root-Dateisystem, ohne Capabilities und ohne
ServiceAccount-Token.

## Sicherheit

pi führt Shell-Befehle mit den Rechten des Containers aus. Alles, was der Pod erreichen kann (Netzwerk,
gemountete Volumes, Umgebungsvariablen), kann auch das Modell erreichen. Das Chart bringt keine
NetworkPolicy mit. Eine eigene Policy, die nur den llama.cpp-Server und die nötigen Paketquellen freigibt,
begrenzt den Netzwerkzugriff des Pods. Siehe auch
[Security](https://docs.pi.dev/latest/security).
