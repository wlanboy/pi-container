#!/usr/bin/env bash
# Startet den pi-Container für einen Projektordner.
# Fragt nach dem Basisordner (Standard ~/git), listet dessen Unterordner nach
# Änderungsdatum (neueste zuerst) und startet pi im gewählten Ordner.
#
# Aufruf:
#   ./start.sh                          pi interaktiv
#   ./start.sh -p <vorlage> [arg ...]   Prompt-Vorlage aus prompts/ einmal ausführen, z. B.
#                                       ./start.sh -p review-sicherheit main
#   ./start.sh -p                       Vorlage aus einer Liste wählen
#   ./start.sh <befehl ...>             anderer Befehl im Container, z. B. ./start.sh bash
set -euo pipefail

PI_REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PI_IMAGE="${PI_IMAGE:-ghcr.io/wlanboy/pi:1.10.0}"
# Ziel für gespeicherte Reviews (/reviews im Container): ein Host-Pfad oder der Name eines Docker-Volumes.
PI_REVIEWS="${PI_REVIEWS:-$PI_REPO/reviews}"

# Vorlagen in prompts/ mit Name und description aus dem Frontmatter auflisten
list_prompts() {
  local f
  for f in "$PI_REPO"/prompts/*.md; do
    [[ -e "$f" ]] || continue
    printf '%s\t%s\n' "$(basename "$f" .md)" "$(sed -n 's/^description: *//p' "$f" | head -n 1)"
  done
}

cmd=("$@")
if [[ "${1:-}" == "-p" || "${1:-}" == "--prompt" ]]; then
  shift
  mapfile -t prompts < <(list_prompts)
  if (( ${#prompts[@]} == 0 )); then
    echo "Keine Vorlagen in $PI_REPO/prompts" >&2
    exit 1
  fi
  if (( $# == 0 )); then
    for i in "${!prompts[@]}"; do
      IFS=$'\t' read -r name desc <<<"${prompts[$i]}"
      printf '%3d) %-24s %s\n' "$((i + 1))" "$name" "$desc"
    done
    while true; do
      read -r -p "Vorlage [1]: " choice
      choice="${choice:-1}"
      if [[ "$choice" =~ ^[0-9]+$ ]] && (( choice >= 1 && choice <= ${#prompts[@]} )); then
        break
      fi
      echo "Bitte eine Zahl zwischen 1 und ${#prompts[@]} eingeben."
    done
    template="${prompts[$((choice - 1))]%%$'\t'*}"
    read -r -p "Argumente, z. B. Basis-Branch [keine]: " -a args
  else
    template="$1"
    shift
    args=("$@")
    if [[ ! -f "$PI_REPO/prompts/$template.md" ]]; then
      echo "Unbekannte Vorlage: $template. Vorhanden sind:" >&2
      printf '  %s\n' "${prompts[@]%%$'\t'*}" >&2
      exit 1
    fi
  fi
  # pi zerlegt die Argumente wie eine Shell, Argumente mit Leerzeichen brauchen Anführungszeichen.
  message="/$template"
  for a in "${args[@]}"; do
    [[ "$a" == *[[:space:]]* ]] && a="\"$a\""
    message+=" $a"
  done
  cmd=(pi --print "$message")
fi

read -r -p "Basisordner [~/git]: " base
base="${base:-$HOME/git}"
base="${base/#\~/$HOME}"
if [[ ! -d "$base" ]]; then
  echo "Ordner nicht gefunden: $base" >&2
  exit 1
fi
base="$(cd "$base" && pwd)"

# Unterordner nach mtime sortiert, neueste zuerst (versteckte Ordner ausgelassen)
mapfile -t dirs < <(
  find "$base" -mindepth 1 -maxdepth 1 -type d ! -name '.*' -printf '%T@\t%p\n' \
    | sort -rn | cut -f2-
)
if (( ${#dirs[@]} == 0 )); then
  echo "Keine Unterordner in $base" >&2
  exit 1
fi

for i in "${!dirs[@]}"; do
  d="${dirs[$i]}"
  printf '%3d) %-40s %s\n' "$((i + 1))" "$(basename "$d")" "$(date -r "$d" '+%Y-%m-%d %H:%M')"
done

while true; do
  read -r -p "Nummer [1]: " choice
  choice="${choice:-1}"
  if [[ "$choice" =~ ^[0-9]+$ ]] && (( choice >= 1 && choice <= ${#dirs[@]} )); then
    break
  fi
  echo "Bitte eine Zahl zwischen 1 und ${#dirs[@]} eingeben."
done
workdir="${dirs[$((choice - 1))]}"

# Git-Identität vom Host, damit Commits im Container Name und E-Mail haben.
git_env=()
for key in name email; do
  val="$(git -C "$workdir" config "user.$key" || true)"
  [[ -n "$val" ]] || continue
  KEY="${key^^}"
  git_env+=(-e "GIT_AUTHOR_$KEY=$val" -e "GIT_COMMITTER_$KEY=$val")
done

# Einen fehlenden Host-Ordner legt sonst Docker an, und der gehört dann root.
if [[ "$PI_REVIEWS" == */* ]]; then
  mkdir -p "$PI_REVIEWS"
  PI_REVIEWS="$(cd "$PI_REVIEWS" && pwd)"
fi

echo "Starte ${cmd[*]:-pi} für $workdir"
exec docker run --rm -it \
  --add-host=host.docker.internal:host-gateway \
  -e COLORTERM \
  "${git_env[@]}" \
  -e PI_PROJECT="$(basename "$workdir")" \
  -v "$workdir:/workspace" -v pi-agent:/home/node/.pi \
  -v "$PI_REVIEWS:/reviews" \
  --mount type=bind,src="$PI_REPO/local/models.json",dst=/home/node/.pi/agent/models.json,readonly \
  --mount type=bind,src="$PI_REPO/local/AGENTS.md",dst=/home/node/.pi/agent/AGENTS.md,readonly \
  --mount type=bind,src="$PI_REPO/skills",dst=/opt/pi/skills,readonly \
  --mount type=bind,src="$PI_REPO/prompts",dst=/opt/pi/prompts,readonly \
  --mount type=bind,src="$PI_REPO/themes",dst=/opt/pi/themes,readonly \
  --mount type=bind,src="$PI_REPO/container/settings.json",dst=/opt/pi/defaults/settings.json,readonly \
  "$PI_IMAGE" "${cmd[@]}"
