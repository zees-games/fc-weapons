extends "aw_weapon_pose_internals.gd"

## [AwWeaponPose]'s way into gs-sim's [code]GSSimWeaponPose[/code]: the fields here stay the truth, and each call hands
## them over as one row of numbers. Off, without the library, or for a script that overrides one of [constant HOOKS],
## the script below in [AwWeaponPose] runs instead and gives the same pose.

const NATIVE_CLASS := &"GSSimWeaponPose"
const HOOKS_PATH := "res://addons/gs_core/core/gs_native_hooks.gd"
const POSE_PATH := "res://addons/fc_weapons/view/aw_weapon_pose.gd"
## What a subclass may override; any one of them keeps its whole pose in script.
const HOOKS: PackedStringArray = [
	"advance", "offset", "kick_carry", "scope_offset", "run_phase", "run_amount", "_carry", "strain_shake",
	"strain_twist", "_strain_amount", "_at_rest_for_inspect", "cancel_inspect", "_advance_inspect", "_advance_sway",
	"_strafe_rule", "_advance_strafe", "_advance_kick", "_cap_pitch", "_critical", "_omega",
	"_compress", "_advance_landing", "_smoothing", "_advance_windup", "_windup_shown", "_windup_sample", "_sum_keys",
	"windup_fraction", "breath", "lens_turn", "sample_field",
]
## The row's length and how much of its front is the state [code]advance[/code] gives back.
const ROW := 65
const STATE := 30

## Off runs every pose in script (a suite compares the two).
static var native_enabled := true

## This pose's native twin; null where it runs in script. It holds only the tunables and the key tables.
var _native: RefCounted = null
var _native_asked := false
var _row := PackedFloat64Array()
var _sent_eye: float = 0.0
## What the twin was last given: the tunables and their revision, and the key tables by identity.
var _sent_tunables: RefCounted = null
var _sent_revision := -1
var _sent_keys: Array[Array] = [[], [], [], [], [], []]
## A key table the native side cannot read keeps this pose in script until it changes.
var _keys_fit: Array[bool] = [true, true, true, true, true, true]


## The twin, brought up to date and with the row filled; null runs the script.
func _twin() -> RefCounted:
	if not native_enabled:
		return null
	if not _native_asked:
		_native_asked = true
		_native = _make_twin()
	if _native == null or not _send_tables():
		return null
	_fill_row()
	return _native


# hot-script: asked once per pose
func _make_twin() -> RefCounted:
	if not ClassDB.class_exists(NATIVE_CLASS):
		return null
	var pose: Script = load(POSE_PATH)
	# gs-core is optional; without it only the plain pose takes the twin.
	if get_script() != pose and (not ResourceLoader.exists(HOOKS_PATH) \
			or load(HOOKS_PATH).overridden(self, pose, HOOKS, "weapon pose")):
		return null
	_row.resize(ROW)
	return ClassDB.instantiate(NATIVE_CLASS)


# native-twin: GSSimWeaponPose.set_sight_eye
func eye_at(z: float) -> Vector3:
	if z != _sent_eye and _native != null and _native.has_method(&"set_sight_eye"):  # perf-lint: allow dynamic_call an older library lacks it
		_sent_eye = z
		_native.set_sight_eye(z)  # perf-lint: allow dynamic_call the optional library has no script type
	return super(z)


## Hands over the tunables and key tables that changed. A table edited in place is not seen: assign it again.
func _send_tables() -> bool:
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
	return not _keys_fit.has(false)


# hot-script: runs only when a table changed
func _send_keys(table: int, keys: Array) -> void:  # perf-lint: allow untyped_array key rows mix a float and Vectors
	if is_same(keys, _sent_keys[table]):
		return
	_sent_keys[table] = keys
	var rows := PackedFloat64Array()
	for key: Variant in keys:
		if not (key is Array and key.size() >= 3 and (key[0] is float or key[0] is int) \
				and key[1] is Vector3 and key[2] is Vector3):
			_keys_fit[table] = false
			return
		var pos: Vector3 = key[1]
		var rot: Vector3 = key[2]
		rows.append_array([float(key[0]), pos.x, pos.y, pos.z, rot.x, rot.y, rot.z])
	_keys_fit[table] = true
	_native.set_keys(table, rows)  # perf-lint: allow dynamic_call the optional library has no script type


## State first (what [method _take_state] reads back), then posture and feel; the order is the native class's.
func _fill_row() -> void:
	_row[0] = _sway.x
	_row[1] = _sway.y
	_row[2] = _roll
	_row[3] = _bob_distance
	_row[4] = _breath_time
	_row[5] = _strafe
	_row[6] = _bob_amount
	_row[7] = _ready_w
	_row[8] = _run_shown
	_row[9] = _kick
	_row[10] = _kick_velocity
	_row[11] = _kick_rotation.x
	_row[12] = _kick_rotation.y
	_row[13] = _kick_rotation.z
	_row[14] = _kick_rotation_velocity.x
	_row[15] = _kick_rotation_velocity.y
	_row[16] = _kick_rotation_velocity.z
	_row[17] = _extra_pitch
	_row[18] = _extra_pitch_velocity
	_row[19] = _extra_back
	_row[20] = _extra_back_velocity
	_row[21] = _inspect
	_row[22] = _inspect_weight
	_row[23] = _charge
	_row[24] = _strain_time
	_row[25] = _landing
	_row[26] = _action
	_row[27] = _windup_f
	_row[28] = _windup_w
	_row[29] = _windup_hold
	_fill_posture()


func _fill_posture() -> void:
	_row[30] = _deploy
	_row[31] = float(_holstering)
	_row[32] = _reload
	_row[33] = _charge_target
	_row[34] = _strain
	_row[35] = _action_seconds
	_row[36] = _aim
	_row[37] = _sprint
	_row[38] = _windup_target
	_row[39] = weight
	_row[40] = fire_interval
	_row[41] = feel
	_row[42] = float(breathing)
	_row[43] = aim_sway_scale
	_row[44] = lens_share
	_row[45] = aim_shift.x
	_row[46] = aim_shift.y
	_row[47] = aim_shift.z
	_row[48] = pivot.x
	_row[49] = pivot.y
	_row[50] = pivot.z
	var r := rules
	_row[51] = _strafe_rule(&"tilt", r.strafe_tilt)
	_row[52] = _strafe_rule(&"yaw", r.strafe_yaw)
	_row[53] = _strafe_rule(&"aimed", r.strafe_aimed)
	_row[54] = _strafe_rule(&"response", r.strafe_response)
	_row[55] = r.sway
	_row[56] = r.bob
	_row[57] = r.landing
	_row[58] = r.aim_steadiness
	_row[59] = r.ads_kick
	_row[60] = r.ads_strafe
	_row[61] = r.ads_bob
	_row[62] = r.scope_sway
	_row[63] = r.scope_shake
	_row[64] = r.kick


func _take_state(s: PackedFloat64Array) -> void:
	_sway = Vector2(s[0], s[1])
	_roll = s[2]
	_bob_distance = s[3]
	_breath_time = s[4]
	_strafe = s[5]
	_bob_amount = s[6]
	_ready_w = s[7]
	_run_shown = s[8]
	_kick = s[9]
	_kick_velocity = s[10]
	_kick_rotation = Vector3(s[11], s[12], s[13])
	_kick_rotation_velocity = Vector3(s[14], s[15], s[16])
	_extra_pitch = s[17]
	_extra_pitch_velocity = s[18]
	_extra_back = s[19]
	_extra_back_velocity = s[20]
	_inspect = s[21]
	_inspect_weight = s[22]
	_charge = s[23]
	_strain_time = s[24]
	_landing = s[25]
	_action = s[26]
	_windup_f = s[27]
	_windup_w = s[28]
	_windup_hold = s[29]
