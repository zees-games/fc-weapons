extends RefCounted

## The support hand's keys for a gun fed by hand ([code]_build_feed_keys[/code]), flattened once per weapon so gs-sim's
## GSSimViewReload samples them each frame. Without the library the hand stays at the origin of its space.

const NATIVE_CLASS := &"GSSimViewReload"
const NATIVE_METHOD := &"feed_hand"

static var _sampler: Object = ClassDB.instantiate(NATIVE_CLASS) if ClassDB.class_has_method(NATIVE_CLASS, NATIVE_METHOD) else null


## [param keys] ([time, position, turn] each) as one flat row; empty for no keys.
static func rows(keys: Array) -> PackedFloat64Array:
	var flat := PackedFloat64Array()
	for key: Array in keys:
		var at: Vector3 = key[1]
		var turn: Vector3 = key[2]
		flat.append_array([float(key[0]), at.x, at.y, at.z, turn.x, turn.y, turn.z])
	return flat


## Where the hand is at [param t] (0 to 1) of the reload; [param flat] is [method rows] of the weapon's keys.
# native-twin: GSSimViewReload.feed_hand
static func hand(flat: PackedFloat64Array, t: float) -> Vector3:
	return _sampler.feed_hand(flat, t) if _sampler != null else Vector3.ZERO  # perf-lint: allow dynamic_call the optional library has no script type
