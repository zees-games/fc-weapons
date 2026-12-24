extends RefCounted

## The support hand's keys for a gun fed by hand ([code]_build_feed_keys[/code]), flattened once per weapon so gs-sim's
## GSSimViewReload samples them each frame; the script sampler runs when gs-sim is absent or [member native_enabled] is off.

const NATIVE_CLASS := &"GSSimViewReload"
const NATIVE_METHOD := &"feed_hand"
## Floats per key: the time, the position and the turn in degrees.
const WIDTH := 7

## Off, the script samples the keys (a check compares the two).
static var native_enabled := true
static var _twin: Object = null
static var _twin_asked := false


## The shared native object, or null: gs-sim is absent, too old, or [member native_enabled] is off.
# hot-script: looks the native class up once, then returns the kept object
static func twin() -> Object:
	if not _twin_asked:
		_twin_asked = true
		_twin = ClassDB.instantiate(NATIVE_CLASS) if ClassDB.class_has_method(NATIVE_CLASS, NATIVE_METHOD) else null
	return _twin if native_enabled else null


## [param keys] ([time, position, turn] each) as one flat row; empty for no keys.
static func rows(keys: Array) -> PackedFloat64Array:
	var flat := PackedFloat64Array()
	for key: Array in keys:
		var at: Vector3 = key[1]
		var turn: Vector3 = key[2]
		flat.append_array([float(key[0]), at.x, at.y, at.z, turn.x, turn.y, turn.z])
	return flat


## Where the hand is at [param t] (0 to 1) of the reload. [param flat] is [method rows] of [param keys].
# native-twin: GSSimViewReload.feed_hand
static func hand(keys: Array, flat: PackedFloat64Array, t: float) -> Vector3:
	var native := twin()
	if native == null or flat.size() != keys.size() * WIDTH:
		return AwWeaponPose.sample_field(keys, t, 1)
	return native.feed_hand(flat, t)  # perf-lint: allow dynamic_call the optional library has no script type
