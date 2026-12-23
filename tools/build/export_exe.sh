#!/usr/bin/env bash
# Exports the game as one .exe, without game art, and does nothing else (no
# checks, commits or tags): tools/build/export_exe.sh <out.exe>
# Used by tools/build/build_beta.sh and by the GitHub build
# (.github/workflows/build.yml). The version is project.godot's as it stands.
# Players import from their own install on first start; the importer and an
# embeddable Python (downloaded once from python.org into builds/cache/, trimmed by
# tools/build/trim_python.py) come packed.
# Set GODOT to the Godot console executable if it isn't at the default path, and
# PYTHON to the Python that runs trim_python.py (default: python).
set -euo pipefail

cd "$(dirname "$0")/../.."
GODOT="${GODOT:-godot}"
PYTHON="${PYTHON:-python}"
PYTHON_VERSION="3.12.10"
# python.org's own SHA-256 of that zip (its .spdx.json beside the download);
# change both together.
PYTHON_SHA256="4acbed6dd1c744b0376e3b1cf57ce906f9dc9e95e68824584c8099a63025a3c3"

OUT="${1:?give the .exe to make}"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$(dirname "$OUT")" "$WORK/helper"

PYTHON_ZIP="builds/cache/python-$PYTHON_VERSION-embed-amd64.zip"
if [ ! -f "$PYTHON_ZIP" ]; then
	echo "Downloading Python $PYTHON_VERSION (embeddable)..."
	mkdir -p builds/cache
	curl -fsSL -o "$PYTHON_ZIP.part" \
		"https://www.python.org/ftp/python/$PYTHON_VERSION/python-$PYTHON_VERSION-embed-amd64.zip"
	mv "$PYTHON_ZIP.part" "$PYTHON_ZIP"
fi
# Every build, so a cached copy is checked too.
if ! echo "$PYTHON_SHA256 *$PYTHON_ZIP" | sha256sum --check --status; then
	echo "$PYTHON_ZIP is not python.org's (its SHA-256 differs from PYTHON_SHA256): nothing was built." >&2
	echo "Delete it to download it again." >&2
	exit 1
fi
# Without the parts the importer never uses (tools/build/trim_python.py).
"$PYTHON" -I tools/build/trim_python.py "$PYTHON_ZIP" "$WORK/python-embed.zip"
EXTRAS=("$PWD/tools/importer" "res://tools/importer" "$WORK/python-embed.zip" "res://python/python-embed.zip"
	"$PWD/LICENSE" "res://LICENSE" "$PWD/THIRD-PARTY.txt" "res://THIRD-PARTY.txt")

echo "Exporting the game..."
"$GODOT" --headless --export-release "Windows Beta" "$WORK/game.exe" > "$WORK/export.log" 2>&1 \
	|| { tail -20 "$WORK/export.log"; exit 1; }

echo "Adding the extra files and joining it into one .exe..."
echo "config_version=5" > "$WORK/helper/project.godot"
cp tools/build/repack_beta.gd "$WORK/helper/"
"$GODOT" --headless --path "$WORK/helper" -s repack_beta.gd -- \
	"$WORK/game.exe" "$WORK/game.pck" "$WORK/out.exe" "${EXTRAS[@]}"
mv "$WORK/out.exe" "$OUT"
echo "Built $OUT ($(du -h "$OUT" | cut -f1))"
