#!/bin/bash
# Bildschirmfoto aus dem Spiel (für Grafik-Prüfungen):  tools/foto.sh AUSGABE.png [ZOOM] [X,Y in Zellen] [weitere Argumente]
cd "$(dirname "$0")/.."
out=$(realpath -m "$1"); z=${2:-2.6}; pos=${3:+--pos=$3}; shift 3 2>/dev/null
GODOT_SILENCE_ROOT_WARNING=1 timeout 120 xvfb-run -a -s "-screen 0 1600x900x24" ${GODOT:-godot} --path . --resolution 1600x900 -- --host --seed=5 --zoom=$z $pos --ohne-hud "$@" --shot=150:$out --quit-after=160 2>&1 | grep -E "SCRIPT ERROR|Parse Error|ERROR: .*res://" | head -5
