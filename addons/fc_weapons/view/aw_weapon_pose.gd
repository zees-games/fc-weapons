class_name AwWeaponPose
extends "aw_weapon_pose_keys.gd"

## Where a first-person weapon sits this frame: sway, bob, recoil, deploy, reload and charge, as one transform.
## Pure arithmetic with no Node, viewport or clock, so a headless suite can assert it settles, never makes a NaN and returns to where it started.
## Not part of the netcode contract: it runs on render frames and never writes to anything the simulation reads.

## How the springs behave: [AwWeaponPoseTunables], kept under this name for the scripts that read it here.
const Tunables := preload("aw_weapon_pose_tunables.gd")
## The idle breath's arithmetic (aw_pose_breath.gd).
const Breath := preload("aw_pose_breath.gd")


# --- Configuration ----------------------------------------------------------

var tunables := Tunables.new()

## Multiplies sway and bob, and slows the recoil spring. A heavy weapon moves more and
## settles more slowly.
##
## [b]It does not multiply the kick[/b], and it did. A weapon's recoil already says how
## hard it kicks; scaling that by weight again counted the sniper's size twice.
var weight: float = 1.0

## Seconds between the weapon's shots, or 0 when unknown. A faster weapon gets a stiffer kick spring (up to 1.8x) so the kick settles between shots; a slow one keeps the base spring.
var fire_interval: float = 0.0

## Scales sway, bob and kick together: what a "weapon motion" setting turns down.
var feel: float = 1.0

## The server's amounts for each motion (the `mp_vm_*` cvars), read every frame so a change
## applies at once. [AwViewModel] hands it in; a pose made alone gets the defaults.
var rules := AwViewFeel.new()

## Where the weapon pivots when it kicks, in the space this pose's transform is applied
## in. [AwViewModel] sets it to the grip.
##
## [b]The grip, not the eye.[/b] A rotation about the origin of the view model is a
## rotation about the camera, which does not tip the muzzle up: it carries the whole gun
## up the screen. That was what every shot did before this existed.
var pivot := Vector3.ZERO

## The share of each move that is kept, so a move keeps its authored place on screen under a hands lens that draws the
## gun bigger ([method AwViewModel.lens_move_share]); depth too, or a sprint carry pulled the grip onto the shoulder. Pitch and yaw: [method lens_turn].
var lens_share: float = 1.0

# --- State ------------------------------------------------------------------

## Sway, in metres, x right and y up. Lags the look direction.
var _sway := Vector2.ZERO

## Roll from turning, in degrees.
var _roll: float = 0.0

## Distance travelled, in metres. Drives the bob phase.
var _bob_distance: float = 0.0
## Seconds of idle breath, wrapped; drives [method breath].
var _breath_time: float = 0.0
## Whether poses breathe at all. A suite that measures exact motion turns it off for determinism; the game leaves it on.
static var breathing := true

## Smoothed sideways speed over [member Tunables.strafe_reference], -1 (left) to 1 (right).
var _strafe: float = 0.0

## Smoothed bob amplitude, 0 to 1.
var _bob_amount: float = 0.0

## The running hand's stride as shown: follows the sprint and bob at once going up, but lets go at most
## [constant RUN_FALL_PER_SECOND] a second, so the free fist settles rather than snapping out of view.
var _run_shown: float = 0.0
const RUN_FALL_PER_SECOND := 3.5

## Recoil offset in metres (z back) and its velocity.
var _kick: float = 0.0
var _kick_velocity: float = 0.0

## Recoil rotation in degrees (x pitch, y yaw, z roll) and its velocity.
var _kick_rotation := Vector3.ZERO
var _kick_rotation_velocity := Vector3.ZERO
## The drawn-only top-up to a small shot (see [member Tunables.kick_min]): pitch and push back.
var _extra_pitch: float = 0.0
var _extra_pitch_velocity: float = 0.0
var _extra_back: float = 0.0
var _extra_back_velocity: float = 0.0

## Which way the next sideways kick goes. Presentation only, so a plain generator.
var _rng := RandomNumberGenerator.new()

## 0 fully holstered, 1 fully deployed.
var _deploy: float = 1.0

## Whether the deploy is going down along [member Tunables.holster_keys] rather than up along the draw's.
## Chosen only at the two ends (leaving 1 holsters, leaving 0 draws), so a switch turned back half-way
## carries on along the curve it was on instead of jumping to the other.
var _holstering: bool = false

## How far through an inspect, 0 to 1 (1 is none playing), and how much of it is still shown: 1 while it
## plays, easing to 0 after [method cancel_inspect].
var _inspect: float = 1.0
var _inspect_weight: float = 0.0

## How far through a reload, 0 to 1. 0 and 1 are both at rest.
var _reload: float = 0.0

## 0 to 1, a charged weapon's draw.
var _charge: float = 0.0

## Metres of landing dip left to recover.
var _landing: float = 0.0

## The swing or throw playing: its keys, and how far through it is (1 or more is finished).
var _action_keys: Array = []
var _action: float = 1.0
var _action_seconds: float = 0.36

## How far into aiming down the weapon, 0 at the hip to 1 at full aim. See [method set_aim].
var _aim: float = 0.0

## How far the sprint carry is blended in, 0 to 1 (see [method set_sprint]).
var _sprint: float = 0.0

## A throw's windup: the meter as handed in (below 0 when not winding), the meter drawn, its blend, and the
## seconds it holds after the meter stops (see [method set_windup]).
var _windup_target: float = -1.0
var _windup_f: float = 0.0
var _windup_w: float = 0.0
var _windup_hold: float = 0.0
var _windup_out: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]  # [method _windup_sample]'s [offset, degrees], reused: read it before the next call

## Where full aim moves the weapon to, relative to where it rests. Set by the view model
## from the art, because the resting place is the art's and so is the sight line.
var aim_shift := Vector3.ZERO

## What is left of the sway and bob at full aim, on top of the feel rules' steadiness (1 leaves them).
var aim_sway_scale: float = 1.0

## This gun's own strafe sway (keys tilt, yaw, aimed, response; from its ads profile). An absent key uses the server's rules.
var gun_strafe: Dictionary = {}


static func make(p_weight: float = 1.0) -> AwWeaponPose:
	var pose := AwWeaponPose.new()
	pose.weight = p_weight
	# Seeded, so a suite that fires twice sees the same two kicks. Nothing reads it but
	# the picture, so the seed being known costs nothing.
	pose._rng.seed = 0x2EE
	return pose


# --- Driving ----------------------------------------------------------------

## One render frame.
##
## [param look_delta] is degrees of yaw and pitch this frame, [param speed] is ground
## speed in metres a second, and the rest is posture. Everything is clamped and
## sanitised on the way in, because a single NaN reaching a [Transform3D] makes the
## weapon vanish with no error anywhere — which presents as "the view model broke" and
## takes an hour to trace back to one frame with a zero delta in it.
func advance(
	delta: float,
	look_delta: Vector2,
	speed: float,
	on_floor: bool,
	crouched: bool = false,
	strafe: float = 0.0
) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return

	# Capped rather than trusted: a frame after a level load can be a whole second long,
	# and an exponential smoothing step with a one-second delta overshoots past its
	# target and comes back, which reads as the weapon snapping.
	var step := minf(delta, 0.1)

	_breath_time = fposmod(_breath_time + step, 1000.0)
	_advance_sway(step, look_delta)
	_advance_strafe(step, strafe if on_floor else 0.0)
	_advance_bob(step, speed, on_floor, crouched)
	_advance_kick(step)
	_advance_landing(step)
	if _action < 1.0:
		_action = minf(1.0, _action + step / maxf(0.05, _action_seconds))
	_advance_inspect(step)
	_advance_windup(step)


## Adds recoil. [param recoil] is the pitch and yaw in degrees a behaviour asked for.
##
## [b]An impulse into a spring, not a position.[/b] Setting the offset directly makes
## every shot look identical however fast they come; pushing a spring means a second
## shot arriving before the first has settled stacks on it, which is what makes holding
## the trigger down feel different from tapping it.
##
## [b]The impulse is sized from the peak it should reach.[/b] A critically damped spring
## kicked with velocity v peaks at v / (w e), so asking for a peak and deriving v keeps
## the climb the same whatever the stiffness — and a heavier weapon's slower spring then
## reads as heavier rather than as kicking further.
##
## [b]The sideways kick picks a side each shot.[/b] The behaviours hand over a magnitude
## and it was applied as given, so every shot of every weapon pushed the gun the same way
## and a held trigger walked it steadily off to one side.
## With [param signed_yaw] (the outcome's `recoil_signed`, from gs-weapon's recoil rules) the sign of [code]recoil.y[/code] is the side, so the view agrees with the server's bullet.
func punch(recoil: Vector2, signed_yaw: bool = false) -> void:
	if not is_finite(recoil.x) or not is_finite(recoil.y):
		return
	cancel_inspect()

	var scale := maxf(0.0, feel)
	var climb := kick_degrees(recoil.x) * scale
	var side := _compress(absf(recoil.y)) * tunables.kick_yaw * scale
	if signed_yaw:
		side *= -1.0 if recoil.y < 0.0 else 1.0
	else:
		side *= -1.0 if _rng.randf() < 0.5 else 1.0

	var omega := _omega()
	var to_velocity := omega * exp(1.0)

	_kick_rotation_velocity += Vector3(
		climb, side, side * tunables.kick_roll
	) * to_velocity
	_kick_velocity += minf(
		climb * tunables.kick_back, tunables.kick_back_max
	) * omega * 1.3 * exp(1.0)

	if recoil.x > 0.0 and tunables.kick_min > 0.0:
		var lacking := maxf(0.0, tunables.kick_min * scale - climb)
		_extra_pitch_velocity += lacking * to_velocity
		_extra_back_velocity += lacking * tunables.kick_min_back * omega * 1.3 * exp(1.0)


## Plays a melee swing ([member Tunables.swing_keys]) from its start. A swing pressed during a
## swing starts again from the top, which is what a second press looks like.
func swing() -> void:
	_start_action(tunables.swing_keys, tunables.swing_seconds)


## Plays a throw ([member Tunables.throw_keys]). From a windup it starts where the windup has the hand and
## plays [member Tunables.throw_release_keys], so the release never jumps back to rest first.
func throw() -> void:
	var cocked := _windup_sample()
	var shown := _windup_shown()
	_windup_target = -1.0
	_windup_w = 0.0
	_windup_f = 0.0
	_windup_hold = 0.0
	if shown > 0.05 and tunables.throw_release_keys.size() >= 1:
		var keys: Array = [[0.0, cocked[0], cocked[1]]]
		keys.append_array(tunables.throw_release_keys)
		_start_action(keys, tunables.throw_release_seconds, THROW_RELEASE_OUT)
		return
	_start_action(tunables.throw_keys, tunables.throw_seconds, THROW_OUT)


## Plays a catch ([member Tunables.catch_keys]): the hand snaps forward to meet a returning weapon and gives with it.
func catch() -> void:
	_windup_target = -1.0
	_windup_w = 0.0
	_windup_f = 0.0
	_windup_hold = 0.0
	_start_action(tunables.catch_keys, tunables.catch_seconds)


## A throw's meter, 0 to 1 while it winds up and below 0 when not: the hand draws back past the ear, further
## the fuller the meter ([member Tunables.windup_keys]).
func set_windup(fraction: float) -> void:
	_windup_target = clampf(fraction, 0.0, 1.0) if is_finite(fraction) and fraction >= 0.0 else -1.0
	if _windup_target >= 0.0 and _action < 1.0:
		_action = 1.0


## How far the windup is drawn as shown, 0 to 1 (its blend times the meter's share).
func windup_fraction() -> float:
	return _windup_shown() * lerpf(tunables.windup_start, 1.0, clampf(_windup_f, 0.0, 1.0))


## Where in the running stride the hand is, 0 to 1 a stride (two steps), for an empty hand to pump against.
func run_phase() -> float:
	return fposmod(_bob_distance * tunables.bob_per_metre * 0.5, 1.0)


## How much of the running stride shows: the sprint blend times the bob's.
func run_amount() -> float:
	return _run_shown


## How far through the swing or throw playing, 0 to 1; 1 when none is.
func action_fraction() -> float:
	return _action


## Whether a throw playing has the thrown weapon out of the hand: released and not yet the next one up.
func thrown_out() -> bool:
	return _action < 1.0 and _action >= _throw_out.x and _action < _throw_out.y


## Starts looking the weapon over ([member Tunables.inspect_keys]). Refused (false) while it is not
## resting in the hand: mid-switch, reloading, aiming, sprinting, swinging, or inspecting or easing out of one.
func inspect() -> bool:
	# Not while one is still easing out either: starting again from 0 there would jump.
	if tunables.inspect_keys.size() < 2 or not _at_rest_for_inspect() or _inspect < 1.0:
		return false
	_inspect = 0.0
	_inspect_weight = 1.0
	return true


## Stops an inspect: it eases back into the hand over [member Tunables.inspect_cancel_seconds].
## A shot, an aim, a reload, a sprint, a swing or a switch call it (see [method advance]).
func cancel_inspect() -> void:
	if _inspect < 1.0:
		_inspect = maxf(_inspect, 0.0)
		_inspect_weight = minf(_inspect_weight, 0.999)


## Whether an inspect is playing (not cancelled and not finished).
func inspecting() -> bool:
	return _inspect < 1.0 and _inspect_weight >= 1.0


## How far through the inspect, 0 to 1; 1 when none is playing or easing out.
func inspect_fraction() -> float:
	return _inspect


func _at_rest_for_inspect() -> bool:
	return _deploy >= 1.0 and _reload <= 0.0 and _aim <= 0.0 and _sprint <= 0.05 and _action >= 1.0


func _advance_inspect(step: float) -> void:
	if _inspect >= 1.0:
		return
	if _inspect_weight >= 1.0 and not _at_rest_for_inspect():
		cancel_inspect()
	if _inspect_weight >= 1.0:
		_inspect = minf(1.0, _inspect + step / maxf(0.1, tunables.inspect_seconds))
	else:
		# Easing out holds the place it was cancelled at and fades it, rather than playing on.
		_inspect_weight = maxf(0.0, _inspect_weight - step / maxf(0.01, tunables.inspect_cancel_seconds))
		if _inspect_weight <= 0.0:
			_inspect = 1.0
	if _inspect >= 1.0:
		_inspect_weight = 0.0


func _start_action(keys: Array, seconds: float, out: Vector2 = Vector2.ZERO) -> void:
	if keys.size() < 2:
		return
	_action_keys = keys
	_throw_out = out  # a throw's out-of-hand window; none for anything else
	_action_seconds = seconds if is_finite(seconds) and seconds > 0.0 else 0.36
	_action = 0.0


## The muzzle climb, in degrees, a recoil of [param pitch] produces before [member feel].
func kick_degrees(pitch: float) -> float:
	return _compress(maxf(0.0, pitch)) * tunables.kick_pitch


## How far the camera should be turned this frame by recoil, in degrees: x pitch up, y yaw.
##
## [b]Presentation, and the caller must keep it that way.[/b] Add it to the camera after
## the controller has written the view; never to the command's angles. It is the same
## spring as the weapon's own kick, so the two can never disagree about when a shot went
## off.
func view_punch() -> Vector2:
	return Vector2(_kick_rotation.x, _kick_rotation.y) * tunables.camera_share


## A landing, with [param impact] the downward speed in metres a second.
func land(impact: float) -> void:
	if not is_finite(impact):
		return
	_landing = minf(
		_landing + absf(impact) / 16.0 * tunables.landing_dip, tunables.landing_dip * 3.0
	)


## Where the switch is: 1 fully in hand, 0 fully out of frame.
## Leaving 1 plays [member Tunables.holster_keys], leaving 0 plays the draw's.
func set_deploy(fraction: float) -> void:
	if not is_finite(fraction):
		return
	var next := clampf(fraction, 0.0, 1.0)
	if next < _deploy and _deploy >= 1.0:
		_holstering = true
	elif next > _deploy and _deploy <= 0.0:
		_holstering = false
	_deploy = next
	if _deploy < 1.0:
		cancel_inspect()


## How far into aiming, 0 to 1. The view model eases it; the pose only applies it.
## The sprint carry's blend, 0 (hip) to 1 (lowered, barrel to the side). Eased by the caller.
func set_sprint(fraction: float) -> void:
	_sprint = clampf(fraction, 0.0, 1.0) if is_finite(fraction) else 0.0


func set_aim(fraction: float) -> void:
	_aim = clampf(fraction, 0.0, 1.0) if is_finite(fraction) else 0.0


## How far through a reload, 0 to 1: the raw fraction, which the reload keys shape.
func set_reload(fraction: float) -> void:
	_reload = clampf(fraction, 0.0, 1.0) if is_finite(fraction) else _reload


## A charged weapon's draw, 0 to 1.
func set_charge(fraction: float) -> void:
	_charge = clampf(fraction, 0.0, 1.0) if is_finite(fraction) else _charge


## Drops every spring to rest. For a respawn, a teleport and a correction.
##
## [b]Called on a teleport, and it matters.[/b] Sway is driven by how far the view moved
## this frame; a teleport moves it a hundred and eighty degrees in one frame, and
## without this the weapon swings right across the screen on arrival.
func reset() -> void:
	_sway = Vector2.ZERO
	_roll = 0.0
	_strafe = 0.0
	_bob_amount = 0.0
	_run_shown = 0.0
	_kick = 0.0
	_kick_velocity = 0.0
	_kick_rotation = Vector3.ZERO
	_kick_rotation_velocity = Vector3.ZERO
	_extra_pitch = 0.0
	_extra_pitch_velocity = 0.0
	_extra_back = 0.0
	_extra_back_velocity = 0.0
	_landing = 0.0
	_aim = 0.0
	_action = 1.0
	_inspect = 1.0
	_inspect_weight = 0.0
	_windup_target = -1.0
	_windup_f = 0.0
	_windup_w = 0.0
	_windup_hold = 0.0


# --- The result -------------------------------------------------------------

## Everything above, as one transform to apply on top of the weapon's resting place; with [param kicked] off, the same without the recoil (its turn and its push back).
func offset(kicked: bool = true) -> Transform3D:
	var holstered := 1.0 - _deploy

	# Aiming steadies what the hands add, and leaves what the weapon does (kick, reload,
	# deploy) alone: a reload at full aim still has to be seen to happen.
	var steady := (1.0 - _aim * clampf(rules.aim_steadiness, 0.0, 1.0)) * lerpf(1.0, clampf(aim_sway_scale, 0.0, 1.0), _aim)
	var carried := maxf(0.1, weight) * maxf(0.0, feel)

	# The trail behind a strafe: opposite the move, so a step right leaves the gun to the left.
	var trail := -_strafe * tunables.strafe_slide * carried * _strafe_rule(&"tilt", rules.strafe_tilt)
	# [b]Sideways, aim holds nearly dead still.[/b] The sight is on the crosshair only while the
	# gun is on the view axis, and a quarter of the look lag, the strafe trail and the bob's
	# sideways swing (centimetres, at a half metre's range) slid the whole sight picture off the
	# crosshair, left and right, in a fight: "when aimed in the gun slides to the left or right".
	var steady_x := steady * (1.0 - _aim * 0.8)
	# The trail and the bob's rise have their own aimed shares (mp_vm_ads_strafe, mp_vm_ads_bob):
	# held dead still, aiming on the move read as the gun glued to the screen.
	var gun_aim := lerpf(1.0, clampf(aim_sway_scale, 0.0, 1.0), _aim)
	var trail_kept := lerpf(1.0, clampf(rules.ads_strafe, 0.0, 1.0), _aim) * gun_aim
	var bob_kept := lerpf(1.0, clampf(rules.ads_bob, 0.0, 1.0), _aim) * gun_aim
	var position := Vector3(
		_sway.x * rules.sway * steady_x + trail * trail_kept,
		_sway.y * rules.sway * steady - _landing * rules.landing,
		(_kick + _extra_back) * maxf(0.0, rules.kick) * float(kicked) + _charge * tunables.charge_pull
	)

	var bob := _bob_offset() * rules.bob
	position += Vector3(bob.x * steady_x, bob.y * bob_kept, bob.z * bob_kept)
	position += aim_shift * _aim

	# Roll is steadied too: at the sight a rolling gun is the sight picture tipping, and it was the one motion aim left whole.
	# Counter-clockwise is positive, so a strafe right (the top leaning left) is a positive roll.
	# Roll and yaw of a strafe have their own aimed share (mp_vm_strafe_aimed) instead of steady_x.
	var strafe_hold := lerpf(1.0, clampf(_strafe_rule(&"aimed", rules.strafe_aimed), 0.0, 1.0), _aim)
	var roll := _roll * rules.sway * steady_x \
		+ _strafe * tunables.strafe_roll * carried * _strafe_rule(&"tilt", rules.strafe_tilt) * strafe_hold
	var basis := Basis.from_euler(Vector3(0.0, 0.0, deg_to_rad(roll)))

	# The authored half: the draw and the reload, both turned about the grip like the kick.
	# A rotation about this transform's origin is a rotation about the camera, which swings
	# the whole gun across the screen rather than turning it in the hand.
	var deploy_keys: Array = tunables.holster_keys if _holstering and tunables.holster_keys.size() >= 2 \
		else tunables.draw_keys
	# Summed field by field, so a frame with nothing authored playing allocates no [position, rotation] pairs.
	var keyed_pos := Vector3.ZERO
	var keyed_rot := Vector3.ZERO
	if holstered > 0.0:
		keyed_pos += sample_field(deploy_keys, _deploy, 1)
		keyed_rot += sample_field(deploy_keys, _deploy, 2)
	if _reload > 0.0:
		keyed_pos += sample_field(tunables.reload_keys, _reload, 1)
		keyed_rot += sample_field(tunables.reload_keys, _reload, 2)
	if _action < 1.0:
		keyed_pos += sample_field(_action_keys, _action, 1)
		keyed_rot += sample_field(_action_keys, _action, 2)
	var shown := clampf(_inspect_weight, 0.0, 1.0)
	shown = shown * shown * (3.0 - 2.0 * shown)
	if _inspect < 1.0:
		keyed_pos += sample_field(tunables.inspect_keys, _inspect, 1) * shown
		keyed_rot += sample_field(tunables.inspect_keys, _inspect, 2) * shown
	var wound_shown := _windup_shown()
	if wound_shown > 0.0:
		var wound_t := lerpf(tunables.windup_start, 1.0, clampf(_windup_f, 0.0, 1.0))
		keyed_pos += sample_field(tunables.windup_keys, wound_t, 1) * wound_shown
		keyed_rot += sample_field(tunables.windup_keys, wound_t, 2) * wound_shown
	# Idle breath: the weapon drifts slowly at the hip (a see-through lens shows the world moving behind it); aiming hands it to the view.
	var drift: Vector2 = breath() * (1.0 - _aim) * clampf(rules.sway, 0.0, 2.0) * maxf(0.0, feel)
	var acted: Vector3 = keyed_rot + tunables.sprint_rotation * _sprint + Vector3(drift.y, drift.x, 0.0) * Breath.HIP_DEGREES
	# A strafe right drags the muzzle left (positive yaw, about the grip).
	acted.y += _strafe * tunables.strafe_yaw * carried * _strafe_rule(&"tilt", rules.strafe_tilt) * _strafe_rule(&"yaw", rules.strafe_yaw) * strafe_hold
	acted.z += sin(_bob_distance * tunables.bob_per_metre * PI) * tunables.sprint_bob_roll * _sprint * _bob_amount
	position += keyed_pos + tunables.sprint_offset * _sprint + Vector3(drift.x, drift.y, 0.0) * Breath.HIP_REACH
	var stride := TAU * run_phase()
	# Forward and up together, back and down: the running arm's arc.
	position += Vector3(0.0, sin(stride), -sin(stride)) * tunables.sprint_pump * run_amount()
	var hand := Basis.from_euler(Vector3(
		lens_turn(deg_to_rad(acted.x), lens_share), lens_turn(deg_to_rad(acted.y), lens_share), deg_to_rad(acted.z)
	))

	# The kick turns about the grip, inside everything else: sway and bob carry the
	# kicking weapon around, rather than the kick being taken about wherever sway left it.
	# Aimed, most of the turn stays (mp_vm_ads_kick): the front sight climbs and settles on every shot.
	var held := lerpf(1.0, clampf(rules.ads_kick, 0.0, 1.0), _aim) * maxf(0.0, rules.kick) * float(kicked)
	var kick := Basis.from_euler(Vector3(_kick_rotation.x + _extra_pitch, _kick_rotation.y, _kick_rotation.z) * deg_to_rad(held))
	var about_grip := Transform3D(Basis.IDENTITY, pivot) * Transform3D(hand * kick, Vector3.ZERO) * Transform3D(Basis.IDENTITY, -pivot)

	return Transform3D(basis, position * lens_share) * about_grip


## The recoil's share of [method offset], in the weapon's own space ([code]offset() == offset(false) * kick_carry()[/code]): arms carried by it keep their pose on the gun through a shot.
func kick_carry() -> Transform3D:
	if is_zero_approx(_kick) and is_zero_approx(_extra_back) and _kick_rotation.is_zero_approx() and is_zero_approx(_extra_pitch):
		return Transform3D.IDENTITY
	return offset(false).affine_inverse() * offset()


## [param angle] (radians) turned so the muzzle swings as far on screen under a lens magnifying [code]1 / share[/code] as the angle did
## unmagnified: a pitch or yaw tips the barrel out of the screen's plane, and the lens magnified a sprint's tip off the screen.
static func lens_turn(angle: float, share: float) -> float:
	if share >= 1.0:
		return angle
	return asin(clampf(sin(angle) * share, -1.0, 1.0))


## Where a scope's lens and reticle sit off the screen's centre, in lens radii (x right, y down):
## a turn or a strafe drags them against the motion, the walk bob and each shot's climb shake them. Scaled by
## mp_vm_scope_sway and mp_vm_scope_shake; zero at rest.
func scope_offset() -> Vector2:
	var carried := maxf(0.1, weight) * maxf(0.0, feel)
	var x := -_strafe * SCOPE_STRAFE_REACH * carried * maxf(0.0, rules.scope_sway)
	var shake := maxf(0.0, rules.scope_shake)
	var y := 0.0
	# The look's lag (_advance_sway): turning right leaves the lens on the left, looking up leaves it low.
	var full := tunables.sway_amount * maxf(0.1, weight) * maxf(0.0, feel)
	if full > 0.0:
		var lag := _sway / full * SCOPE_LOOK_REACH * maxf(0.0, rules.scope_sway) * maxf(0.0, rules.sway)
		x += lag.x
		y -= lag.y
	if tunables.bob_amount > 0.0:
		var bob := _bob_offset() / tunables.bob_amount
		x += bob.x * SCOPE_BOB_REACH * 0.5 * shake * maxf(0.0, rules.bob)
		y += bob.y * SCOPE_BOB_REACH * shake * maxf(0.0, rules.bob)
	# The climb lifts the lens: the arms are hidden at the scope, so this is the shot being seen.
	y -= clampf((_kick_rotation.x + _extra_pitch) * SCOPE_KICK_PER_DEGREE, -0.3, 0.3) * shake * maxf(0.0, rules.kick)
	var shown := Vector2(clampf(x, -0.3, 0.3), clampf(y, -0.3, 0.3))
	return shown if shown.is_finite() else Vector2.ZERO


## The slow idle breath, each axis in [-1, 1] (x right, y up) ([method Breath.wave]); zero while [member breathing] is off.
func breath() -> Vector2:
	return Breath.wave(_breath_time) if breathing else Vector2.ZERO


## The breath as a turn of the scoped view, in degrees (x yaw, y pitch), for the camera to add on top of the aim: presentation only, the server's aim never sees it.
## [param strength] scales it (the scope fraction); sway rules scale it like the rest of the hands' motion.
func view_breath(strength: float) -> Vector2:
	var out := breath() * Breath.VIEW_DEGREES * clampf(strength, 0.0, 1.0) * clampf(rules.scope_sway, 0.0, 2.0) * maxf(0.0, feel)
	return out if out.is_finite() else Vector2.ZERO


## The deploy fraction, for a caller that wants to hide the model entirely at zero.
func deploy_fraction() -> float:
	return _deploy


# --- Internals --------------------------------------------------------------

func _advance_sway(step: float, look_delta: Vector2) -> void:
	var reference := maxf(1.0, tunables.sway_reference)
	# Divided by the step to get degrees a second: the same mouse movement over two
	# frames must produce the same sway as over one, or the weapon sways further at a
	# low frame rate.
	var rate := Vector2(
		look_delta.x / step / reference, look_delta.y / step / reference
	)
	rate.x = clampf(rate.x, -1.0, 1.0)
	rate.y = clampf(rate.y, -1.0, 1.0)

	var scale := tunables.sway_amount * maxf(0.1, weight) * maxf(0.0, feel)
	# The weapon lags the turn, so turning right leaves it behind on the left. Yaw is
	# positive to the LEFT (the controller's Basis(UP, yaw)), so a right turn is a negative
	# rate and the lag is that same sign on X: this was negated, and the contact sheet's
	# "turning right" frame showed the gun leading the turn. Pitch is up-positive, so a look
	# up leaves the weapon low: negated.
	var target := Vector2(rate.x * scale, -rate.y * scale)

	var follow := _smoothing(step, tunables.sway_response)
	_sway = _sway.lerp(target, follow)
	# Rolls into the turn: clockwise (negative) turning right, which is a negative rate.
	_roll = lerpf(
		_roll, rate.x * tunables.sway_roll * maxf(0.1, weight) * maxf(0.0, feel), follow
	)


## The gun's own strafe value when its profile sets one, else the server's.
func _strafe_rule(key: StringName, fallback: float) -> float:
	return float(gun_strafe.get(key, fallback))


## Strafing: the weapon trails the sideways motion (it lags to the side opposite the move) and
## leans against it, which is what a hand does when the body slides under it. Driven by the
## sideways ground speed in metres a second, signed to the right.
func _advance_strafe(step: float, lateral: float) -> void:
	var side := clampf(lateral if is_finite(lateral) else 0.0, -1.0e3, 1.0e3)
	var target := clampf(side / maxf(0.1, tunables.strafe_reference), -1.0, 1.0)
	_strafe = lerpf(_strafe, target, _smoothing(step, tunables.strafe_response * maxf(0.1, _strafe_rule(&"response", rules.strafe_response))))


func _advance_bob(step: float, speed: float, on_floor: bool, crouched: bool) -> void:
	var ground := maxf(0.0, speed) if is_finite(speed) else 0.0

	# Airborne means no footfalls, so the bob fades out rather than continuing in the
	# air — which is the tell that a bob is driven by a timer rather than by walking.
	var target := 0.0
	if on_floor:
		target = clampf(ground / maxf(0.1, tunables.bob_reference), 0.0, 1.0)
	if crouched:
		target *= 0.45

	_bob_amount = lerpf(
		_bob_amount, target, _smoothing(step, tunables.bob_response)
	)
	_run_shown = maxf(clampf(_sprint * _bob_amount, 0.0, 1.0), _run_shown - step * RUN_FALL_PER_SECOND)

	# Advanced by distance travelled rather than by time, so the weapon stops bobbing
	# the instant the player stops rather than easing out over half a step, and a player
	# walking into a wall does not bob at all.
	if on_floor:
		var cadence := ground
		if tunables.bob_max_rate > 0.0 and tunables.bob_per_metre > 0.0:
			cadence = minf(ground, tunables.bob_max_rate * lerpf(1.0, 1.35, _sprint) / tunables.bob_per_metre)
		_bob_distance += cadence * step

	_bob_distance = fposmod(_bob_distance, 1000.0)


func _bob_offset() -> Vector3:
	if _bob_amount <= 0.0001:
		return Vector3.ZERO

	var phase := _bob_distance * tunables.bob_per_metre * TAU
	var scale := tunables.bob_amount * _bob_amount * maxf(0.1, weight) * maxf(0.0, feel)
	scale *= lerpf(1.0, tunables.sprint_bob, _sprint)

	# A figure of eight: the lateral term runs at half the vertical's frequency, which
	# is what a walk cycle does — two footfalls per left-right sway.
	#
	# [b]sin squared, not |sin|.[/b] |sin| has the same period and a corner at every footfall:
	# the weapon's vertical speed reverses in one frame, which at 144 fps is a 5 mm jolt per
	# step, found by the suite's jolt check. sin squared turns over smoothly.
	var s := sin(phase)
	return Vector3(
		sin(phase * 0.5) * scale * tunables.bob_lateral,
		s * s * scale - scale * 0.5,
		0.0
	)


## The recoil spring, critically damped and solved exactly.
##
## [b]Exactly, not integrated, and both integrators were tried.[/b] Explicit Euler adds
## energy at every step, so a spring that should settle grows until the weapon is flying
## around the screen — a few seconds of held automatic fire before it shows, and it looks
## like tuning rather than integration. Semi-implicit Euler fixed that and replaced it with
## two quieter faults at this stiffness: it is only stable while w * dt stays under about
## 2, which a 10 fps frame is not, and under critical damping it bleeds about a third of
## every kick away in the first step, so the climb asked for was never the climb drawn.
## A critically damped spring has a closed form, and the closed form has neither fault at
## any frame time.
func _advance_kick(step: float) -> void:
	var omega := _omega()

	# The push-back runs a little stiffer than the rotation, so the weapon is back in the
	# hand before the muzzle has finished coming down: the order a real one recovers in.
	var back := _critical(_kick, _kick_velocity, omega * 1.3, step)
	_kick = back.x
	_kick_velocity = back.y

	for axis in range(3):
		var turned := _critical(
			_kick_rotation[axis], _kick_rotation_velocity[axis], omega, step
		)
		_kick_rotation[axis] = turned.x
		_kick_rotation_velocity[axis] = turned.y

	var extra_back := _critical(_extra_back, _extra_back_velocity, omega * 1.3, step)
	_extra_back = extra_back.x
	_extra_back_velocity = extra_back.y
	var extra_pitch := _critical(_extra_pitch, _extra_pitch_velocity, omega, step)
	_extra_pitch = extra_pitch.x
	_extra_pitch_velocity = extra_pitch.y
	_extra_pitch = clampf(_extra_pitch, -20.0, 20.0)
	_extra_back = clampf(_extra_back, -0.2, 0.2)

	# Clamped so that a stack of impulses in one frame cannot throw the weapon somewhere
	# that reads as broken rather than as kicking.
	_kick = clampf(_kick, -0.5, 0.5)
	_kick_rotation.x = clampf(_kick_rotation.x, -45.0, 45.0)
	_kick_rotation.y = clampf(_kick_rotation.y, -45.0, 45.0)
	_kick_rotation.z = clampf(_kick_rotation.z, -45.0, 45.0)


## One critically damped spring at rest at zero, advanced [param t] seconds from position
## [param x] and velocity [param v]. Returns the new position and velocity.
static func _critical(x: float, v: float, omega: float, t: float) -> Vector2:
	var decay := exp(-omega * t)
	var c := v + omega * x
	return Vector2((x + c * t) * decay, (v - omega * c * t) * decay)


## The recoil spring's natural frequency for this weapon.
func _omega() -> float:
	var rate := 1.0
	if fire_interval > 0.0:
		rate = clampf(tunables.kick_rate_ref / fire_interval, 1.0, maxf(1.0, tunables.kick_rate_max))
	return maxf(1.0, tunables.kick_response) * rate / sqrt(clampf(weight, 0.5, 4.0))


## The recoil curve: linear for small recoil, flattening for large.
func _compress(r: float) -> float:
	return r / (1.0 + r * maxf(0.0, tunables.kick_knee))


func _advance_landing(step: float) -> void:
	_landing = move_toward(
		_landing, 0.0, _landing * tunables.landing_response * step + 0.0005
	)


## Frame-rate independent exponential smoothing.
##
## [b]`1 - exp(-rate * dt)`, not `rate * dt`.[/b] The linear form is the one everybody
## writes and it is a different amount of smoothing at 60 fps and at 144, so a weapon
## tuned on one machine sways visibly differently on another.
static func _smoothing(step: float, rate: float) -> float:
	return 1.0 - exp(-maxf(0.0, rate) * step)


func describe() -> Dictionary:
	return {
		"sway": _sway,
		"roll": _roll,
		"strafe": _strafe,
		"bob": _bob_amount,
		"kick": _kick,
		"kick_rotation": _kick_rotation,
		"deploy": _deploy,
		"reload": _reload,
		"charge": _charge,
		"windup": windup_fraction(),
		"landing": _landing,
		"action": _action,
		"inspect": _inspect,
		"holstering": _holstering,
		"weight": weight,
		"feel": feel,
	}


func _advance_windup(step: float) -> void:
	if _windup_target >= 0.0:
		_windup_w = move_toward(_windup_w, 1.0, step / maxf(0.01, tunables.windup_in_seconds))
		_windup_f = lerpf(_windup_f, _windup_target, _smoothing(step, 20.0))
		_windup_hold = tunables.windup_hold_seconds
	elif _windup_hold > 0.0:
		_windup_hold -= step
	else:
		_windup_w = move_toward(_windup_w, 0.0, step / maxf(0.01, tunables.windup_out_seconds))
		if _windup_w <= 0.0:
			_windup_f = 0.0


func _windup_shown() -> float:
	var w := clampf(_windup_w, 0.0, 1.0)
	return w * w * (3.0 - 2.0 * w)


## The windup's [offset, degrees] as drawn this frame, zero when none is.
func _windup_sample() -> Array[Vector3]:
	var shown := _windup_shown()
	if shown <= 0.0:
		_windup_out.fill(Vector3.ZERO)
		return _windup_out
	var s := sample_keys(tunables.windup_keys, lerpf(tunables.windup_start, 1.0, clampf(_windup_f, 0.0, 1.0)))
	_windup_out[0] = (s[0] as Vector3) * shown
	_windup_out[1] = (s[1] as Vector3) * shown
	return _windup_out
