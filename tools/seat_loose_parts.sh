#!/usr/bin/env bash
# Seats the launchers' loose tabs on their frame and barrel after a rebuild. A seated part is out of its box, so a rerun stops there.
set -euo pipefail
cd "$(dirname "$0")/.."
models=addons/fc_weapons/assets/models
python3 tools/move_parts.py $models/quad_rocket_launcher.glb \
	"part:frame:.058,.107,.378:.082,.117,.396:0,-.0325,0" \
	"part:frame:-.082,.107,.378:-.058,.117,.396:0,-.0325,0" \
	"part:frame:.058,.233,.378:.082,.243,.396:0,.0325,0" \
	"part:frame:-.082,.233,.378:-.058,.243,.396:0,.0325,0" \
	"part:frame:-.110,.193,.352:-.102,.217,.376:.0045,0,0"
python3 tools/move_parts.py $models/grenade_launcher.glb \
	"part:barrel:.036,.086,-.503:.045,.114,-.489:-.0095,0,0" \
	"part:barrel:-.045,.086,-.503:-.036,.114,-.489:.0095,0,0"
