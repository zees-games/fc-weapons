class_name AwWeaponPose
extends "aw_weapon_pose_native.gd"

## Where a first-person weapon sits this frame: sway, bob, recoil, deploy, reload and charge, as one transform.
## Pure arithmetic with no Node, viewport or clock, so a headless suite can assert it settles, never makes a NaN and returns to where it started.
## Not part of the netcode contract: it runs on render frames and never writes to anything the simulation reads.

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
# native-twin: GSSimWeaponPose.advance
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
	var pose := _twin()
	if pose == null:
		_action = 1.0  # nothing moves without the library, so no action or inspect may stay half played
		_inspect = 1.0
		return
	_take_state(pose.advance(_row, delta, look_delta, speed, on_floor, crouched, strafe))  # perf-lint: allow dynamic_call the optional library has no script type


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
	elif is_zero_approx(recoil.x) and tunables.stream_kick > 0.0:
		_extra_pitch_velocity += _rng.randf_range(-1.0, 1.0) * tunables.stream_kick * scale * to_velocity
		_extra_back_velocity += tunables.stream_back * scale * to_velocity


## Plays a melee swing ([member Tunables.swing_keys]) from its start. A swing pressed during a
## swing starts again from the top, which is what a second press looks like.
func swing() -> void:
	_start_action(tunables.swing_keys, tunables.swing_seconds)


## Plays a throw ([member Tunables.throw_keys]). From a windup it starts where the windup has the hand and
## plays [member Tunables.throw_release_keys], so the release never jumps back to rest first.
## Either one starts from the hand as drawn, an earlier throw still playing included: a tap mid-release does not snap it.
func throw() -> void:
	var cocked := _windup_sample()
	var from_pos: Vector3 = cocked[0]
	var from_rot: Vector3 = cocked[1]
	if _action < 1.0:
		from_pos += sample_field(_action_keys, _action, 1)
		from_rot += sample_field(_action_keys, _action, 2)
	var shown := _windup_shown()
	_windup_target = -1.0
	_windup_w = 0.0
	_windup_f = 0.0
	_windup_hold = 0.0
	if shown > 0.05 and tunables.throw_release_keys.size() >= 1:
		var keys: Array = [[0.0, from_pos, from_rot]]
		keys.append_array(tunables.throw_release_keys)
		_start_action(keys, tunables.throw_release_seconds, THROW_RELEASE_OUT)
		return
	_start_action(_tap_keys(from_pos, from_rot), tunables.throw_seconds, THROW_OUT)


## The tap throw's keys, the first one replaced by the hand as drawn when it is not at rest.
func _tap_keys(from_pos: Vector3, from_rot: Vector3) -> Array:  # perf-lint: allow untyped_array key rows are mixed
	var tap: Array = tunables.throw_keys  # perf-lint: allow untyped_array Tunables.throw_keys is a row table
	if tap.size() >= 2 and (from_pos != Vector3.ZERO or from_rot != Vector3.ZERO):
		tap = tap.duplicate()  # perf-lint: allow alloc once per throw
		tap[0] = [0.0, from_pos, from_rot]  # perf-lint: allow alloc once per throw
	return tap


## Plays a catch ([member Tunables.catch_keys]): the hand snaps forward to meet a returning weapon and gives with it.
func catch() -> void:
	_windup_target = -1.0
	_windup_w = 0.0
	_windup_f = 0.0
	_windup_hold = 0.0
	_start_action(tunables.catch_keys, tunables.catch_seconds)


## A throw's meter, 0 to 1 while it winds up and below 0 when not: the hand draws back past the ear, further
## the fuller the meter ([member Tunables.windup_keys]). A throw still playing plays out under it: the windup eases in on top,
## where cutting the throw snapped the hand to rest in a frame (smoke fire's tap, 0.18 m and 58 degrees).
func set_windup(fraction: float) -> void:
	_windup_target = clampf(fraction, 0.0, 1.0) if is_finite(fraction) and fraction >= 0.0 else -1.0


## Where in the running stride the hand is, 0 to 1 a stride (two steps), for an empty hand to pump against.
func run_phase() -> float:
	return fposmod(_bob_distance * tunables.bob_per_metre * 0.5, 1.0)


## How much of the running stride shows: the sprint blend times the bob's, none of it at the sight.
func run_amount() -> float:
	return _run_shown * (1.0 - _aim)


## How far through the swing or throw playing, 0 to 1; 1 when none is.
func action_fraction() -> float:
	return _action


## Whether a melee swing is playing now: the blade is up in front of the screen, where the HUD must not sit over it.
func swing_playing() -> bool:
	return _action < 1.0 and is_same(_action_keys, tunables.swing_keys)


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


## A charged weapon's draw, 0 to 1. A draw shows at once; a release eases out in [method advance].
func set_charge(fraction: float) -> void:
	_charge_target = clampf(fraction, 0.0, 1.0) if is_finite(fraction) else _charge_target
	_charge = maxf(_charge, _charge_target)


## A held charge's nearness to letting go, 0 to 1; 0 stills the weapon at once.
func set_strain(fraction: float) -> void:
	_strain = clampf(fraction, 0.0, 1.0) if is_finite(fraction) else 0.0


## The shake of a held charge now, in metres. Zero when nothing is held.
func strain_shake() -> Vector3:
	var t := _strain_time
	var moved := Vector3(sin(t * 47.0) + 0.5 * sin(t * 83.0), sin(t * 59.0) + 0.5 * sin(t * 97.0), 0.0)
	return moved * (tunables.strain_shake * _strain_amount() / 1.5)


func _strain_amount() -> float:
	return pow(_strain, 1.7) * lerpf(1.0, 0.4, _aim) * clampf(feel, 0.0, 1.0)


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
	_charge = 0.0
	_charge_target = 0.0
	_strain = 0.0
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
# native-twin: GSSimWeaponPose.offset
func offset(kicked: bool = true) -> Transform3D:
	var pose := _twin()
	return pose.offset(_row, kicked) if pose != null else Transform3D.IDENTITY  # perf-lint: allow dynamic_call the optional library has no script type


## The recoil's share of [method offset], in the weapon's own space ([code]offset() == offset(false) * kick_carry()[/code]): arms carried by it keep their pose on the gun through a shot.
# native-twin: GSSimWeaponPose.kick_carry
func kick_carry() -> Transform3D:
	if is_zero_approx(_kick) and is_zero_approx(_extra_back) and _kick_rotation.is_zero_approx() and is_zero_approx(_extra_pitch):
		return Transform3D.IDENTITY
	var pose := _twin()
	return pose.kick_carry(_row) if pose != null else Transform3D.IDENTITY  # perf-lint: allow dynamic_call the optional library has no script type


## [param angle] (radians) turned so the muzzle swings as far on screen under a lens magnifying [code]1 / share[/code] as the angle did
## unmagnified: a pitch or yaw tips the barrel out of the screen's plane, and the lens magnified a sprint's tip off the screen.
static func lens_turn(angle: float, share: float) -> float:
	if share >= 1.0:
		return angle
	return asin(clampf(sin(angle) * share, -1.0, 1.0))


## Where a scope's lens and reticle sit off the screen's centre, in lens radii (x right, y down):
## a turn or a strafe drags them against the motion, the walk bob and each shot's climb shake them. Scaled by
## mp_vm_scope_sway and mp_vm_scope_shake; zero at rest.
# native-twin: GSSimWeaponPose.scope_offset
func scope_offset() -> Vector2:
	var pose := _twin()
	return pose.scope_offset(_row) if pose != null else Vector2.ZERO  # perf-lint: allow dynamic_call the optional library has no script type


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
