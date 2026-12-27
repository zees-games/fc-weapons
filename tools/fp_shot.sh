#!/usr/bin/env bash
# tools/fp_shot.sh <id>... : each gun's first-person view (hip, aim, three reload moments, left side) as one sheet per gun
# in screenshots/fp/. A GPU job: sudo -u gamedev heavy -- tools/fp_shot.sh <id>... (never on llvmpipe).
set -uo pipefail
cd "$(dirname "$0")/.."
out=screenshots/fp
mkdir -p "$out"; touch screenshots/.gdignore
ids=$(IFS=,; echo "$*")
xvfb-run -a -s "-screen 0 1280x720x24" timeout 600 godot --path . --resolution 640x360 \
    res://tools/fp_shot.tscn -- --out "$PWD/$out" --ids "$ids" 2>&1 | grep -E 'FPSHOT|Using Device|SCRIPT ERROR' | head -60
ls "$out"/*.png >/dev/null 2>&1 || { echo "fp_shot: no shots" >&2; exit 1; }
