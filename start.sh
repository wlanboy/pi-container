#!/usr/bin/env bash
# Startet den pi-Container für einen Projektordner.
# Fragt nach dem Basisordner (Standard ~/git), listet dessen Unterordner nach
# Änderungsdatum (neueste zuerst) und startet pi im gewählten Ordner.
#
# Aufruf: ./start.sh [Befehl im Container ...]   z. B. ./start.sh bash
set -euo pipefail

PI_REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PI_IMAGE="${PI_IMAGE:-ghcr.io/wlanboy/pi:1.10.0}"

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

echo "Starte pi für $workdir"
exec docker run --rm -it \
  --add-host=host.docker.internal:host-gateway \
  -e COLORTERM \
  "${git_env[@]}" \
  -v "$workdir:/workspace" -v pi-agent:/home/node/.pi \
  --mount type=bind,src="$PI_REPO/local/models.json",dst=/home/node/.pi/agent/models.json,readonly \
  --mount type=bind,src="$PI_REPO/local/AGENTS.md",dst=/home/node/.pi/agent/AGENTS.md,readonly \
  --mount type=bind,src="$PI_REPO/skills",dst=/opt/pi/skills,readonly \
  "$PI_IMAGE" "$@"
