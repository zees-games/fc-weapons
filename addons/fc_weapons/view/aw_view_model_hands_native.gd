@tool
extends "aw_view_model_hands.gd"

## The hand placement of [code]aw_view_model_hands.gd[/code] through gs-sim's GSSimViewHands: this layer packs the view
## model's fields, and stores and draws the answer. The script layer under it stays the spec, and runs when gs-sim is absent,
## [code]aw_view_stow.gd[/code]'s [code]native_enabled[/code] is off, or a subclass overrides one of [constant HANDS_HOOKS].

const _HooksPath := "res://addons/gs_core/core/gs_native_hooks.gd"
const _BasePath := "res://addons/fc_weapons/view/aw_view_model.gd"
## The methods the native pass answers for: a subclass with its own version of any of them keeps the script pass.
const HANDS_HOOKS: PackedStringArray = ["_place_hands", "_support_hand", "_fore_in_view", "_eased_keep", "_cycle_hand",
	"_bolt_hand", "_turn_bolt_hand", "_grip_works_bolt"]

## The bits, and the sizes of the two rows, as in gs-sim's view_hands.rs.
const _IN_SEQ := 1
const _SEQ_BOLT := 2
const _WORKS_BOLT := 4
const _SLIDE := 8
const _GIVEN := 16
const _HAS_WEAPON := 32
const _PISTOL := 64
const _ARMS_UNDER := 128
const _NUMBERS := 19
const _POINTS := 13
const _ANSWER := 15

var _hands_scripted := false
var _hands_asked := false
var _hand_numbers := PackedFloat64Array()
var _hand_points := PackedVector3Array()


## Whether this view model's hands are placed by gs-sim.
func hands_native() -> bool:
	if not _hands_asked:
		_hands_asked = true
		_hands_scripted = _own_version_of(HANDS_HOOKS, "view model hands")
	return not _hands_scripted and Stow.twin() != null


## Whether a subclass has its own version of any of [param hooks], so its script must run ([param what] names the pass in the log).
# hot-script: asked once per view model and pass
func _own_version_of(hooks: PackedStringArray, what: String) -> bool:
	var base: Script = load(_BasePath)
	if get_script() == base:
		return false
	if not ResourceLoader.exists(_HooksPath):
		return true
	return load(_HooksPath).overridden(self, base, hooks, what)


# native-twin: GSSimViewHands.place
func _place_hands() -> void:
	if _art == null or _aim_node == null:
		return
	if not hands_native():
		super()
		return
	var in_seq := _seq != null and _reload_fraction > 0.0 and _reload_fraction < 1.0
	var flags := _hand_flags(in_seq)
	_pack_numbers(in_seq)
	_pack_points(in_seq, flags)
	var weapon := _weapon.transform if _weapon != null else Transform3D.IDENTITY
	var turned := _weapon.global_transform if _weapon != null and flags & _WORKS_BOLT != 0 else Transform3D.IDENTITY
	var carry := _pose.kick_carry()
	# perf-lint: allow dynamic_call the optional library has no script type
	var placed: Array = Stow.twin().place(flags, _hand_numbers, _hand_points, transform, _animated.transform,  # perf-lint: allow untyped_array one native answer, fifteen mixed values
		_aim_node.transform, _holder.transform, weapon, turned, carry)
	if placed.size() != _ANSWER:
		super()
		return
	_bolt_fwd = placed[10]
	_bolt_up = placed[11]
	_cycle_grip = placed[12]
	_bolt_w = placed[13]
	_keep_eased = placed[14]
	var anchor := _animated
	if placed[8] != null:
		_hands_frame.transform = placed[8]
		anchor = _hands_frame
	_hands_carry = carry
	_hands_anchor = anchor
	var pose := _art.pose if _art.has_model() else &"fists"
	hands_reached.emit(anchor, placed[0], placed[1], pose)
	if _arms == null:
		return
	if placed[9] != null:
		_arms.transform = placed[9]
	_dress_arms(in_seq)
	_arms.reach(placed[4], placed[5], pose, placed[6], placed[7], _grip_radius, _fore_radius)


# hot-script: writes the arms node's own fields, as the script pass does
func _dress_arms(in_seq: bool) -> void:
	_arms.run = _pose.run_amount()
	_arms.run_phase = _pose.run_phase()
	if _arms_cycle_grip:
		_arms.set(&"cycle_grip", _cycle_grip if _cycle_t >= 0.0 else 0.0)  # perf-lint: allow dynamic_call a game's arms subclass may add it; looked up once per arms
		_arms.set(&"bolt_grip", _bolt_w)  # perf-lint: allow dynamic_call same gate as cycle_grip
	_arms.throw_grip = _pose.windup_fraction()
	_arms.support_free = in_seq or (_has_well and not _feeds and _reload_fraction > 0.0 and _reload_fraction < 1.0)


# hot-script: packs the fields the native pass reads
func _hand_flags(in_seq: bool) -> int:
	var works := _grip_works_bolt()
	var slides := _art.cycle_style == &"slide"
	var flags := (_IN_SEQ if in_seq else 0) | (_WORKS_BOLT if works else 0) | (_SLIDE if slides else 0)
	if in_seq and _seq.style == &"bolt":
		flags |= _SEQ_BOLT
	# The reloads' support hand has its own keys (native for a composed one); the rest and the cycle are placed over there.
	var cycles := _cycle_t >= 0.0 and not slides and not works
	if in_seq or (not cycles and _has_well and _reload_fraction > 0.0 and _reload_fraction < 1.0):
		flags |= _GIVEN
	if _weapon != null:
		flags |= _HAS_WEAPON
	if _art.pose == AwWeaponArtTable.POSE_PISTOL:
		flags |= _PISTOL
	if _arms != null and _arms.get_parent() == _animated:
		flags |= _ARMS_UNDER
	return flags


# hot-script: packs the fields the native pass reads
func _pack_numbers(in_seq: bool) -> void:
	if _hand_numbers.size() != _NUMBERS:
		_hand_numbers.resize(_NUMBERS)
	var camera := get_parent() as Camera3D
	_hand_numbers[0] = _aim_fraction
	_hand_numbers[1] = _reload_fraction
	_hand_numbers[2] = _cycle_t
	_hand_numbers[3] = _cycle_wait
	_hand_numbers[4] = _cycle_len
	_hand_numbers[5] = _seq.handle_reach(_reload_fraction) if in_seq else 0.0
	_hand_numbers[6] = _cycle_lift
	_hand_numbers[7] = _art.bolt_lift
	_hand_numbers[8] = _stow_w
	_hand_numbers[9] = camera.fov if camera != null else 0.0
	_hand_numbers[10] = support_screen_margin
	_hand_numbers[11] = _fore_lift
	_hand_numbers[12] = hands_scale
	_hand_numbers[13] = hands_min_distance
	_hand_numbers[14] = hands_min_depth
	_hand_numbers[15] = _art.hands_life if _art.hands_life > 0.0 else _art.world_scale
	_hand_numbers[16] = _keep_eased
	_hand_numbers[17] = get_process_delta_time()
	_hand_numbers[18] = _cycle_grip


# hot-script: packs the fields the native pass reads
func _pack_points(in_seq: bool, flags: int) -> void:
	if _hand_points.size() != _POINTS:
		_hand_points.resize(_POINTS)
	_hand_points[0] = _grip_at
	_hand_points[1] = _fore_at
	_hand_points[2] = _fore_aimed_at
	_hand_points[3] = _art.cycle_at
	_hand_points[4] = _cycle_shift
	_hand_points[5] = _grip_axis
	_hand_points[6] = _fore_axis
	_hand_points[7] = Vector3(_fore_flank.x, _fore_flank.y, 0.0)
	_hand_points[8] = _seq.right_offset(_reload_fraction) if in_seq else Vector3.ZERO
	_hand_points[9] = _support_hand() if flags & _GIVEN != 0 else Vector3.ZERO
	_hand_points[10] = _art.bolt_axis
	_hand_points[11] = _art.bolt_hand_turn
	_hand_points[12] = _art.hand_axis if _art.hand_axis.length() > 0.001 else _art.model_forward
