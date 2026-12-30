extends "aw_weapon_pose_internals.gd"

## [AwWeaponPose]'s way into gs-sim's [code]GSSimWeaponPose[/code], which does all the pose's maths: the fields here
## stay the truth, and [code]GSSimPoseFrame[/code] reads and writes them. Without the library the gun is held still.

const NATIVE_CLASS := &"GSSimWeaponPose"

static var _frame: RefCounted = GSNativeHooks.make(&"GSSimPoseFrame", "the first-person gun is held still")
## This pose's native half; null without the library. It holds only the tunables and the key tables.
var _native: RefCounted = null
var _native_asked := false
## What the twin was last given: the tunables and their revision, and the key tables by identity.
var _sent_tunables: RefCounted = null
var _sent_revision := -1
var _sent_keys: Array[Array] = [[], [], [], [], [], []]


## The twin, brought up to date; null without the library.
func _twin() -> RefCounted:
	if not _native_asked:
		_native_asked = true
		_native = _make_twin()
	if _native == null:
		return null
	_send_tables()
	return _native


# hot-script: asked once per pose
func _make_twin() -> RefCounted:
	if not ClassDB.class_exists(NATIVE_CLASS):
		return null
	return ClassDB.instantiate(NATIVE_CLASS)


## Hands over the tunables and key tables that changed. A table edited in place is not seen: assign it again.
func _send_tables() -> void:
	var t := tunables
	if not is_same(t, _sent_tunables) or t.revision != _sent_revision:
		_sent_tunables = t
		_sent_revision = t.revision
		_native.set_tunables(t.row())  # perf-lint: allow dynamic_call the optional library has no script type
		_send_keys(0, t.draw_keys)
		_send_keys(1, t.holster_keys)
		_send_keys(2, t.inspect_keys)
		_send_keys(3, t.reload_keys)
		_send_keys(4, t.windup_keys)
	if not is_same(_action_keys, _sent_keys[5]):
		_send_keys(5, _action_keys)


## A table with a row that is not [time, Vector3, Vector3] is sent empty: it moves nothing.
# hot-script: runs only when a table changed
func _send_keys(table: int, keys: Array) -> void:  # perf-lint: allow untyped_array key rows mix a float and Vectors
	if is_same(keys, _sent_keys[table]):
		return
	_sent_keys[table] = keys
	var rows := PackedFloat64Array()
	for key: Variant in keys:
		if not (key is Array and key.size() >= 3 and (key[0] is float or key[0] is int) \
				and key[1] is Vector3 and key[2] is Vector3):
			rows.clear()
			break
		var pos: Vector3 = key[1]
		var rot: Vector3 = key[2]
		rows.append_array([float(key[0]), pos.x, pos.y, pos.z, rot.x, rot.y, rot.z])
	_native.set_keys(table, rows)  # perf-lint: allow dynamic_call the optional library has no script type
