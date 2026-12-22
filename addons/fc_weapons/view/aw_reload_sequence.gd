extends RefCounted

## A reload as phases from an art's `reload` row and the rounds left: hand targets, gun turn and what is in sight, 0 to 1.
## Row keys: `style`, `eject`, `part`, `round`, `case`, `clip`, `loader`, `weights`, `hands`, `anchors`, `prop_scale`, `prop_real`, `gun_scale`,
## `cover` (the lid a belt gun lifts, aw_feed_cover.gd),
## `show_turn` (degrees, [x, y, z]: the fresh magazine's turn while the hand brings it up, so a thin one is seen broadside).
## Preloaded by path (no class_name), like aw_reload_parts.gd. Positions are in Aim space.

const STYLES: Array[StringName] = [&"magazine", &"pistol", &"revolver", &"tube", &"bolt", &"belt", &"launcher", &"rocket_muzzle", &"rear_tube", &"cylinder", &"cell", &"generic"]

## Gun offsets per pose, [position, rotation degrees], turned about the grip as AwWeaponPose's reload keys are.
const GUN := {
	&"rest": [Vector3.ZERO, Vector3.ZERO],
	&"tilt": [Vector3(-0.07, 0.055, 0.015), Vector3(12.0, 14.0, -42.0)],
	&"lift": [Vector3(-0.065, 0.08, 0.0), Vector3(32.0, 18.0, -22.0)],
	## A magazine gun brought back toward upright while the fresh magazine is shown and hooked in: held at the tilt's 42 degrees
	## through the show beat the gun read as rolled 40 degrees for half the reload (rm17 smg D2). Same place as the tilt, so the glove
	## still reaches the magazine (at 20 degrees and nearer it held the drum shotgun's magazine 35% of the show, under 60%). Rolled back
	## 16 degrees (to 26) the eased turn kinked 0.056 degrees a frame after its peak (smg selftest, at most 0.05).
	&"present": [Vector3(-0.07, 0.055, 0.015), Vector3(12.0, 14.0, -30.0)],
	&"cant": [Vector3(-0.03, 0.025, 0.0), Vector3(4.0, 10.0, -16.0)],
	&"open": [Vector3(-0.075, 0.085, 0.0), Vector3(30.0, 20.0, -48.0)],
	&"dump": [Vector3(-0.05, 0.10, 0.02), Vector3(62.0, 12.0, -26.0)],
	&"roll": [Vector3(-0.08, 0.07, 0.015), Vector3(14.0, 15.0, -62.0)],
	&"port": [Vector3(-0.10, 0.095, 0.05), Vector3(10.0, 21.0, -6.0)],
	&"heavy": [Vector3(-0.10, 0.09, 0.03), Vector3(11.0, 16.0, -32.0)],
	## Level, raised and swung across toward the middle of the view so the muzzle is in reach: a rocket is pushed in at the muzzle,
	## never with the tube aimed at the sky. Pulled back toward the shoulder instead (z 0.14, no lift), the support hand worked
	## below the frame for the whole reload and popped back at its end (headless_viewarms, weapon-polish judge D1).
	&"level": [Vector3(-0.05, 0.10, 0.0), Vector3(6.0, 18.0, -8.0)],
	## A drum launcher held level while its cylinder is swung out sideways: never nose-up (a break-open pitches the muzzle down, a magazine gun up).
	## A multi-tube launcher eased a little about its grip so its rear comes toward the support hand (the bores stay level) while a rocket
	## is pushed in at the back. Swung 34 degrees (with the hip yaw) it showed the back faces of all four tubes, a gun turned sideways
	## (footage-1217 seg1 #11, seg2 #17); headless_viewarms holds the sideways swing to 30 degrees.
	&"rear": [Vector3(-0.06, 0.05, 0.06), Vector3(0.0, -16.0, -8.0)],
	&"swing": [Vector3(-0.06, 0.05, 0.02), Vector3(-6.0, 14.0, -34.0)],
	&"break": [Vector3(-0.09, 0.09, 0.02), Vector3(-26.0, 28.0, -18.0)],
	&"settle": [Vector3(0.0, -0.004, 0.02), Vector3(-2.0, 2.0, 0.0)],
}

## A prop's height above the hand that carries it, so it reads as held between the fingers.
const CARRY := Vector3(0.0, 0.035, 0.0)
## A muzzle-loaded rocket, metres up its own length from the nozzle: where the support hand holds it (round the warhead's
## body), and how much of it (the booster) is inside the tube once it is home.
const ROCKET_HOLD := 0.29
const ROCKET_INSET := 0.19
## The fastest the gun may turn between two keys, in degrees a second on average: the keys are joined by a
## Catmull-Rom curve, whose peak runs about half again over the average, so this keeps a 60 fps frame near 10 degrees.
const TURN_RATE := 400.0
## Where a bolt gun's single rounds are taken from after the first: loops on the support side, just below and behind the port.
const LOOPS := Vector3(-0.10, -0.08, 0.06)
## Gun length per style the parts are sized for; a model drawn at another size scales them with it.
const REAL_LENGTH := {&"pistol": 0.22, &"revolver": 0.28, &"magazine": 0.85, &"cell": 0.8, &"tube": 1.0, &"bolt": 1.1, &"belt": 1.1, &"launcher": 0.75, &"rocket_muzzle": 0.9, &"rear_tube": 0.87, &"cylinder": 0.75}
## Which part each style reloads with.
const PART := {&"magazine": &"box_magazine", &"pistol": &"box_magazine", &"cell": &"cell", &"belt": &"ammo_box", &"tube": &"shell", &"launcher": &"grenade", &"rocket_muzzle": &"rocket", &"rear_tube": &"rocket", &"cylinder": &"grenade", &"bolt": &"clip", &"revolver": &"speedloader"}
## Which part each style reloads with.

var style: StringName = &"generic"
var empty := false
var ejected := 0
var loaded := 0
var prop_scale := 1.0
## [{name, t0, t1, gun, left: Vector3, right: Vector3 offset from the grip}]
var phases: Array = []
var left_keys: Array = []
var right_keys: Array = []
var gun_keys: Array = []
## [{part, segments: [[t0, t1, mode, a: Vector3, i, turn0, turn1]]}]; mode "hand" (follows the left hand), "rhand", "at" (fixed),
## "from" (starts at a, rides in the hand), "into" (eases from the hand to a), "fall" (from a), "drop" (falls from where the hand was
## at t0), "eject". The optional turn0/turn1 (degrees) ramp the prop's turn over the segment.
var props: Array = []
## While the gun's own magazine is out of it: [t0, t1], or empty.
var own_out: Array = []
## Set before [method compose]: drop the old magazine on every reload (else only an empty one, a full one going to the pouch).
var drop_always := true
## Set before [method compose]: work the charging handle or slide on every reload (default: only after the last round).
var charge_always := false
## What the composed magazine reload does: the old magazine dropped, the action worked.
var dropped := false
var charged := false

var _anchors: Dictionary = {}
var _grip := Vector3.ZERO
var _spec: Dictionary = {}
## The reload's length in seconds (0 when the caller does not know it): bounds how far the gun turns between keys.
var _seconds := 0.0


## The style a row names, else the one its art implies; "generic" only for an art with nothing to say.
static func style_of(art: AwWeaponVisual) -> StringName:
	var named := StringName(str(art.reload.get("style", ""))) if art != null else &""
	if named in STYLES:
		return named
	if art == null or art.pose in [&"melee", &"thrown", &"fists"]:
		return &"generic"
	if art.magazine_part == &"cell":
		return &"cell"
	if art.magazine_part == &"ammo_box":
		return &"belt"
	if art.reload_keys == AwWeaponPose.RELOAD_KEYS_REVOLVER:
		return &"revolver"
	if art.magazine_loose and art.bolt_pull.length_squared() > 0.000001:
		return &"bolt"
	if art.magazine_loose and art.reload_keys == AwWeaponPose.RELOAD_KEYS_BREAK:
		return &"launcher"
	if art.magazine_loose:
		return &"tube"
	return &"pistol" if art.pose == &"pistol" else &"magazine"


## Where the hands go, from the grip and fore-end (30% and 62% along the gun, under the bore), in Aim space;
## [param overrides] are model-space points through [param to_aim].
static func anchors_for(grip: Vector3, fore: Vector3, muzzle: Vector3, well: Variant, overrides: Dictionary, to_aim: Transform3D) -> Dictionary:
	var axis := fore - grip
	var dir := axis.normalized() if axis.length() > 0.001 else Vector3.FORWARD
	var length := maxf(axis.length() / 0.32, 0.1)
	var up := (Vector3.UP - dir * dir.dot(Vector3.UP)).normalized()
	var right := dir.cross(up).normalized()
	var rear := grip - dir * 0.30 * length
	var rise := 0.07 * length
	var at := func(a: float) -> Vector3: return rear + dir * a * length
	var out := {
		&"grip": grip, &"fore": fore, &"muzzle": muzzle,
		&"well": well if well is Vector3 else (at.call(0.40) as Vector3) - up * 0.01 * length,
		&"port": (at.call(0.42) as Vector3) + up * rise + right * 0.025 * length,
		&"bolt": (at.call(0.34) as Vector3) + up * rise + right * 0.07 * length,
		# A pistol's slide is racked overhand from the support side: mid-slide, low and left of the bore, so the
		# support forearm stays left of the gun instead of reaching across it to the rifle bolt point on the right.
		&"slide": (at.call(0.40) as Vector3) + up * rise * 0.5 - right * 0.09 * length,
		&"cover": (at.call(0.40) as Vector3) + up * (rise + 0.045 * length),
		&"cylinder": (at.call(0.42) as Vector3) + up * rise * 0.7 - right * 0.03 * length,
		&"breech": (at.call(0.40) as Vector3) + up * rise,
		&"under": (at.call(0.50) as Vector3) - up * 0.01 * length,
		&"length": length, &"right": right, &"up": up, &"dir": dir,
	}
	out[&"below"] = (out[&"well"] as Vector3) + Vector3(0.0, -0.22, 0.08)
	out[&"rear"] = grip + dir * -0.05 * length + up * rise * 0.6
	out[&"pouch"] = fore + Vector3(-0.12, -0.34, 0.14)
	out[&"near"] = (out[&"well"] as Vector3) + Vector3(-0.07, -0.13, 0.07)
	# Where a fresh magazine is held up for a beat before it goes in: on the support side of the well, a little low and forward,
	# so it is drawn beside the receiver instead of behind the gun or inside the glove under it.
	out[&"show"] = (out[&"well"] as Vector3) + Vector3(-0.085, -0.06, -0.04)
	# Where a bolt gun's stripper clip stands while it is pressed in (its bottom round): over the port unless the row moves it
	# clear of a scope.
	out[&"clip"] = (out[&"port"] as Vector3) + Vector3(-0.01, 0.025, 0.0)
	for key: Variant in overrides:
		var v: Variant = overrides[key]
		if v is Array and (v as Array).size() == 3:
			out[StringName(str(key))] = to_aim * Vector3(float(v[0]), float(v[1]), float(v[2]))
		elif v is Vector3:
			out[StringName(str(key))] = to_aim * (v as Vector3)
	return out


## Builds the sequence for [param art] with [param left] of [param magazine] rounds in it. [param start_share] is the part
## of the reload before the first round arrives, for a reload by the round (the arsenal's own timing); 0 otherwise.
## [param seconds] is how long the reload runs: a short one (a shotgun's single shell) turns the gun less, never faster.
func compose(art: AwWeaponVisual, anchors: Dictionary, magazine: int, left: int, start_share: float = 0.0, seconds: float = 0.0) -> void:
	_seconds = maxf(seconds, 0.0)
	_spec = art.reload if art != null else {}
	_anchors = anchors
	_grip = anchors.get(&"grip", Vector3.ZERO)
	style = style_of(art)
	magazine = maxi(magazine, 1)
	left = clampi(left, 0, magazine)
	empty = left == 0
	var missing := maxi(magazine - left, 1)
	var spent := magazine - left
	var length: float = anchors.get(&"length", 0.5)
	# A row whose parts are built in metres like its gun (`prop_real`, the launchers' rounds) draws them at the gun
	# model's own scale, so the round fits the bore it was built for; the others guess from the hands' span.
	if _spec.get("prop_real", false) and anchors.has(&"model_scale"):
		prop_scale = float(anchors[&"model_scale"]) * float(_spec.get("prop_scale", 1.0))
	else:
		prop_scale = clampf(length / float(REAL_LENGTH.get(style, 0.8)), 0.3, 3.0) * float(_spec.get("prop_scale", 1.0))
	var part: StringName = PART.get(style, &"box_magazine")
	if art != null and art.magazine_part != &"":
		part = art.magazine_part
	part = StringName(str(_spec.get("part", part)))
	var eject := str(_spec.get("eject", "spent"))
	match style:
		&"magazine", &"pistol", &"cell":
			_magazine(part, style == &"pistol")
		&"revolver":
			ejected = {"none": 0, "all": magazine}.get(eject, spent)
			_revolver(ejected, missing)
		&"launcher":
			ejected = {"none": 0, "all": magazine}.get(eject, spent)
			loaded = magazine if eject == "all" else missing
			_launcher(ejected, loaded)
		&"rocket_muzzle":
			ejected = 0
			loaded = missing
			_rocket_muzzle(loaded)
		&"rear_tube":
			ejected = 0
			loaded = missing
			_rear_tube(loaded)
		&"cylinder":
			ejected = {"none": 0, "all": magazine}.get(eject, spent)
			loaded = magazine if eject == "all" else missing
			_cylinder(ejected, loaded)
		&"tube":
			loaded = missing
			_tube(loaded, start_share)
		&"bolt":
			ejected = 1 if empty else 0
			loaded = missing
			_bolt(maxi(1, ceili(float(missing) / float(maxi(1, int(_spec.get("clip", 5)))))), part)
		&"belt":
			_belt(left > 0)
		_:
			return
	_finish()


func _magazine(part: StringName, pistol: bool) -> void:
	var gun := &"lift" if pistol else &"tilt"
	# The old magazine leaves on its own when dropped (any reload under `drop_always`, else only an empty one), or goes to the pouch.
	dropped = empty or drop_always
	# How far the magazine rocks about its front lug on the way out and in (degrees, bottom forward); 0 for a straight well.
	var rock := Vector3(float(_spec.get("rock", 0.0)), 0.0, 0.0)
	_add(&"tilt", 0.09, gun, &"fore")
	_add(&"grab", 0.07, gun, &"well", Vector3(0.0, -0.03, 0.0))
	_add(&"mag_out", 0.11, gun, &"below")
	if dropped:
		# The hand lets go and flicks clear: the magazine falls from where the hand was.
		_add(&"drop", 0.06, gun, &"below", Vector3(0.0, -0.05, 0.06))
	_add(&"pouch", 0.12, gun, &"pouch")
	# The fresh one comes up beside the receiver and is held there a beat, broadside, before it is hooked in: raised straight under
	# the gun it was hidden by the receiver and the glove, and no first-person frame showed a magazine (rm14 smg D2, rifle D2).
	# Upright again from the show on, not from the rise: rolled back while still rising, the eased turn kinked (smg selftest 0.069).
	var back := &"lift" if pistol else &"present"
	_add(&"rise", 0.10, gun, &"show", Vector3(0.0, -0.04, 0.02))
	_add(&"show", 0.08, back, &"show")
	_add(&"mag_in", 0.09, back, &"well", Vector3(0.0, -0.035, 0.0))
	_add(&"seat", 0.05, back, &"well", Vector3(0.0, -0.025, 0.0))
	charged = style != &"cell" and (empty or charge_always)
	if charged:
		if pistol:
			_add(&"slide", 0.08, &"cant", &"slide", Vector3(0.0, 0.02, 0.0))
			_add(&"slide_back", 0.07, &"cant", &"slide", Vector3(0.0, 0.02, 0.07))
		else:
			_add(&"charge", 0.08, &"cant", &"fore", Vector3.ZERO, &"bolt")
			_add(&"charge_back", 0.07, &"cant", &"fore", Vector3.ZERO, &"bolt", Vector3(0.0, 0.0, 0.08))
		if not empty:
			# Working the action over a chambered round throws that round out of the port.
			_eject_cases(&"round", 1, &"slide_back" if pistol else &"charge_back", &"port")
			ejected = 1
	# Short: the rounds count up when the reload ends, so a long return read as hands at idle beside an empty count (rm15 smg D1).
	_add(&"return", 0.06, &"settle", &"fore")
	_add(&"rest", 0.03, &"rest", &"fore")
	var well: Vector3 = _anchors[&"well"]
	own_out = [_t0(&"mag_out"), _t1(&"seat")]
	# Out: rocked about its lug while the hand draws it down, then dropped from the hand or carried to the pouch.
	var old_track: Array = [[_t0(&"mag_out"), _t1(&"mag_out"), "from", well, 0, Vector3.ZERO, rock]]  # perf-lint: allow untyped_array key rows mix time, position and rotation
	if dropped:
		old_track.append([_t0(&"drop"), minf(_t0(&"drop") + 0.12, _mid(&"pouch")), "drop", Vector3.ZERO, 0, rock, rock])
	else:
		old_track.append([_t1(&"mag_out"), _mid(&"pouch"), "hand", Vector3.ZERO, 0, rock, rock])
	props.append({"part": part, "own": true, "segments": old_track})
	# In: fetched, raised nose first, hooked into the well and rocked home so it ends exactly where it sits. A thin magazine
	# seen from behind is only its back edge (the SMG's 5 cm read as a sliver in the hand, FC judge 2026-12-16): the row's
	# `show_turn` holds it turned in the hand and unwinds it by the time it meets the well.
	var st: Array = _spec.get("show_turn", [0.0, 0.0, 0.0])  # perf-lint: allow untyped_array key rows mix time, position and rotation
	var show := rock + Vector3(float(st[0]), float(st[1]), float(st[2]))
	props.append({"part": part, "own": true, "segments": [
		[_mid(&"pouch") + 0.02, _t1(&"rise"), "hand", Vector3.ZERO, 0, show, show],
		[_t0(&"show"), _t1(&"show"), "hand", Vector3.ZERO, 0, show, rock],
		[_t0(&"mag_in"), _t1(&"mag_in"), "into", well + Vector3(0.0, -0.012, 0.0), 0, rock, rock * 0.5],
		[_t0(&"seat"), _t1(&"seat"), "at", well, 0, rock * 0.5, Vector3.ZERO]]})


func _revolver(eject: int, missing: int) -> void:
	_add(&"open", 0.12, &"open", &"cylinder")
	_add(&"dump", 0.12, &"dump", &"cylinder", Vector3(0.0, 0.02, 0.0))
	var single := str(_spec.get("loader", "speedloader")) == "single"
	if single:
		loaded = missing
		for i in missing:
			_add(StringName("fetch_%d" % i), 0.30 / missing, &"open", &"near" if i > 0 else &"pouch")
			_add(StringName("load_%d" % i), 0.24 / missing, &"open", &"cylinder", Vector3(0.0, 0.02, 0.03))
	else:
		loaded = missing
		_add(&"fetch", 0.16, &"open", &"pouch")
		_add(&"load", 0.16, &"open", &"cylinder", Vector3(0.0, 0.03, 0.04))
		_add(&"twist", 0.06, &"open", &"cylinder", Vector3(0.0, 0.025, 0.035))
	_add(&"close", 0.10, &"cant", &"cylinder", Vector3(0.03, 0.0, 0.0))
	_add(&"return", 0.10, &"settle", &"fore")
	_add(&"rest", 0.05, &"rest", &"fore")
	_eject_cases(&"casing", eject, &"dump", &"cylinder")
	if single:
		for i in missing:
			props.append({"part": &"round", "segments": [[_mid(StringName("fetch_%d" % i)), _t1(StringName("load_%d" % i)), "hand", Vector3.ZERO, 0]]})
	else:
		# The loader leaves with the hand at the twist: dropped at the cylinder it read as a second cylinder beside the gun's own.
		props.append({"part": &"speedloader", "segments": [[_mid(&"fetch"), _t1(&"twist"), "hand", Vector3.ZERO, 0]]})


func _launcher(eject: int, count: int) -> void:
	_add(&"open", 0.10, &"break", &"breech")
	_add(&"eject", 0.08 + 0.02 * eject, &"break", &"breech", Vector3(0.0, 0.03, 0.03))
	for i in count:
		_add(StringName("fetch_%d" % i), 0.34 / count, &"break", &"pouch" if i == 0 else &"near")
		_add(StringName("load_%d" % i), 0.26 / count, &"break", &"breech", Vector3(0.0, 0.01, 0.02))
	_add(&"close", 0.10, &"cant", &"breech", Vector3(0.0, 0.05, 0.0))
	_add(&"return", 0.08, &"settle", &"fore")
	_add(&"rest", 0.04, &"rest", &"fore")
	_eject_cases(StringName(str(_spec.get("case", "grenade_case"))), eject, &"eject", &"breech")
	for i in count:
		props.append({"part": StringName(str(_spec.get("round", "grenade"))), "segments": [[_mid(StringName("fetch_%d" % i)), _t1(StringName("load_%d" % i)), "hand", Vector3.ZERO, 0]]})


## A rocket launcher loaded from the muzzle: the gun comes level and back to the shoulder, the support hand takes a round from the
## pouch by its warhead, carries it past the muzzle on the support side, lines the booster up with the bore and pushes it in; the
## warhead points away from the shooter all the way, and the last pose is the loaded round's own. The round shows only once the
## hand is at the pouch (low, off screen): shown from mid-fetch it popped in full size beside the grip.
## The seat ends at 0.92 of the reload, next to the moment the arsenal counts the round in: ended at 0.84 the round was home a
## second before the HUD's count moved (real-match judge rm13, launcher D1).
func _rocket_muzzle(count: int) -> void:
	var clear := Vector3(0.0, 0.0, -ROCKET_HOLD * prop_scale - 0.03)
	var home := Vector3(0.0, 0.0, (ROCKET_INSET - ROCKET_HOLD) * prop_scale)
	var hold := -CARRY + Vector3(0.0, 0.0, ROCKET_HOLD * prop_scale)
	var out := Vector3(-90.0, 0.0, 0.0)
	_add(&"level", 0.08, &"level", &"fore")
	for i in count:
		_add(StringName("fetch_%d" % i), 0.24 / count, &"level", &"pouch" if i == 0 else &"near")  # perf-lint: allow all once per reload compose
		_add(StringName("present_%d" % i), 0.12 / count, &"level", &"muzzle", clear + Vector3(-0.10, -0.03, 0.02))  # perf-lint: allow all once per reload compose
		_add(StringName("align_%d" % i), 0.05 / count, &"level", &"muzzle", clear)  # perf-lint: allow all once per reload compose
		_add(StringName("bore_%d" % i), 0.03 / count, &"level", &"muzzle", clear)  # perf-lint: allow all once per reload compose
		_add(StringName("load_%d" % i), 0.22 / count, &"level", &"muzzle", home + Vector3(0.0, 0.0, -0.04))  # perf-lint: allow all once per reload compose
	_add(&"seat", 0.18, &"level", &"muzzle", home)  # perf-lint: allow all once per reload compose
	_add(&"return", 0.06, &"settle", &"fore")
	_add(&"rest", 0.02, &"rest", &"fore")
	for i in count:
		var until := _t1(&"seat") if i == count - 1 else _t1(StringName("load_%d" % i))  # perf-lint: allow all once per reload compose
		props.append({"part": StringName(str(_spec.get("round", "rocket"))), "segments": [[_t1(StringName("fetch_%d" % i)), until, "hand", hold, 0, out, out]]})  # perf-lint: allow all once per reload compose


## A cluster of tubes loaded at the back: the gun turns about the grip so its rear faces the support hand, the hand takes a round from
## the pouch, carries it warhead first to the rear of a tube and pushes it in; the bores stay level (never aimed at the sky).
func _rear_tube(count: int) -> void:
	var span := 0.45 * prop_scale
	_add(&"turn", 0.10, &"rear", &"fore")
	for i in count:
		_add(StringName("fetch_%d" % i), 0.26 / count, &"rear", &"pouch" if i == 0 else &"near")  # perf-lint: allow all once per reload compose
		_add(StringName("present_%d" % i), 0.18 / count, &"rear", &"rear", Vector3(0.0, 0.0, span * 0.5 + 0.06))  # perf-lint: allow all once per reload compose
		_add(StringName("load_%d" % i), 0.22 / count, &"rear", &"rear", Vector3(0.0, 0.0, 0.10))  # perf-lint: allow all once per reload compose
	_add(&"seat", 0.08, &"rear", &"rear", Vector3(0.0, 0.0, 0.06))  # perf-lint: allow all once per reload compose
	_add(&"return", 0.10, &"settle", &"fore")
	_add(&"rest", 0.04, &"rest", &"fore")
	for i in count:
		props.append({"part": StringName(str(_spec.get("round", "rocket"))), "segments": [[_mid(StringName("fetch_%d" % i)), _t1(StringName("seat")) if i == count - 1 else _t1(StringName("load_%d" % i)), "hand", Vector3.ZERO, 0, Vector3(-90.0, 0.0, 0.0), Vector3(-90.0, 0.0, 0.0)]]})  # perf-lint: allow all once per reload compose


## A drum launcher: the gun stays level, the cylinder swings out, the spent cases drop, each grenade is fetched and pushed
## into its chamber by hand, the cylinder swings shut.
func _cylinder(eject: int, count: int) -> void:
	_add(&"open", 0.12, &"swing", &"cylinder")
	_add(&"eject", 0.10 + 0.02 * eject, &"swing", &"cylinder", Vector3(0.0, 0.02, 0.0))
	for i in count:
		_add(StringName("fetch_%d" % i), 0.30 / count, &"swing", &"pouch" if i == 0 else &"near")  # perf-lint: allow all once per reload compose
		_add(StringName("load_%d" % i), 0.22 / count, &"swing", &"cylinder", Vector3(0.0, 0.015, 0.02))  # perf-lint: allow all once per reload compose
	_add(&"close", 0.10, &"cant", &"cylinder", Vector3(0.03, 0.0, 0.0))
	_add(&"return", 0.08, &"settle", &"fore")
	_add(&"rest", 0.04, &"rest", &"fore")
	_eject_cases(StringName(str(_spec.get("case", "grenade_case"))), eject, &"eject", &"cylinder")  # perf-lint: allow all once per reload compose
	for i in count:
		props.append({"part": StringName(str(_spec.get("round", "grenade"))), "segments": [[_mid(StringName("fetch_%d" % i)), _t1(StringName("load_%d" % i)), "hand", Vector3.ZERO, 0]]})  # perf-lint: allow all once per reload compose


func _tube(count: int, start_share: float) -> void:
	if start_share > 0.0:
		_tube_timed(count, start_share)
		return
	var per := 0.6 / float(count)
	_add(&"roll", 0.14, &"roll", &"under", Vector3(0.0, -0.04, 0.02))
	for i in count:
		var share := per * (0.55 if empty and i == count - 1 else 1.0)
		_add(StringName("fetch_%d" % i), share * 0.5, &"roll", &"pouch" if i == 0 else &"near")
		_add(StringName("push_%d" % i), share * 0.5, &"roll", &"under", Vector3(0.0, -0.01, -0.03))
	if empty:
		_add(&"pump_back", per * 0.2, &"cant", &"fore", Vector3(0.0, 0.0, 0.10))
		_add(&"pump", per * 0.15, &"cant", &"fore")
		_add(&"rest", per * 0.1, &"rest", &"fore")
	else:
		_add(&"rest", 0.001, &"rest", &"fore")
	_tube_props(count)


## A tube reload timed by the arsenal ([param start_share] is where its first round lands): the rounds land in step
## with it, and the gun comes home over a tail inside the reload, since the reload ending ends the motion.
func _tube_timed(count: int, start_share: float) -> void:
	start_share = clampf(start_share, 0.0, 1.0)
	var round_share := (1.0 - start_share) / float(count - 1) if count > 1 else 0.0
	# Long enough to roll the gun back over a few frames, short of a round time.
	var tail := 0.35 if count == 1 else clampf(0.6 * round_share, 0.06, 0.3)
	var squeeze := 1.0 - tail
	var first := start_share * squeeze
	# The first round lands early (a shotgun's by half a second): the roll is a small turn, the hand's two long runs get the time,
	# or it crosses the pouch to the tube in three frames.
	_add(&"roll", first * 0.25, &"roll", &"under", Vector3(0.0, -0.04, 0.02))
	_add(&"fetch_0", first * 0.4, &"roll", &"pouch")
	_add(&"push_0", first * 0.35, &"roll", &"under", Vector3(0.0, -0.01, -0.03))
	for i in range(1, count):
		_add(StringName("fetch_%d" % i), round_share * squeeze * 0.5, &"roll", &"near")
		_add(StringName("push_%d" % i), round_share * squeeze * 0.5, &"roll", &"under", Vector3(0.0, -0.01, -0.03))
	if empty:
		_add(&"pump_back", tail * 0.3, &"cant", &"fore", Vector3(0.0, 0.0, 0.10))
		_add(&"pump", tail * 0.25, &"cant", &"fore")
		_add(&"rest", tail * 0.45, &"rest", &"fore")
	else:
		_add(&"return", tail * 0.6, &"settle", &"fore")
		_add(&"rest", tail * 0.4, &"rest", &"fore")
	_tube_props(count)


func _tube_props(count: int) -> void:
	for i in count:
		props.append({"part": StringName(str(_spec.get("round", "shell"))), "segments": [[_mid(StringName("fetch_%d" % i)), _t1(StringName("push_%d" % i)), "hand", Vector3.ZERO, 0]]})


## [param part] is what the hand carries in (the row's `part`): a stripper [code]clip[/code] stood in the guides over the port
## and stripped down, or a single round ([code]cartridge[/code], [code]round[/code]) laid into the open port and thumbed down.
func _bolt(clips: int, part: StringName = &"clip") -> void:
	var single := part != &"clip"
	var at: StringName = &"port" if single else &"clip"
	var set_at := Vector3(0.0, 0.014, 0.0) if single else Vector3.ZERO
	var seat_at := Vector3(0.0, 0.006, 0.0) if single else Vector3.ZERO
	var press_at := Vector3(0.0, -0.010, 0.0) if single else Vector3(0.0, -0.025, 0.0)
	_add(&"lift", 0.08, &"port", &"fore", Vector3.ZERO, &"bolt")
	_add(&"bolt_up", 0.06, &"port", &"fore", Vector3.ZERO, &"bolt", Vector3(0.0, 0.03, 0.0))
	_add(&"bolt_back", 0.08, &"port", &"fore", Vector3.ZERO, &"bolt", Vector3(0.0, 0.03, 0.09))
	for c in clips:
		# The first round comes from the pouch and the hand rises to the loops beside the receiver; the next ones come
		# from those loops, a short reach, so five single rounds never whip the hand a hand's length a frame.
		if c == 0:
			_add(&"fetch_0", 0.08 + 0.16 / clips, &"port", &"pouch", Vector3.ZERO, &"bolt", Vector3(0.0, 0.03, 0.09))
			_add(&"rise_0", 0.06, &"port", &"port", LOOPS, &"bolt", Vector3(0.0, 0.03, 0.09))
		else:
			_add(StringName("fetch_%d" % c), 0.16 / clips, &"port", &"port", LOOPS, &"bolt", Vector3(0.0, 0.03, 0.09))
		# The hand comes up the support side of the receiver before it turns in over the port, so the round travels round
		# the gun (and under a scope) instead of jumping from below the stock to above the sight in one key.
		_add(StringName("side_%d" % c), 0.10 / clips, &"port", &"port", Vector3(-0.08, -0.02, 0.02), &"bolt", Vector3(0.0, 0.03, 0.09))
		# The hand sets the clip in its guides (or the round in the port), holds it there a beat, then the thumb presses
		# the rounds down into the magazine.
		_add(StringName("clip_%d" % c), 0.10 / clips, &"port", at, set_at - CARRY, &"bolt", Vector3(0.0, 0.03, 0.09))
		_add(StringName("seat_%d" % c), 0.05 / clips, &"port", at, seat_at - CARRY, &"bolt", Vector3(0.0, 0.03, 0.09))
		_add(StringName("press_%d" % c), 0.10 / clips, &"port", at, press_at - CARRY, &"bolt", Vector3(0.0, 0.03, 0.09))
	_add(&"bolt_fwd", 0.08, &"port", &"fore", Vector3.ZERO, &"bolt", Vector3(0.0, 0.03, 0.0))
	_add(&"bolt_down", 0.05, &"port", &"fore", Vector3.ZERO, &"bolt")
	_add(&"return", 0.06, &"settle", &"fore")
	_add(&"rest", 0.05, &"rest", &"fore")
	_eject_cases(&"casing", ejected, &"bolt_back", &"port")
	for c in clips:
		props.append({"part": part, "segments": [[_mid(StringName("fetch_%d" % c)), _t1(StringName("press_%d" % c)), "hand", Vector3.ZERO, 0]]})


func _belt(stub: bool) -> void:
	_add(&"lift", 0.07, &"heavy", &"cover")
	_add(&"cover_open", 0.07, &"heavy", &"cover", Vector3(0.0, 0.09, -0.02))
	_add(&"box_grab", 0.06, &"heavy", &"well", Vector3(0.0, -0.02, 0.0))
	_add(&"box_out", 0.09, &"heavy", &"below")
	_add(&"fetch", 0.13, &"heavy", &"pouch")
	_add(&"box_in", 0.11, &"heavy", &"well", Vector3(0.0, -0.03, 0.0))
	_add(&"belt_lay", 0.10, &"heavy", &"cover", Vector3(0.0, 0.02, 0.0))
	_add(&"cover_close", 0.08, &"heavy", &"cover", Vector3(0.0, 0.10, -0.02))
	_add(&"slap", 0.05, &"heavy", &"cover")
	if empty:
		# The left hand takes the gun back before the right one lets go of the grip: a gun this heavy is never held by neither.
		_add(&"hold", 0.05, &"cant", &"fore")
		_add(&"charge", 0.07, &"cant", &"fore", Vector3.ZERO, &"bolt")
		_add(&"charge_back", 0.06, &"cant", &"fore", Vector3.ZERO, &"bolt", Vector3(0.0, 0.0, 0.09))
	_add(&"return", 0.08, &"settle", &"fore")
	_add(&"rest", 0.05, &"rest", &"fore")
	own_out = [_t0(&"box_out"), _t1(&"box_in")]
	props.append({"part": &"ammo_box", "own": true, "segments": [[_t0(&"box_out"), _t1(&"box_out") + 0.06, "fall", _anchors[&"well"], 0]]})
	props.append({"part": &"ammo_box", "own": true, "segments": [[_mid(&"fetch"), _t1(&"box_in"), "hand", Vector3.ZERO, 0]]})
	props.append({"part": &"belt", "segments": [[_t1(&"box_in"), _t1(&"belt_lay"), "hand", Vector3.ZERO, 0], [_t1(&"belt_lay"), _t1(&"slap"), "at", _anchors[&"cover"], 0]]})
	if stub:
		props.append({"part": &"belt", "segments": [[_t1(&"cover_open"), _t1(&"cover_open") + 0.08, "fall", _anchors[&"cover"], 0]]})


## [param count] cases thrown from [param from] through phase [param phase], each a little after the last.
func _eject_cases(part: StringName, count: int, phase: StringName, from: StringName) -> void:
	var t0 := _t0(phase)
	var span := maxf(_t1(phase) - t0, 0.02)
	for i in count:
		var start := t0 + span * 0.6 * float(i) / float(maxi(count, 1))
		props.append({"part": part, "segments": [[start, minf(start + 0.10, 1.0), "eject", _anchors.get(from, _grip), i]]})


func _add(name: StringName, weight: float, gun: StringName, left_at: StringName, left_off := Vector3.ZERO, right_at: StringName = &"grip", right_off := Vector3.ZERO) -> void:
	var w := float((_spec.get("weights", {}) as Dictionary).get(String(name), weight))
	var hands: Dictionary = (_spec.get("hands", {}) as Dictionary).get(String(name), {})
	var left := _point(hands.get("left", null), left_at, left_off)
	var right := _point(hands.get("right", null), right_at, right_off) - _grip
	phases.append({"name": name, "w": maxf(w, 0.0), "gun": gun, "left": left, "right": right})


func _point(row: Variant, anchor: StringName, offset: Vector3) -> Vector3:
	if row is Array and (row as Array).size() == 2 and row[1] is Array and (row[1] as Array).size() == 3:
		anchor = StringName(str(row[0]))
		offset = Vector3(float(row[1][0]), float(row[1][1]), float(row[1][2]))
	return (_anchors.get(anchor, _anchors.get(&"fore", Vector3.ZERO)) as Vector3) + offset


## Weights to times, then the keys. Props were written against the cumulative weights, so they are rescaled too.
func _finish() -> void:
	var total := 0.0
	for p: Dictionary in phases:
		total += float(p.w)
	total = maxf(total, 0.0001)
	var t := 0.0
	var fore: Vector3 = _anchors.get(&"fore", Vector3.ZERO)
	left_keys = [[0.0, fore, Vector3.ZERO]]
	right_keys = [[0.0, Vector3.ZERO, Vector3.ZERO]]
	gun_keys = [[0.0, Vector3.ZERO, Vector3.ZERO]]
	for p: Dictionary in phases:
		p.t0 = t / total
		t += float(p.w)
		p.t1 = t / total
		if p.t1 - float(left_keys.back()[0]) < 0.004:
			continue
		var g: Array = GUN.get(p.gun, GUN[&"rest"])
		var gs := float(_spec.get("gun_scale", 1.0))
		left_keys.append([p.t1, p.left, Vector3.ZERO])
		right_keys.append([p.t1, p.right, Vector3.ZERO])
		gun_keys.append([p.t1, (g[0] as Vector3) * gs, (g[1] as Vector3) * gs])
	if float(left_keys.back()[0]) < 1.0:
		left_keys.append([1.0, fore, Vector3.ZERO])
		right_keys.append([1.0, Vector3.ZERO, Vector3.ZERO])
		gun_keys.append([1.0, Vector3.ZERO, Vector3.ZERO])
	_drop_held_keys()
	_bound_turns()
	for prop: Dictionary in props:
		for s: Array in prop.segments:
			s[0] = clampf(float(s[0]) / total, 0.0, 1.0)
			s[1] = clampf(float(s[1]) / total, 0.0, 1.0)
	if own_out.size() == 2:
		own_out = [float(own_out[0]) / total, float(own_out[1]) / total]


## A run of phases that hold one gun pose writes one key per phase, and the curve through those equal keys slows to nothing at each
## (the smg's gun eased up, dipped and sped again around 0.3 s). Only the first and last key of a run are kept: the gun arrives, stays,
## and leaves, and the phases' own times (rounds, props, hands) are untouched, being in their own key lists.
func _drop_held_keys() -> void:
	for i in range(gun_keys.size() - 2, 0, -1):
		var k: Array = gun_keys[i]  # perf-lint: allow untyped_array key rows mix time, position and rotation
		var before: Array = gun_keys[i - 1]  # perf-lint: allow untyped_array key rows mix time, position and rotation
		var after: Array = gun_keys[i + 1]  # perf-lint: allow untyped_array key rows mix time, position and rotation
		if k[1] == before[1] and k[2] == before[2] and k[1] == after[1] and k[2] == after[2]:
			gun_keys.remove_at(i)


## With the reload's length known, a key the gun cannot reach at [constant TURN_RATE] is drawn back toward the key
## before it (position with it), so a short reload tips the gun less instead of snapping it; the keys keep their times,
## so rounds and props stay in step. The last key (home) never moves, so a pass back pulls the keys before it in.
func _bound_turns() -> void:
	if _seconds <= 0.0 or gun_keys.size() < 3:
		return
	for i in range(1, gun_keys.size() - 1):
		_reach(gun_keys[i - 1], gun_keys[i])
	for i in range(gun_keys.size() - 2, 0, -1):
		_reach(gun_keys[i + 1], gun_keys[i])


## Draws key [param to] toward key [param from] until the turn between them fits the time between them.
func _reach(from: Array, to: Array) -> void:  # perf-lint: allow untyped_array key rows mix time, position and rotation
	var dt := absf(float(to[0]) - float(from[0])) * _seconds
	var allowed := TURN_RATE * dt
	var turn := _turn(from[2], to[2])
	if turn <= allowed or turn <= 0.0:
		return
	var k := allowed / turn
	to[1] = (from[1] as Vector3).lerp(to[1], k)
	to[2] = (from[2] as Vector3).lerp(to[2], k)


## Degrees between two gun rotations written as Euler degrees.
static func _turn(a: Vector3, b: Vector3) -> float:
	var qa := Basis.from_euler(a * (PI / 180.0)).get_rotation_quaternion()
	var qb := Basis.from_euler(b * (PI / 180.0)).get_rotation_quaternion()
	return rad_to_deg(qa.angle_to(qb))


func _phase(name: StringName) -> Dictionary:
	for p: Dictionary in phases:
		if p.name == name:
			return p
	return {}


## Phase times in cumulative weight, before _finish turns them into fractions.
func _t0(name: StringName) -> float:
	var t := 0.0
	for p: Dictionary in phases:
		if p.name == name:
			return t
		t += float(p.w)
	return t


func _t1(name: StringName) -> float:
	return _t0(name) + float(_phase(name).get("w", 0.0))


## Where in the reload the gun holds its new round, for a gun that shows it loaded (`rocket_muzzle`): the end of `seat`,
## else the end of the reload.
func loaded_from() -> float:
	return _t1(&"seat") if not _phase(&"seat").is_empty() else 1.0


func _mid(name: StringName) -> float:
	return (_t0(name) + _t1(name)) * 0.5


## The support hand at [param f], in Aim space.
func left_hand(f: float) -> Vector3:
	return AwWeaponPose.sample_field(left_keys, f, 1)


## Whether the support hand has a magazine closed in it at [param f]: a magazine-fed reload ([code]magazine[/code], [code]pistol[/code],
## [code]cell[/code]) from the pull to the seat, old one out to the pouch and fresh one up and in. Fingers set on the fore-end's
## pose while it reached for the well showed a fist closed on air (FC judge B9, smg and rifle FP reload).
const MAGAZINE_HOLDS: Array[StringName] = [&"mag_out", &"pouch", &"rise", &"show", &"mag_in", &"seat"]

func holds_magazine(f: float) -> bool:
	if style != &"magazine" and style != &"pistol" and style != &"cell":
		return false
	return phase_at(f) in MAGAZINE_HOLDS


## The firing hand's offset from its grip at [param f].
func right_offset(f: float) -> Vector3:
	return AwWeaponPose.sample_field(right_keys, f, 1)


## The phase playing at [param f], or an empty name outside the reload.
func phase_at(f: float) -> StringName:
	for p: Dictionary in phases:
		if f >= float(p.t0) and f < float(p.t1):
			return p.name
	return &""


## Every prop at [param f]: [{part, index, shown, at (Aim space), turn (degrees)}], one entry per track.
func props_at(f: float) -> Array:
	var out: Array = []
	var right: Vector3 = _anchors.get(&"right", Vector3.RIGHT)
	for k in props.size():
		var prop: Dictionary = props[k]
		var entry := {"part": prop.part, "own": prop.get("own", false), "index": k, "shown": false, "at": Vector3.ZERO, "turn": Vector3.ZERO}
		for s: Array in prop.segments:
			var t0 := float(s[0])
			var t1 := float(s[1])
			if f < t0 or f >= t1 or t1 <= t0:
				continue
			var u := (f - t0) / (t1 - t0)
			var a: Vector3 = s[3]
			entry.shown = true
			var eased := u * u * (3.0 - 2.0 * u)
			match str(s[2]):
				"hand":
					# `a` is where the part sits in the palm (zero = on the hand's origin): a long round is carried by its tail.
					entry.at = left_hand(f) + CARRY + a
				"rhand":
					entry.at = _grip + right_offset(f) + CARRY
				"at":
					entry.at = a
				"from":
					# Rides in the hand from the first frame: the gap between `a` and the hand at t0 closes as the hand draws it out.
					# A lerp from `a` toward the moving hand left the magazine hanging 0.1 m below the glove mid-draw (footage-1217
					# floating magazines; headless_viewarms marksman, 0.096 m at worst).
					entry.at = left_hand(f) + CARRY + (a - left_hand(t0) - CARRY) * (1.0 - eased)
				"into":
					entry.at = (left_hand(f) + CARRY).lerp(a, eased)
				"fall":
					entry.at = a + Vector3(0.0, -0.45 * u * u - 0.03 * u, 0.03 * u)
					entry.turn = Vector3(-40.0 * u, 0.0, 12.0 * u)
				"drop":
					entry.at = left_hand(t0) + CARRY + Vector3(0.0, -0.55 * u * u - 0.04 * u, 0.05 * u)
					entry.turn = Vector3(-55.0 * u * u, 8.0 * u, 18.0 * u)
				"eject":
					var i := int(s[4])
					var spread := float(i % 3 - 1) * 0.015
					entry.at = a + right * (0.10 * u + spread) + Vector3(0.0, 0.07 * u - 0.40 * u * u, 0.02 * u + spread)
					entry.turn = Vector3(0.0, 300.0 * u, 540.0 * u + 37.0 * i)
			if s.size() >= 7:
				entry.turn += (s[5] as Vector3).lerp(s[6] as Vector3, eased)
			break
		out.append(entry)
	return out


## True while the gun's own magazine is out of it.
func own_magazine_out(f: float) -> bool:
	return own_out.size() == 2 and f >= float(own_out[0]) and f < float(own_out[1])


## How far back the charging handle (or slide) is at [param f], 0 at rest to 1 fully back:
## drawn back through `charge_back` (`slide_back` on a pistol), released to slam home in
## the first quarter of the phase after it. 0 throughout when the reload does not charge.
func bolt_back(f: float) -> float:
	for i in phases.size():
		var p: Dictionary = phases[i]
		if p.name != &"charge_back" and p.name != &"slide_back":
			continue
		var t0 := float(p.get("t0", 0.0))
		var t1 := float(p.get("t1", 0.0))
		if f >= t0 and f < t1:
			return smoothstep(t0, t1, f)
		if f >= t1 and i + 1 < phases.size():
			var next: Dictionary = phases[i + 1]
			var release := t1 + (float(next.get("t1", t1)) - t1) * 0.25
			if f < release:
				return 1.0 - smoothstep(t1, maxf(release, t1 + 0.0001), f)
	return 0.0


## How far the firing hand is from its grip to a bolt-action's handle at [param f]: on it from the lift to the turn down, home by
## the end of `return`; 0 for any other style.
func handle_reach(f: float) -> float:
	if style != &"bolt":
		return 0.0
	return smoothstep(0.0, _span(&"bolt_up").x, f) * (1.0 - smoothstep(_span(&"bolt_down").y, _span(&"return").y, f))


## A bolt-action's handle at [param f] as (lift, back), each 0 to 1: turned up through `bolt_up`, drawn back through
## `bolt_back`, held open while the rounds go in, run home through `bolt_fwd` and turned down through `bolt_down`.
## (-1, [method bolt_back]) for any other style, so the caller's own lift rule applies.
func bolt_stroke(f: float) -> Vector2:
	if style != &"bolt":
		return Vector2(-1.0, bolt_back(f))
	var up := _span(&"bolt_up")
	var back := _span(&"bolt_back")
	var fwd := _span(&"bolt_fwd")
	var down := _span(&"bolt_down")
	if up.x < 0.0 or back.x < 0.0 or fwd.x < 0.0 or down.x < 0.0 or f < up.x or f >= down.y:
		return Vector2.ZERO
	if f < up.y:
		return Vector2(smoothstep(up.x, up.y, f), 0.0)
	if f < back.y:
		return Vector2(1.0, smoothstep(back.x, back.y, f))
	if f < fwd.x:
		return Vector2.ONE
	if f < fwd.y:
		return Vector2(1.0, 1.0 - smoothstep(fwd.x, fwd.y, f))
	return Vector2(1.0 - smoothstep(down.x, down.y, f), 0.0)


## The (t0, t1) of the phase named [param phase_name], (-1, -1) when the sequence has none.
func _span(phase_name: StringName) -> Vector2:
	for p: Dictionary in phases:
		if p.name == phase_name:
			return Vector2(float(p.get("t0", 0.0)), float(p.get("t1", 0.0)))
	return Vector2(-1.0, -1.0)


func describe() -> Dictionary:
	var names: Array = []
	for p: Dictionary in phases:
		names.append(String(p.name))
	return {"style": style, "empty": empty, "dropped": dropped, "charged": charged, "ejected": ejected, "loaded": loaded, "phases": names, "props": props.size()}
