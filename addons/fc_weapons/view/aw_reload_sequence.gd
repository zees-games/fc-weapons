extends "aw_reload_native.gd"

## A reload as phases from an art's `reload` row and rounds left: hand targets, gun turn and what is in sight, 0 to 1, in Aim space.
## Row keys: `style`, `eject`, `part`, `round`, `case`, `clip`, `loader`, `weights`, `hands`, `anchors`, `prop_scale`, `prop_real`, `gun_scale`, `cover` (the lid a belt gun lifts, aw_feed_cover.gd), `show_turn` ([x, y, z] degrees: turns the shown magazine so a thin one is seen broadside).
## Preloaded by path (no class_name), like aw_reload_parts.gd.

const ReloadParts := preload("aw_reload_parts.gd")

const STYLES: Array[StringName] = [&"magazine", &"pistol", &"revolver", &"tube", &"bolt", &"belt", &"launcher", &"rocket_muzzle", &"rear_tube", &"cylinder", &"cell", &"generic"]

## Gun offsets per pose, [position, rotation degrees], turned about the grip as AwWeaponPose's reload keys are.
const GUN := {
	&"rest": [Vector3.ZERO, Vector3.ZERO],
	&"tilt": [Vector3(-0.07, 0.055, 0.015), Vector3(12.0, 14.0, -42.0)],
	&"lift": [Vector3(-0.065, 0.08, 0.0), Vector3(32.0, 18.0, -22.0)],
	# A magazine gun comes back toward upright while the fresh magazine is shown and hooked in (the full tilt reads rolled for
	# half the reload), about the tilt's place so the glove still reaches. At 20 degrees or nearer the drum shotgun's magazine
	# is held under 60% of the show; rolled back past 26 the eased turn kinks over 0.05 degrees a frame (smg selftest).
	&"present": [Vector3(-0.07, 0.055, 0.015), Vector3(12.0, 14.0, -30.0)],
	&"cant": [Vector3(-0.03, 0.025, 0.0), Vector3(4.0, 10.0, -16.0)],
	&"open": [Vector3(-0.075, 0.085, 0.0), Vector3(30.0, 20.0, -48.0)],
	&"dump": [Vector3(-0.05, 0.10, 0.02), Vector3(62.0, 12.0, -26.0)],
	&"roll": [Vector3(-0.08, 0.07, 0.015), Vector3(14.0, 15.0, -62.0)],
	&"port": [Vector3(-0.10, 0.095, 0.05), Vector3(10.0, 21.0, -6.0)],
	&"heavy": [Vector3(-0.10, 0.09, 0.03), Vector3(11.0, 16.0, -32.0)],
	# A long top-fed gun whose cover already stands near the middle of the view: raised as "heavy" raises it, the arm that
	# reaches the cover crosses the whole lower right of the screen. A row asks for it with "held".
	&"belt_low": [Vector3(-0.06, 0.0, 0.01), Vector3(11.0, 16.0, -24.0)],
	## Level, drawn back so the muzzle is within an arm's length, and swung toward the middle of the view: a rocket goes in at the
	## muzzle, never with the tube aimed at the sky. Raised as it comes back: without the lift the support hand works below the frame.
	&"level": [Vector3(-0.05, 0.12, 0.28), Vector3(6.0, 18.0, -8.0)],
	# A drum launcher stays level while its cylinder swings out (break-open pitches muzzle down, magazine gun up).
	# A multi-tube launcher eases about its grip so its rear meets the support hand, bores level (30 degrees of sideways swing at
	# most: headless_viewarms), and is held out, because a rocket lined up behind the tubes would else be in the eye.
	&"rear": [Vector3(-0.03, 0.04, -0.12), Vector3(0.0, -16.0, -8.0)],
	&"swing": [Vector3(-0.02, 0.07, -0.02), Vector3(-4.0, -55.0, -20.0)],
	&"break": [Vector3(-0.09, 0.09, 0.02), Vector3(-26.0, 28.0, -18.0)],
	&"settle": [Vector3(0.0, -0.004, 0.02), Vector3(-2.0, 2.0, 0.0)],
}

## A muzzle-loaded rocket, metres up its own length from the nozzle: where the support hand holds it (round the neck,
## behind the warhead), and how much of it (the booster) is inside the tube once it is home.
const ROCKET_HOLD := 0.21
const ROCKET_INSET := 0.22
## Where a bolt gun's single rounds are taken from after the first: loops on the support side, just below and behind the port.
const LOOPS := Vector3(-0.10, -0.08, 0.06)
## Gun length per style the parts are sized for; a model drawn at another size scales them with it.
const REAL_LENGTH := {&"pistol": 0.22, &"revolver": 0.28, &"magazine": 0.85, &"cell": 0.8, &"tube": 1.0, &"bolt": 1.1, &"belt": 1.1, &"launcher": 0.75, &"rocket_muzzle": 0.9, &"rear_tube": 0.87, &"cylinder": 0.75}
## Which part each style reloads with.
const PART := {&"magazine": &"box_magazine", &"pistol": &"box_magazine", &"cell": &"cell", &"belt": &"ammo_box", &"tube": &"shell", &"launcher": &"grenade", &"rocket_muzzle": &"rocket", &"rear_tube": &"rocket", &"cylinder": &"grenade", &"bolt": &"clip", &"revolver": &"speedloader"}
## Which part each style reloads with.

var empty := false
var ejected := 0
var loaded := 0
var prop_scale := 1.0
## Set before [method compose]: drop the old magazine on every reload (else only an empty one, a full one going to the pouch).
var drop_always := true
## Set before [method compose]: work the charging handle or slide on every reload (default: only after the last round).
var charge_always := false
## Set before [method compose]: the old magazine already left the gun by itself, so the reload only brings the fresh one.
var mag_gone := false
## Set before [method compose]: the bolt stands open and runs home once the magazine is seated; no hand works it.
var held_open := false
## What the composed magazine reload does: the old magazine dropped, the action worked.
var dropped := false
var charged := false

## The reload's length in seconds (0 when the caller does not know it): bounds how far the gun turns between keys.
var _seconds := 0.0
var _loaded_from := 1.0


## The style a row names, else the one its art implies; "generic" only for an art with nothing to say.
static func style_of(art: AwWeaponVisual) -> StringName:
	return GSSimRigHooks.reload_style(art, false)


## Where the hands go, from the grip and fore-end (30% and 62% along the gun, under the bore), in Aim space;
## [param overrides] are model-space points through [param to_aim].
static func anchors_for(grip: Vector3, fore: Vector3, muzzle: Vector3, well: Variant, overrides: Dictionary, to_aim: Transform3D) -> Dictionary:
	return GSSimRigHooks.reload_anchors(grip, fore, muzzle, well, overrides, to_aim, false)


## Builds the sequence for [param art] with [param left] of [param magazine] rounds in it. [param start_share] is the part
## of the reload before the first round arrives, for a reload by the round (the arsenal's own timing); 0 otherwise.
## [param seconds] is how long the reload runs: a short one (a shotgun's single shell) turns the gun less, never faster.
func compose(art: AwWeaponVisual, anchors: Dictionary, magazine: int, left: int, start_share: float = 0.0, seconds: float = 0.0) -> void:
	GSSimRigHooks.reload_compose(self, art, anchors, magazine, left, start_share, seconds, false)


func _magazine(part: StringName, pistol: bool) -> void:
	GSSimRigHooks.reload_magazine(self, part, pistol, false)


func _revolver(eject: int, missing: int) -> void:
	GSSimRigHooks.reload_revolver(self, eject, missing, false)


func _launcher(eject: int, count: int) -> void:
	GSSimRigHooks.reload_launcher(self, eject, count, false)


## A muzzle-loaded rocket: gun level at the shoulder, the support hand carries a round from the pouch tail first and pushes it in.
## It shows only once the hand is at the pouch (off screen), else it pops in beside the grip. The seat ends at 0.92, near when the
## arsenal counts the round, so the HUD count does not lag a second behind the round going home.
func _rocket_muzzle(count: int) -> void:
	GSSimRigHooks.reload_rocket(self, count)


func _tube(count: int, start_share: float) -> void:
	GSSimRigHooks.reload_tube(self, count, start_share, false)


## [param part] is what the hand carries in (the row's `part`): a stripper [code]clip[/code] stood in the guides over the port
## and stripped down, or a single round ([code]cartridge[/code], [code]round[/code]) laid into the open port and thumbed down.
func _bolt(clips: int, part: StringName = &"clip") -> void:
	GSSimRigHooks.reload_bolt(self, clips, part, false)


func _belt(stub: bool) -> void:
	GSSimRigHooks.reload_belt(self, stub, false)


func _add(name: StringName, weight: float, gun: StringName, left_at: StringName, left_off := Vector3.ZERO, right_at: StringName = &"grip", right_off := Vector3.ZERO) -> void:
	GSSimRigHooks.reload_add(self, name, weight, gun, left_at, left_off, right_at, right_off)


## Weights to times, then the keys. Props were written against the cumulative weights, so they are rescaled too.
func _finish() -> void:
	GSSimRigHooks.reload_finish(self, false)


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
	return _loaded_from


## The support hand at [param f], in Aim space.
# native-twin: GSSimReloadSequence.frame
func left_hand(f: float) -> Vector3:
	var known := frame(f)
	return Vector3(known[LEFT], known[LEFT + 1], known[LEFT + 2])


## Whether the support hand has a magazine closed in it at [param f]: a magazine-fed reload ([code]magazine[/code], [code]pistol[/code],
## [code]cell[/code]) from the pull to the seat, old one out to the pouch and fresh one up and in. Fingers set on the fore-end's
## pose while it reached for the well showed a fist closed on air (FC judge B9, smg and rifle FP reload).
# native-twin: GSSimReloadSequence.frame
func holds_magazine(f: float) -> bool:
	return frame(f)[HOLDS] != 0.0


## The firing hand's offset from its grip at [param f].
# native-twin: GSSimReloadSequence.frame
func right_offset(f: float) -> Vector3:
	var known := frame(f)
	return Vector3(known[RIGHT], known[RIGHT + 1], known[RIGHT + 2])


## The phase playing at [param f], or an empty name outside the reload.
func phase_at(f: float) -> StringName:
	for p: Dictionary in phases:
		if f >= float(p.t0) and f < float(p.t1):
			return p.name
	return &""


## Every prop at [param f], for a subclass that overrides a sampler and for the suites; the plain sequence's parts are stood by
## [code]GSSimReloadSequence.place[/code]. [{part, index, shown, at (Aim space), turn (degrees)}], one entry per track.
func props_at(f: float) -> Array:
	return GSSimRigHooks.reload_props_at(self, f)


## True while the gun's own magazine is out of it.
# native-twin: GSSimReloadSequence.frame
func own_magazine_out(f: float) -> bool:
	return frame(f)[OWN_OUT] != 0.0


## How far back the charging handle (or slide) is at [param f], 0 at rest to 1 fully back:
## drawn back through `charge_back` (`slide_back` on a pistol), released to slam home in
## the first quarter of the phase after it. 0 throughout when the reload does not charge.
# native-twin: GSSimReloadSequence.frame
# hot-script: hook a game's sequence may say where the bolt stands
func bolt_back(f: float) -> float:
	return frame(f)[STROKE + 1] if style != &"bolt" else 0.0


## How far the firing hand is from its grip to a bolt-action's handle at [param f]: on it from the lift to the turn down, home by
## the end of `return`; 0 for any other style.
# native-twin: GSSimReloadSequence.frame
func handle_reach(f: float) -> float:
	return frame(f)[REACH]


## A bolt-action's handle at [param f] as (lift, back), each 0 to 1: up through `bolt_up`, back through `bolt_back`, held open while the rounds go in, home
## through `bolt_fwd`, down through `bolt_down`. (-1, [method bolt_back]) for any other style, so the caller's own lift rule applies.
# native-twin: GSSimReloadSequence.frame
func bolt_stroke(f: float) -> Vector2:
	if style != &"bolt":
		return Vector2(-1.0, bolt_back(f))
	var known := frame(f)
	return Vector2(known[STROKE], known[STROKE + 1])


## The share of the reload at which a bolt held open runs home: the release press, else the magazine seating.
# hot-script: one table read, once per reload
func seated_at() -> float:
	return _span(&"release").x if _span(&"release").x >= 0.0 else _span(&"seat").y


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
