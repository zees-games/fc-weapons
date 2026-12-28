extends RefCounted

## The support hand's keys for a gun fed by hand ([code]_build_feed_keys[/code]), flattened once per weapon so gs-sim's
## GSSimViewHands samples them each frame.

## [param keys] ([time, position, turn] each) as one flat row; empty for no keys.
static func rows(keys: Array) -> PackedFloat64Array:
	var flat := PackedFloat64Array()
	for key: Array in keys:
		var at: Vector3 = key[1]
		var turn: Vector3 = key[2]
		flat.append_array([float(key[0]), at.x, at.y, at.z, turn.x, turn.y, turn.z])
	return flat
