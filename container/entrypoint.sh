#!/bin/sh
# Legt beim ersten Start eine settings.json mit Theme, Skills und Anzeigeoptionen an.
# Die Vorlage bindet docker run nach /opt/pi/defaults/settings.json ein, im Image liegt keine.
# Eine vorhandene Datei bleibt unverändert, pi schreibt zur Laufzeit selbst hinein.
# Im Helm-Chart läuft dieses Skript nicht, dort schreibt der Init-Container die Datei.
set -eu
dir="${PI_CODING_AGENT_DIR:-$HOME/.pi/agent}"
defaults=/opt/pi/defaults/settings.json
if [ ! -e "$dir/settings.json" ] && [ -f "$defaults" ]; then
  mkdir -p "$dir"
  cp "$defaults" "$dir/settings.json"
fi
exec "$@"
