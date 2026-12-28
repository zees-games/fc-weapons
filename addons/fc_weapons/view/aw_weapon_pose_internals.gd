extends "aw_weapon_pose_state.gd"

## [AwWeaponPose]'s sway, strafe, bob, kick, landing and windup springs, split out to keep each file small.


## The gun's own strafe value when its profile sets one, else the server's.
func _strafe_rule(key: StringName, fallback: float) -> float:
	return float(gun_strafe.get(key, fallback))


## The recoil spring's natural frequency for this weapon.
func _omega() -> float:
	var rate := 1.0
	if fire_interval > 0.0:
		rate = clampf(tunables.kick_rate_ref / fire_interval, 1.0, maxf(1.0, tunables.kick_rate_max))
	return maxf(1.0, tunables.kick_response) * rate / sqrt(clampf(weight, 0.5, 4.0))


## The recoil curve: linear for small recoil, flattening for large.
func _compress(r: float) -> float:
	return r / (1.0 + r * maxf(0.0, tunables.kick_knee))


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
