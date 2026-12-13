#!/bin/sh
# Legt beim ersten Start eine settings.json mit Theme, Skills und Anzeigeoptionen an.
# Eine vorhandene Datei bleibt unverändert, pi schreibt zur Laufzeit selbst hinein.
# Im Helm-Chart läuft dieses Skript nicht, dort schreibt der Init-Container die Datei.
set -eu
dir="${PI_CODING_AGENT_DIR:-$HOME/.pi/agent}"
if [ ! -e "$dir/settings.json" ]; then
  mkdir -p "$dir"
  cp /opt/pi/defaults/settings.json "$dir/settings.json"
fi
exec "$@"
