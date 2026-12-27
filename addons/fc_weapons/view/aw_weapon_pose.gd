class_name AwWeaponPose
extends "aw_weapon_pose_native.gd"

## Where a first-person weapon sits this frame: sway, bob, recoil, deploy, reload and charge, as one transform.
## Pure arithmetic with no Node, viewport or clock, so a headless suite can assert it settles, never makes a NaN and returns to where it started.
## Not part of the netcode contract: it runs on render frames and never writes to anything the simulation reads.

## The most the drawn kick moves a gun held at the sight, degrees and metres (GSSimWeaponPose's twin): the camera's recoil moves the aim.
const ADS_KICK_PITCH := 1.2
const ADS_KICK_YAW := 0.6
const ADS_KICK_ROLL := 1.5
const ADS_KICK_BACK := 0.008
const ADS_KICK_CAP := Vector3(ADS_KICK_PITCH, ADS_KICK_YAW, ADS_KICK_ROLL) * (PI / 180.0)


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
	var twin := _twin()
	if twin != null:
		_take_state(twin.advance(_row, delta, look_delta, speed, on_floor, crouched, strafe))  # perf-lint: allow dynamic_call the optional library has no script type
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
	_charge = lerpf(_charge, _charge_target, _smoothing(step, tunables.charge_release)) if _charge > _charge_target else _charge_target
	_ready_w += (_deploy - _ready_w) * _smoothing(step, AwReadyHold.EASE_RATE)
	# The shake quickens as well as grows.
	if _strain > 0.0:
		_strain_time = fposmod(_strain_time + step * (1.0 + _strain), TAU * 100.0)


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


## The sprint carry that shows. A player may aim while sprinting, and a carried gun at the sight turns the sight picture off the crosshair.
func _carry() -> float:
	return _sprint * (1.0 - _aim)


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


## The same shake's turn, in degrees of pitch, yaw and roll.
func strain_twist() -> Vector3:
	var t := _strain_time
	var turned := Vector3(sin(t * 53.0), sin(t * 71.0 + 1.0), sin(t * 43.0 + 2.0))
	return turned * (tunables.strain_shake_degrees * _strain_amount())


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
	var twin := _twin()
	if twin != null:
		return twin.offset(_row, kicked)  # perf-lint: allow dynamic_call the optional library has no script type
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
	# The charge draw pulls the gun back at the hip only: aimed, it slid a scope's housing into the eye until its tube filled the screen.
	var back := (_kick + _extra_back) * maxf(0.0, rules.kick) * float(kicked)
	var position := Vector3(
		_sway.x * rules.sway * steady_x + trail * trail_kept,
		_sway.y * rules.sway * steady - _landing * rules.landing,
		lerpf(back, back / (1.0 + absf(back) / ADS_KICK_BACK), _aim) + _charge * tunables.charge_pull * (1.0 - _aim)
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

	_sum_keys(holstered)
	var keyed_pos := _keyed_pos
	var keyed_rot := _keyed_rot
	# Idle breath: the weapon drifts slowly at the hip (a see-through lens shows the world moving behind it); aiming hands it to the view.
	var stance := clampf(_ready_w, 0.0, 1.0) * (1.0 - _sprint) * (1.0 - _aim)
	var drift: Vector2 = breath() * lerpf(1.0, tunables.ready_breath, stance) * (1.0 - _aim) * clampf(rules.sway, 0.0, 2.0) * maxf(0.0, feel)
	var acted: Vector3 = keyed_rot + tunables.ready_rotation * stance + tunables.sprint_rotation * _carry() + Vector3(drift.y, drift.x, 0.0) * Breath.HIP_DEGREES
	# A strafe right drags the muzzle left (positive yaw, about the grip).
	acted.y += _strafe * tunables.strafe_yaw * carried * _strafe_rule(&"tilt", rules.strafe_tilt) * _strafe_rule(&"yaw", rules.strafe_yaw) * strafe_hold
	acted.z += sin(_bob_distance * tunables.bob_per_metre * PI) * tunables.sprint_bob_roll * _carry() * _bob_amount
	# The walk's turn: the same figure of eight as the bob's travel, in degrees. Muzzle dips as the weight lands, the gun rolls with the sway.
	if tunables.bob_amount > 0.0:
		var stepped := bob / tunables.bob_amount
		acted.x -= stepped.y * 2.0 * tunables.bob_pitch * bob_kept
		acted.z += stepped.x / maxf(0.1, tunables.bob_lateral) * tunables.bob_roll * steady_x
	position += keyed_pos + tunables.ready_offset * stance + tunables.sprint_offset * _carry() + Vector3(drift.x, drift.y, 0.0) * Breath.HIP_REACH
	if _strain > 0.0:
		position += strain_shake()
		acted += strain_twist()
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
	var turned := Vector3(_kick_rotation.x + _extra_pitch, _kick_rotation.y, _kick_rotation.z) * deg_to_rad(held)
	var kick := Basis.from_euler(turned.lerp(turned / (Vector3.ONE + turned.abs() / ADS_KICK_CAP), _aim))
	var about_grip := Transform3D(Basis.IDENTITY, pivot) * Transform3D(hand * kick, Vector3.ZERO) * Transform3D(Basis.IDENTITY, -pivot)

	return Transform3D(basis, position * lens_share) * about_grip


## The recoil's share of [method offset], in the weapon's own space ([code]offset() == offset(false) * kick_carry()[/code]): arms carried by it keep their pose on the gun through a shot.
# native-twin: GSSimWeaponPose.kick_carry
func kick_carry() -> Transform3D:
	if is_zero_approx(_kick) and is_zero_approx(_extra_back) and _kick_rotation.is_zero_approx() and is_zero_approx(_extra_pitch):
		return Transform3D.IDENTITY
	var twin := _twin()
	if twin != null:
		return twin.kick_carry(_row)  # perf-lint: allow dynamic_call the optional library has no script type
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
# native-twin: GSSimWeaponPose.scope_offset
func scope_offset() -> Vector2:
	var twin := _twin()
	if twin != null:
		return twin.scope_offset(_row)  # perf-lint: allow dynamic_call the optional library has no script type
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
