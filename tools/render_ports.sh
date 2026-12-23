#!/usr/bin/env bash
# Eject-port check, numbers and one side-on sheet: tools/render_ports.sh <out dir under the project>  (see measure_ejects.gd)
set -euo pipefail
cd "$(dirname "$0")/.."
xvfb-run -a -s "-screen 0 1280x720x24" timeout 600 godot --path . res://tools/measure_ejects.tscn -- "$1" 2>&1 | grep -E "RESULT|ERROR|SCRIPT" | head -90
