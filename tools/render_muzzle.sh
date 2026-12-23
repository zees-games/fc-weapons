#!/usr/bin/env bash
# Muzzle proof sheet, one PNG per gun: tools/render_muzzle.sh <out dir under the project> [gun,gun...]  (see render_muzzle.gd)
set -euo pipefail
cd "$(dirname "$0")/.."
xvfb-run -a -s "-screen 0 1280x720x24" timeout 900 godot --path . --resolution 1280x720 --fixed-fps 60 --script tools/render_muzzle.gd -- "$1" "${2:-}" 2>&1 | grep -E "RESULT|ERROR|SCRIPT" | head -80
