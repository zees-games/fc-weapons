#!/usr/bin/env bash
# One sheet per gun and view of every attachment it takes: tools/render_attach_pairs.sh <out_dir under the project> [gun...]  (see render_attach_pairs.gd)
set -euo pipefail
cd "$(dirname "$0")/.."
xvfb-run -a -s "-screen 0 1600x900x24" timeout 1700 godot --path . --resolution 800x450 --script tools/render_attach_pairs.gd -- "$@" 2>&1 | grep -E "RESULT|ERROR|SCRIPT" | head -80
