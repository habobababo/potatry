#!/bin/bash
# Rauchtest: startet eine Einzelspielerwelt headless, baut ein paar Maschinen,
# simuliert 10 Sekunden und gibt Laufzeiten aus.
cd "$(dirname "$0")/.." && GODOT_SILENCE_ROOT_WARNING=1 ${GODOT:-godot} --headless --path . -- --smoke 2>&1 | grep -vE "^\s*$"
