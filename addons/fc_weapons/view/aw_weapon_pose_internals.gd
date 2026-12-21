extends "aw_weapon_pose_state.gd"

## [AwWeaponPose]'s sway, strafe, bob, kick, landing and windup springs, split out to keep each file small.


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
		target = pow(clampf(ground / maxf(0.1, tunables.bob_reference), 0.0, 1.0), maxf(0.05, tunables.bob_walk_curve))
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
	scale *= lerpf(1.0, tunables.sprint_bob, _sprint * (1.0 - _aim))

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
	_cap_pitch()


## Holds the drawn climb (kick plus minimum lift) under [member Tunables.kick_max]; a spring
## still pushing past it is stopped there, so the weapon settles from the cap, not beyond it.
func _cap_pitch() -> void:
	var most := tunables.kick_max
	if most <= 0.0:
		return
	if _kick_rotation.x > most:
		_kick_rotation.x = most
		_kick_rotation_velocity.x = minf(_kick_rotation_velocity.x, 0.0)
	var room := maxf(0.0, most - maxf(0.0, _kick_rotation.x))
	if _extra_pitch > room:
		_extra_pitch = room
		_extra_pitch_velocity = minf(_extra_pitch_velocity, 0.0)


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


## How far the windup is drawn as shown, 0 to 1 (its blend times the meter's share).
func windup_fraction() -> float:
	return _windup_shown() * lerpf(tunables.windup_start, 1.0, clampf(_windup_f, 0.0, 1.0))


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

## Sums the authored keys playing (draw, reload, action, inspect, windup) into [member _keyed_pos] and [member _keyed_rot]; [param holstered] is how far from drawn the weapon is.
func _sum_keys(holstered: float) -> void:
	# The authored half: the draw and the reload, both turned about the grip like the kick.
	# A rotation about this transform's origin is a rotation about the camera, which swings
	# the whole gun across the screen rather than turning it in the hand.
	var deploy_keys: Array = tunables.holster_keys if _holstering and tunables.holster_keys.size() >= 2 \
		else tunables.draw_keys
	# Summed field by field, so a frame with nothing authored playing allocates no [position, rotation] pairs.
	_keyed_pos = Vector3.ZERO
	_keyed_rot = Vector3.ZERO
	if holstered > 0.0:
		_keyed_pos += sample_field(deploy_keys, _deploy, 1)
		_keyed_rot += sample_field(deploy_keys, _deploy, 2)
	if _reload > 0.0:
		_keyed_pos += sample_field(tunables.reload_keys, _reload, 1)
		_keyed_rot += sample_field(tunables.reload_keys, _reload, 2)
	if _action < 1.0:
		_keyed_pos += sample_field(_action_keys, _action, 1)
		_keyed_rot += sample_field(_action_keys, _action, 2)
	var shown := clampf(_inspect_weight, 0.0, 1.0)
	shown = shown * shown * (3.0 - 2.0 * shown)
	if _inspect < 1.0:
		_keyed_pos += sample_field(tunables.inspect_keys, _inspect, 1) * shown
		_keyed_rot += sample_field(tunables.inspect_keys, _inspect, 2) * shown
	var wound_shown := _windup_shown()
	if wound_shown > 0.0:
		var wound_t := lerpf(tunables.windup_start, 1.0, clampf(_windup_f, 0.0, 1.0))
		_keyed_pos += sample_field(tunables.windup_keys, wound_t, 1) * wound_shown
		_keyed_rot += sample_field(tunables.windup_keys, wound_t, 2) * wound_shown
