#!/usr/bin/env bash
# Builds the beta as one .exe, without game art:
#   tools/build/build_beta.sh [version]    (builds/H3Survivors-beta-<v>.exe)
# Players import from their own install on first start; the importer and an
# embeddable Python (downloaded once from python.org into builds/cache/, trimmed by
# tools/build/trim_python.py) come packed.
# Before building: nothing may wait to be committed (project.godot's version
# aside), the version must be newer than the newest build in builds/ (FORCE=1
# builds it anyway), and tools\check.ps1 -Quick must pass.
# Afterwards the version is committed as "Beta <version>" and tagged
# beta-<version>, only the KEEP_BUILDS newest builds stay in builds/ (default 3;
# the rest go to the Recycle Bin), and docs/PROJECT-STATUS.md is rebuilt and
# committed if it changed.
# RELEASE=1 also makes the GitHub release beta-<version> on RELEASE_REPO
# (default Sixius/H3Survivors) with the .exe attached, which the game's update
# check (UpdateCheck) reads as the latest version. It needs the GitHub CLI (gh),
# logged in (gh auth login); without RELEASE=1 nothing goes to GitHub.
# Set GODOT to your Godot console executable if it isn't at the default path.
set -euo pipefail

cd "$(dirname "$0")/../.."
GODOT="${GODOT:-godot}"
PYTHON_VERSION="3.12.10"
# The version shown in Options and named in the file: project.godot's
# config/version. A version given here is written there first.
VERSION="${1:-$(sed -n 's/^config\/version="\(.*\)"$/\1/p' project.godot)}"
if [ -z "$VERSION" ]; then
	echo "No config/version in project.godot; give a version." >&2
	exit 1
fi

# Versions as 0.5.14, sorted by number, oldest first.
sort_versions() { sort -t. -k1,1n -k2,2n -k3,3n; }
build_versions() { ls builds/H3Survivors-beta-*.exe 2>/dev/null | sed 's/.*H3Survivors-beta-\(.*\)\.exe$/\1/' | sort_versions; }

# Everything committed, so the tag names exactly what was built.
if [ -n "$(git status --porcelain --untracked-files=no -- . ':!project.godot')" ]; then
	echo "Commit the changes first (git status); only project.godot's version may differ." >&2
	exit 1
fi
NEWEST="$(build_versions | tail -1)"
if [ -n "$NEWEST" ] && [ "${FORCE:-0}" != 1 ] \
		&& [ "$(printf '%s\n%s\n' "$NEWEST" "$VERSION" | sort_versions | tail -1)" = "$NEWEST" ]; then
	echo "Version $VERSION is not newer than the last build, $NEWEST: give a newer one (or FORCE=1)." >&2
	exit 1
fi
RELEASE_REPO="${RELEASE_REPO:-Sixius/H3Survivors}"
if [ "${RELEASE:-0}" = 1 ]; then
	command -v gh > /dev/null || { echo "RELEASE=1 needs the GitHub CLI (gh): https://cli.github.com" >&2; exit 1; }
	gh auth status > /dev/null 2>&1 || { echo "RELEASE=1: log in first (gh auth login)." >&2; exit 1; }
	if gh release view "beta-$VERSION" --repo "$RELEASE_REPO" > /dev/null 2>&1; then
		echo "$RELEASE_REPO already has the release beta-$VERSION: give a newer version." >&2
		exit 1
	fi
fi
echo "Running tools\\check.ps1 -Quick..."
powershell -NoProfile -ExecutionPolicy Bypass -File tools/check.ps1 -Quick > /dev/null 2>&1 \
	|| { echo "tools\\check.ps1 -Quick failed: run it to see why." >&2; exit 1; }

sed -i "s/^config\/version=.*/config\/version=\"$VERSION\"/" project.godot

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
mkdir -p builds "$WORK/helper"

OUT="builds/H3Survivors-beta-$VERSION.exe"
PYTHON_ZIP="builds/cache/python-$PYTHON_VERSION-embed-amd64.zip"
if [ ! -f "$PYTHON_ZIP" ]; then
	echo "Downloading Python $PYTHON_VERSION (embeddable)..."
	mkdir -p builds/cache
	curl -fsSL -o "$PYTHON_ZIP.part" \
		"https://www.python.org/ftp/python/$PYTHON_VERSION/python-$PYTHON_VERSION-embed-amd64.zip"
	mv "$PYTHON_ZIP.part" "$PYTHON_ZIP"
fi
# Without the parts the importer never uses (tools/build/trim_python.py).
python -I tools/build/trim_python.py "$PYTHON_ZIP" "$WORK/python-embed.zip"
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

# The version committed and the build tagged, so each .exe can be traced to its code.
if ! git diff --quiet -- project.godot; then
	powershell -NoProfile -ExecutionPolicy Bypass -File tools/commit.ps1 -Message "Beta $VERSION" project.godot
fi
git tag -f "beta-$VERSION" > /dev/null
echo "Tagged beta-$VERSION"

# Only the newest builds stay; the rest go to the Recycle Bin.
build_versions | head -n "-${KEEP_BUILDS:-3}" | while read -r OLD; do
	powershell -NoProfile -Command "Add-Type -AssemblyName Microsoft.VisualBasic; \
		[Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile((Resolve-Path 'builds/H3Survivors-beta-$OLD.exe').Path, \
		'OnlyErrorDialogs', 'SendToRecycleBin')" && echo "Moved builds/H3Survivors-beta-$OLD.exe to the Recycle Bin"
done

echo "Updating docs/PROJECT-STATUS.md..."
python tools/project_status.py
if ! git diff --quiet -- docs/PROJECT-STATUS.md; then
	powershell -NoProfile -ExecutionPolicy Bypass -File tools/commit.ps1 \
		-Message "Project status: update after building $(basename "$OUT")" docs/PROJECT-STATUS.md
fi

# The GitHub release, newest and not a pre-release, so GitHub's "latest" (the
# update check's version_url) names it. GitHub puts the tag on its own default
# branch, whose history is not this one's.
if [ "${RELEASE:-0}" = 1 ]; then
	echo "Making the GitHub release beta-$VERSION on $RELEASE_REPO..."
	gh release create "beta-$VERSION" "$OUT" --repo "$RELEASE_REPO" --latest \
		--title "H3 Survivors beta $VERSION" \
		--notes "Download $(basename "$OUT") and run it; it imports the art from your own Heroes III install on first start." \
		|| { echo "The GitHub release failed; the build is in $OUT. Make it by hand or run gh release create again." >&2; exit 1; }
fi
