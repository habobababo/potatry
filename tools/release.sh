#!/bin/bash
# Release bauen und auf GitHub veröffentlichen.
#
#   tools/release.sh --dry-run   nur bauen (export/release-<Version>/), nichts hochladen
#   tools/release.sh             bauen + GitHub-Release v<Version> anlegen
#
# Vorher: Version in scripts/defs.gd (VERSION) und project.godot (config/version) erhöhen,
# CHANGELOG.md-Abschnitt "## <Version> – ..." schreiben, committen und pushen.
#
# Das Release enthält:
#   Potatry-<V>.pck           Inhaltspaket – das lädt der Updater im Spiel
#   latest.json               Versions-Info für den Updater (Version, Engine, Prüfsumme, Änderungen)
#   Potatry-<V>-linux.zip     Komplett-Download Linux
#   Potatry-<V>-windows.zip   Komplett-Download Windows
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT=${GODOT:-godot}
DRY=0
[ "${1:-}" = "--dry-run" ] && DRY=1

REPO=$(grep -oP 'const REPO := "\K[^"]+' scripts/updater.gd)
V=$(grep -oP 'const VERSION := "\K[^"]+' scripts/defs.gd)
PV=$(grep -oP 'config/version="\K[^"]+' project.godot)
if [ "$V" != "$PV" ]; then
	echo "Version passt nicht: scripts/defs.gd sagt $V, project.godot sagt $PV." >&2
	exit 1
fi
ENGINE=$("$GODOT" --version | grep -oP '^\d+\.\d+')
NOTES=$(awk -v v="$V" '$0 ~ "^## "v" " {on=1; next} /^## / {if (on) exit} on' CHANGELOG.md)
if [ -z "$NOTES" ]; then
	echo "Kein Abschnitt \"## $V – ...\" in CHANGELOG.md." >&2
	exit 1
fi

if [ $DRY = 0 ]; then
	if ! git diff --quiet HEAD -- || [ -n "$(git ls-files --others --exclude-standard)" ]; then
		echo "Es gibt nicht committete Änderungen – erst committen und pushen." >&2
		exit 1
	fi
	git fetch -q origin
	if [ "$(git rev-parse HEAD)" != "$(git rev-parse '@{u}')" ]; then
		echo "HEAD ist nicht gepusht – erst git push." >&2
		exit 1
	fi
	if gh release view "v$V" -R "$REPO" >/dev/null 2>&1; then
		echo "Release v$V gibt es schon – Version erhöhen." >&2
		exit 1
	fi
fi

OUT=export/release-$V
rm -rf "$OUT" export/linux export/windows
mkdir -p "$OUT" export/linux export/windows
echo "== Baue Potatry $V (Engine $ENGINE)"
"$GODOT" --headless --path . --export-release Linux export/linux/Potatry.x86_64 >/dev/null 2>&1
"$GODOT" --headless --path . --export-release Windows export/windows/Potatry.exe >/dev/null 2>&1
"$GODOT" --headless --path . --export-pack Linux "$OUT/Potatry-$V.pck" >/dev/null 2>&1
for f in export/linux/Potatry.x86_64 export/windows/Potatry.exe "$OUT/Potatry-$V.pck"; do
	[ -s "$f" ] || { echo "Export fehlgeschlagen: $f fehlt (Export-Vorlagen für $ENGINE installiert?)" >&2; exit 1; }
done

python3 - "$OUT" "$V" "$ENGINE" "$REPO" "$NOTES" <<'EOF'
import hashlib, json, os, sys, zipfile
out, v, engine, repo, notes = sys.argv[1:6]
for plat in ("linux", "windows"):
    src = os.path.join("export", plat)
    with zipfile.ZipFile(os.path.join(out, f"Potatry-{v}-{plat}.zip"), "w", zipfile.ZIP_DEFLATED) as z:
        for name in sorted(os.listdir(src)):
            info = zipfile.ZipInfo.from_file(os.path.join(src, name), f"Potatry/{name}")
            info.compress_type = zipfile.ZIP_DEFLATED
            with open(os.path.join(src, name), "rb") as f:
                z.writestr(info, f.read())
pck = f"Potatry-{v}.pck"
data = open(os.path.join(out, pck), "rb").read()
manifest = {
    "version": v,
    "engine": engine,
    "pck": pck,
    "sha256": hashlib.sha256(data).hexdigest(),
    "size": len(data),
    "notes": notes.strip(),
    "page": f"https://github.com/{repo}/releases/tag/v{v}",
}
json.dump(manifest, open(os.path.join(out, "latest.json"), "w"), ensure_ascii=False, indent=1)
print(json.dumps({k: manifest[k] for k in ("version", "engine", "pck", "size", "sha256")}, ensure_ascii=False))
EOF
ls -la "$OUT"

if [ $DRY = 1 ]; then
	echo "== Probelauf: nichts hochgeladen."
	exit 0
fi
TARGET=()
ORIGIN=$(git remote get-url origin | sed -E 's#(https://github.com/|git@github.com:)##; s#\.git$##')
[ "$ORIGIN" = "$REPO" ] && TARGET=(--target "$(git rev-parse HEAD)")
gh release create "v$V" -R "$REPO" "${TARGET[@]}" --title "Potatry $V" --notes "$NOTES" \
	"$OUT/Potatry-$V.pck" "$OUT/latest.json" "$OUT/Potatry-$V-linux.zip" "$OUT/Potatry-$V-windows.zip"
echo "== Veröffentlicht: https://github.com/$REPO/releases/tag/v$V"
