#!/bin/bash
# Funktionstest: Bandkette mit Trichter → Mutterknolle, Haus-Prüfung (dicht/Loch), Nacht mit Tomaten,
# Waffen, Schlafen, Tod + Neustart am Bett, Speichern/Laden. Gibt TEST OK/FAIL je Punkt aus.
cd "$(dirname "$0")/.." && GODOT_SILENCE_ROOT_WARNING=1 ${GODOT:-godot} --headless --path . -- --featuretest 2>&1 | grep -E "TEST|ERROR"
