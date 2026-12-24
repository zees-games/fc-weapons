class_name AwWeaponPoseTunables
extends RefCounted

## The key tables, by path: naming [AwWeaponPose] here would make the two scripts a cycle the parser cannot resolve.
const _Keys := preload("aw_weapon_pose_keys.gd")

## How the springs behave. One resource for the whole rig; a weapon scales it by its own
## [member AwWeaponVisual.weight] rather than carrying its own copy.
## Split out of [AwWeaponPose] for file size; the pose reaches it as [code]AwWeaponPose.Tunables[/code].

## Counts every change to a number or key table the native pose keeps ([method row]), so it is sent again only then.
var revision := 0

## Metres the weapon lags behind a turn, at [member sway_reference] degrees a second.
var sway_amount: float = 0.035:
	set(v):
		sway_amount = v
		revision += 1

## Degrees per second of look movement producing the full sway.
var sway_reference: float = 220.0:
	set(v):
		sway_reference = v
		revision += 1

## How quickly sway catches up, per second. Higher is stiffer.
var sway_response: float = 9.0:
	set(v):
		sway_response = v
		revision += 1

## Degrees the weapon rolls into a turn.
var sway_roll: float = 4.0:
	set(v):
		sway_roll = v
		revision += 1

## Sideways ground speed producing the full strafe tilt, metres a second.
var strafe_reference: float = 6.0:
	set(v):
		strafe_reference = v
		revision += 1

## How quickly the tilt follows a change of strafe, per second.
var strafe_response: float = 8.0:
	set(v):
		strafe_response = v
		revision += 1

## Degrees the weapon leans against a full strafe.
var strafe_roll: float = 6.0:
	set(v):
		strafe_roll = v
		revision += 1

## Degrees the muzzle swings against a full strafe (a yaw about the grip).
var strafe_yaw: float = 3.0:
	set(v):
		strafe_yaw = v
		revision += 1

## Metres the weapon trails behind a full strafe.
var strafe_slide: float = 0.035:
	set(v):
		strafe_slide = v
		revision += 1

## Metres of vertical travel at [member bob_reference] metres a second.
var bob_amount: float = 0.022:
	set(v):
		bob_amount = v
		revision += 1

## Horizontal travel, as a fraction of [member bob_amount]. Slightly more than the
## vertical, because a figure-of-eight reads as walking and a straight bounce reads
## as a lift.
var bob_lateral: float = 1.4:
	set(v):
		bob_lateral = v
		revision += 1

## Ground speed producing the full bob.
var bob_reference: float = 6.0:
	set(v):
		bob_reference = v
		revision += 1

## How the bob's share grows with speed below [member bob_reference]: the share is (speed / reference) to this power.
## Under 1 a walk keeps more of the bob than its speed's share: linear, a 2.5 m/s walk carried 40% of it and the
## SWAT judge read the walking gun as static.
var bob_walk_curve: float = 0.6:
	set(v):
		bob_walk_curve = v
		revision += 1

## Degrees the weapon pitches (muzzle down on each footfall) and rolls (with the sway) at the full bob, about the grip.
## A bob of translation alone reads as the camera sliding, not the gun being carried by a walking body.
var bob_pitch: float = 1.4:
	set(v):
		bob_pitch = v
		revision += 1
var bob_roll: float = 1.6:
	set(v):
		bob_roll = v
		revision += 1

## Bob cycles per metre travelled. [b]Per metre, not per second:[/b] a bob driven by time keeps bobbing when the
## player walks into a wall, and slides rather than steps when they slow down.
var bob_per_metre: float = 0.55:
	set(v):
		bob_per_metre = v
		revision += 1

## The most bob cycles a second, however fast the carrier moves: a cadence, not a speed. Per metre alone, a 9 m/s runner bobbed 10 footfalls a second, a weapon
## vibrating rather than carried (game-fatal-contact's `headless_feel`). A runner's legs reach about three steps a second and then stride longer, so past this rate
## the distance a cycle covers grows instead. 1.5 cycles is three footfalls a second.
var bob_max_rate: float = 1.5:
	set(v):
		bob_max_rate = v
		revision += 1

## How quickly the bob amplitude follows speed, per second.
var bob_response: float = 7.0:
	set(v):
		bob_response = v
		revision += 1

## Degrees of muzzle climb a small recoil produces per degree a behaviour asked for.
##
## [b]Not the whole story, because the curve bends.[/b] See [member kick_knee].
var kick_pitch: float = 4.0

## How hard large recoil is compressed: climb is [code]kick_pitch * r / (1 + r * kick_knee)[/code]. The behaviours' recoil runs from 0.12 (minigun) to 4.0 (sniper),
## right for a camera; fed linearly into a view model and times the weapon's weight, one minigun shot moved the gun 0.6 degrees and one sniper shot 17 degrees.
## Compressed, the same pack runs from about one degree to about six, the range a hand can hold.
var kick_knee: float = 0.45

## Degrees of sideways kick per degree of recoil yaw, compressed by the same curve.
var kick_yaw: float = 3.0

## Degrees the weapon rolls per degree of sideways kick, the same way it went.
var kick_roll: float = 1.5

## Metres the weapon is pushed back per degree of climb.
var kick_back: float = 0.008

## The most a single shot may push the weapon back, in metres.
var kick_back_max: float = 0.045

## The least a shot may lift the drawn weapon, in degrees, however small its recoil: the
## automatics' recoil is tuned for the camera and was under a degree on screen. Drawn
## only (a separate spring), so the camera punch and the shot are untouched. 0 off.
var kick_min: float = 2.0

## Metres the weapon slides back per degree of that minimum lift.
var kick_min_back: float = 0.012

## A held stream (the beamer) asks for no recoil, so its aim stays true, and the gun was a still picture while it fired: each of its
## shots trembles the gun, never the camera, by up to this many degrees and leans it back this many metres. 0 for every other gun.
var stream_kick: float = 0.0
var stream_back: float = 0.0

## The most the drawn weapon may pitch up from recoil, in degrees, kick and minimum lift together: a held automatic or a
## heavy revolver stacked its climb until the bore pointed far over the crosshair (lmg 55 deg on screen, revolver 40-45).
## Drawn only; the camera punch reads its own share. 0 = unlimited.
var kick_max: float = 0.0:
	set(v):
		kick_max = v
		revision += 1

## Stiffness of the recoil spring, per second, for a weapon of weight 1. A heavier
## weapon returns more slowly, by the square root of its weight.
var kick_response: float = 22.0:
	set(v):
		kick_response = v
		revision += 1

## A weapon firing faster than this many seconds a shot gets a stiffer kick spring, so the kick settles between shots.
var kick_rate_ref: float = 0.12:
	set(v):
		kick_rate_ref = v
		revision += 1

## The most that stiffening multiplies [member kick_response] by.
var kick_rate_max: float = 1.8:
	set(v):
		kick_rate_max = v
		revision += 1

## The fraction of the weapon's climb the camera takes, for [method view_punch] (the kick spring is critically damped, not tunable: underdamped, a sniper's barrel
## dipped under its rest after each shot). Small, because the simulation fires along the command's angles and nothing here changes them: a punch that recovers
## inside a fifth of a second reads as the weapon going off; a large one reads as the crosshair lying about where the next shot lands.
var camera_share: float = 0.3

## The draw, as keys from fully holstered (0) to in hand (1). See [method sample_keys].
## Replaced per weapon by the view model from [member AwWeaponVisual.draw_keys].
var draw_keys: Array = _Keys.DRAW_KEYS:
	set(v):
		draw_keys = v
		revision += 1

## The holster, on the draw's scale and played from 1 down to 0 (see [method AwWeaponPose.set_deploy]).
## Its own keys: the draw backwards begins with the draw's settle and barely moves for a third of the holster.
var holster_keys: Array = _Keys.HOLSTER_KEYS:
	set(v):
		holster_keys = v
		revision += 1

## Looking the weapon over, as keys over [member inspect_seconds]. Empty is none.
var inspect_keys: Array = _Keys.INSPECT_KEYS:
	set(v):
		inspect_keys = v
		revision += 1

## How long an inspect takes, in seconds.
var inspect_seconds: float = 2.6:
	set(v):
		inspect_seconds = v
		revision += 1

## Seconds a cancelled inspect takes to ease back into the hand, so a shot or an aim never snaps it.
var inspect_cancel_seconds: float = 0.2:
	set(v):
		inspect_cancel_seconds = v
		revision += 1

## The reload, as keys over its fraction, 0 to 1. Empty is no reload motion.
var reload_keys: Array = _Keys.RELOAD_KEYS_RIFLE:
	set(v):
		reload_keys = v
		revision += 1

## The sprint carry at full blend: metres and degrees (pitch up, yaw muzzle-left, roll), about the grip.
var sprint_offset := Vector3.ZERO:
	set(v):
		sprint_offset = v
		revision += 1
var sprint_rotation := Vector3.ZERO:
	set(v):
		sprint_rotation = v
		revision += 1

## While sprinting: the bob's amplitude multiplier and a roll in degrees that rocks with each stride, both at full blend.
var sprint_bob: float = 1.0:
	set(v):
		sprint_bob = v
		revision += 1
var sprint_bob_roll: float = 0.0:
	set(v):
		sprint_bob_roll = v
		revision += 1

## The hold a weapon rests in (see [code]aw_ready_hold.gd[/code]): metres and degrees (pitch, yaw, roll) added to the pose at the hip, and the idle breath's size against a gun's. Zero and 1 leave a gun where its row puts it.
var ready_offset := Vector3.ZERO:
	set(v):
		ready_offset = v
		revision += 1
var ready_rotation := Vector3.ZERO:
	set(v):
		ready_rotation = v
		revision += 1
var ready_breath: float = 1.0:
	set(v):
		ready_breath = v
		revision += 1

## A melee swing, as keys over its own time (see [member swing_seconds]). Empty is none.
var swing_keys: Array = _Keys.SWING_KEYS

## How long a swing's keys take, in seconds. Presentation time, not the weapon's cooldown:
## a swing that lasted the whole cooldown of a slow hammer would still be crossing the
## screen when the next one was pressed.
var swing_seconds: float = 0.45

## A throw, as keys over [member throw_seconds].
var throw_keys: Array = _Keys.THROW_KEYS

var throw_seconds: float = 0.62

## A throw's windup ([method AwWeaponPose.set_windup]): keys over the meter, the share of them shown at an empty
## meter, and seconds easing in, holding once the meter stops (the release usually lands then) and easing out.
var windup_keys: Array = _Keys.WINDUP_KEYS:
	set(v):
		windup_keys = v
		revision += 1
var windup_start: float = 0.25:
	set(v):
		windup_start = v
		revision += 1
var windup_in_seconds: float = 0.1:
	set(v):
		windup_in_seconds = v
		revision += 1
var windup_hold_seconds: float = 0.15:
	set(v):
		windup_hold_seconds = v
		revision += 1
var windup_out_seconds: float = 0.2:
	set(v):
		windup_out_seconds = v
		revision += 1
## A throw from a windup: keys after the cocked pose, over [member throw_release_seconds].
var throw_release_keys: Array = _Keys.THROW_RELEASE_KEYS
var throw_release_seconds: float = 0.7

## A thrown weapon caught back into the hand, as keys over [member catch_seconds].
var catch_keys: Array = _Keys.CATCH_KEYS
var catch_seconds: float = 0.4

## While sprinting, metres the hand pumps forward and back (z) and up and down (y) with each stride, at full blend.
## Zero for a gun, which is carried; a one-handed blade swings with the running arm.
var sprint_pump := Vector3.ZERO:
	set(v):
		sprint_pump = v
		revision += 1

## Metres it is pulled back at full charge.
var charge_pull: float = 0.06:
	set(v):
		charge_pull = v
		revision += 1
## Metres and degrees a held charge shakes the weapon by as it is about to let go.
var strain_shake: float = 0.007:
	set(v):
		strain_shake = v
		revision += 1
var strain_shake_degrees: float = 1.6:
	set(v):
		strain_shake_degrees = v
		revision += 1
## How fast the draw eases out after a release, per second: dropped in one frame, the gun lunged forward as it fired
## and swallowed the shot's kick.
var charge_release: float = 4.0:
	set(v):
		charge_release = v
		revision += 1

## Metres of dip on a landing, at the controller's own reference speed.
var landing_dip: float = 0.07

## How quickly a landing dip recovers, per second.
var landing_response: float = 8.0:
	set(v):
		landing_response = v
		revision += 1

## The profile keys (`extra: params:`) that set each kick number, by name here: a server tunes a weapon's feel in cfg.
const KICK_PARAMS := {
	&"view_kick_pitch": &"kick_pitch", &"view_kick_knee": &"kick_knee", &"view_kick_yaw": &"kick_yaw",
	&"view_kick_roll": &"kick_roll", &"view_kick_back": &"kick_back", &"view_kick_back_max": &"kick_back_max",
	&"view_kick_response": &"kick_response", &"view_kick_rate_ref": &"kick_rate_ref",
	&"view_kick_rate_max": &"kick_rate_max", &"view_camera_share": &"camera_share",
	&"view_kick_min": &"kick_min", &"view_kick_min_back": &"kick_min_back",
	&"view_kick_max": &"kick_max",
	&"view_stream_kick": &"stream_kick", &"view_stream_back": &"stream_back",
}


## The numbers gs-sim's [code]GSSimWeaponPose[/code] keeps, in its order.
# hot-script: runs only when a number changed
func row() -> PackedFloat64Array:
	return PackedFloat64Array([  # perf-lint: allow alloc only when a number changed
		sway_amount, sway_reference, sway_response, sway_roll, strafe_reference, strafe_response,
		strafe_roll, strafe_yaw, strafe_slide, bob_amount, bob_lateral, bob_reference,
		bob_walk_curve, bob_pitch, bob_roll, bob_per_metre, bob_max_rate, bob_response,
		kick_max, kick_response, kick_rate_ref, kick_rate_max, inspect_seconds, inspect_cancel_seconds,
		sprint_bob, sprint_bob_roll, ready_breath, windup_start, windup_in_seconds, windup_hold_seconds,
		windup_out_seconds, charge_pull, strain_shake, strain_shake_degrees, charge_release, landing_response,
		sprint_offset.x, sprint_offset.y, sprint_offset.z,
		sprint_rotation.x, sprint_rotation.y, sprint_rotation.z,
		ready_offset.x, ready_offset.y, ready_offset.z,
		ready_rotation.x, ready_rotation.y, ready_rotation.z,
		sprint_pump.x, sprint_pump.y, sprint_pump.z,
	])


## The builders' kick numbers as profile params: the defaults above, so a profile that sets none changes nothing.
static func kick_defaults() -> Dictionary:
	var base := AwWeaponPoseTunables.new()
	var out := {}
	for key: StringName in KICK_PARAMS:
		out[key] = float(base.get(KICK_PARAMS[key]))
	return out


## Sets the kick numbers from a weapon's params; a key that is absent or not a number keeps the default.
func apply_kick(params: Dictionary) -> void:
	var base := AwWeaponPoseTunables.new()
	for key: StringName in KICK_PARAMS:
		var field: StringName = KICK_PARAMS[key]
		var v: Variant = params.get(key, params.get(String(key)))
		set(field, float(v) if (v is float or v is int) and is_finite(float(v)) else base.get(field))
