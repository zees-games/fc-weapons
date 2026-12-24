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
# The quad's sights, wide enough to aim through as they are: a 5 mm peep 1.3 m from the eye had to be cut open, and its
# guards' corners were left hanging. Ring 1.5 times as large with a 38 mm hole, guards and foot out to it, a wider and
# lower front post (add_sights.py stands a brass tip on it) between ears further apart.
python3 tools/move_parts.py $models/quad_rocket_launcher.glb \
	"scale:frame:-.018,.302,.357:.018,.338,.371:0,.32,.364:1.5,1.5,1" \
	"bore:frame:-.026,.294,.357:.026,.346,.371:0,.32:.019" \
	"part:frame:.012,.298,.352:.022,.336,.376:.010,0,0" \
	"part:frame:-.022,.298,.352:-.012,.336,.376:-.010,0,0" \
	"scale:frame:-.019,.254,.345:.019,.303,.383:0,.2543,.364:1.72,1,1" \
	"scale:frame:-.0035,.271,-.405:.0035,.322,-.395:0,.2717,-.4:1.6,.9,1" \
	"part:frame:.008,.271,-.410:.016,.326,-.390:.002,0,0" \
	"part:frame:-.016,.271,-.410:-.008,.326,-.390:-.002,0,0" \
	"scale:frame:-.017,.254,-.415:.017,.275,-.385:0,.2543,-.4:1.15,1,1"
python3 tools/move_parts.py $models/grenade_launcher.glb \
	"part:barrel:.036,.086,-.503:.045,.114,-.489:-.0095,0,0" \
	"part:barrel:-.045,.086,-.503:-.036,.114,-.489:.0095,0,0"
# Its flip-up peep, from a 7.5 mm hole to 11 mm: the front post filled it.
python3 tools/move_parts.py $models/grenade_launcher.glb \
	"bore:frame:-.0095,.1985,.005:.0095,.219,.011:0,.209:.0056"
# The bullpup came with a scope and a holographic sight modelled on: an optic shows only when one is fitted, so both go and
# its own folding notch and hooded post are the sights. The second box of the first drop keeps that notch.
python3 tools/move_parts.py $models/bullpup.glb \
	"drop:body:-.025,.125,-.106:.045,.206,.034:.0002,.142,.004:.0175,.155,.034" \
	"drop:body:-.025,.1265,-.218:.045,.195,-.117"
