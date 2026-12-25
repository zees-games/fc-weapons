@tool
extends "aw_view_model_cycle.gd"

## The weapon cycle of [code]aw_view_model_cycle.gd[/code] through gs-sim's GSSimWeaponCycle: the stroke, the drawn part and
## the gun's cant. The script layer stays the spec, and runs when gs-sim is absent, [member cycle_native_enabled] is off, or a
## subclass overrides one of [constant CYCLE_HOOKS].

const CYCLE_CLASS := &"GSSimWeaponCycle"
## The methods the native cycle answers for: a subclass with its own version of any of them keeps the script cycle.
const CYCLE_HOOKS: PackedStringArray = ["_advance_cycle", "_set_bolt", "_shift_of", "_stroke_f", "_grip_works_bolt", "_apply_cycle_cant"]
## The strokes, as gs-sim's weapon_cycle.rs numbers them.
const _STROKE_BOLT := 0
const _STROKE_PUMP := 1
const _STROKE_SLIDE := 2
const _STROKE_LIFTED := 3

## Off, the scripts work the cycle (a check compares the two).
static var cycle_native_enabled := true
static var _cycle_twin: Object = null
static var _cycle_twin_asked := false

var _cycle_scripted := false
var _cycle_asked := false
var _cycle_points := PackedVector3Array()
var _cycle_part: Node3D = null
var _cycle_part_of: Node3D = null


# hot-script: looks the native class up once, then returns the kept object
static func cycle_twin() -> Object:
	if not _cycle_twin_asked:
		_cycle_twin_asked = true
		_cycle_twin = ClassDB.instantiate(CYCLE_CLASS) if ClassDB.class_exists(CYCLE_CLASS) else null
	return _cycle_twin if cycle_native_enabled else null


## Whether this view model's cycle is worked by gs-sim.
func cycle_native() -> bool:
	if not _cycle_asked:
		_cycle_asked = true
		_cycle_points.resize(3)
		_cycle_scripted = _own_version_of(CYCLE_HOOKS, "view model weapon cycle")
	return not _cycle_scripted and cycle_twin() != null


# native-twin: GSSimWeaponCycle.stroke
func _advance_cycle(delta: float) -> void:
	if _cycle_t < 0.0:
		return
	if _seq != null or _art == null or not cycle_native():
		super(delta)
		return
	_cycle_t += delta
	var f := (_cycle_t - _cycle_wait) / _cycle_len
	var style := _stroke_style()
	# perf-lint: allow dynamic_call the optional library has no script type
	var s: PackedFloat64Array = cycle_twin().stroke(style, _grip_works_bolt(), f)
	_set_bolt(s[0], s[1])
	if style == _STROKE_LIFTED or style == _STROKE_PUMP:
		_cycle_cant = s[2]
	if CYCLE_CUES.has(_art.cycle_style):
		_cue_cycle(f, s[3])
	if f >= 1.0:
		_end_cycle()


# hot-script: picks the stroke's number from the weapon's own fields
func _stroke_style() -> int:
	if _art.cycle_style == &"slide":
		return _STROKE_SLIDE
	if _art.bolt_lift != 0.0:
		return _STROKE_LIFTED
	return _STROKE_PUMP if _art.cycle_style == &"pump" else _STROKE_BOLT


# hot-script: sends the cycle's two sounds, once each
func _cue_cycle(f: float, at: float) -> void:
	if _cycle_heard == 0 and f >= 0.0:
		_cycle_heard = 1
		cycle_cue.emit(CYCLE_CUES[_art.cycle_style][0], -3.0)
	elif _cycle_heard == 1 and at >= (PUMP_SPLIT[1] if _art.cycle_style == &"pump" else CYCLE_SPLIT[1]):
		_cycle_heard = 2
		cycle_cue.emit(CYCLE_CUES[_art.cycle_style][1], -3.0)


# native-twin: GSSimWeaponCycle.draw_part
func _set_bolt(back: float, lift: float = -1.0) -> void:
	if not cycle_native():
		super(back, lift)
		return
	back = maxf(back, _bolt_hold)
	if _art == null or _art.bolt_node == &"" or _art.bolt_travel <= 0.0 or not is_instance_valid(_weapon):
		return
	var part := _worked_part()
	if part == null:
		return
	if not part.has_meta(&"aw_bolt_rest"):
		part.set_meta(&"aw_bolt_rest", part.transform)
	_cycle_points[0] = _art.bolt_axis
	_cycle_points[1] = _art.bolt_pivot
	_cycle_points[2] = _art.cycle_at
	# perf-lint: allow dynamic_call the optional library has no script type
	_cycle_shift = cycle_twin().draw_part(part, _holder, part.get_meta(&"aw_bolt_rest"), _cycle_points, _art.bolt_travel, _art.bolt_lift, back, lift)
	_cycle_back = clampf(back, 0.0, 1.0)
	_cycle_lift = clampf(_cycle_back * 4.0 if lift < 0.0 else lift, 0.0, 1.0) if _art.bolt_lift != 0.0 else 0.0


## The held weapon's worked part, searched for again only when the weapon or the part changed.
# hot-script: a kept node, searched for once per weapon
func _worked_part() -> Node3D:
	if is_instance_valid(_cycle_part) and _cycle_part_of == _weapon and _cycle_part.name == _art.bolt_node and _weapon.is_ancestor_of(_cycle_part):
		return _cycle_part
	_cycle_part = _weapon.find_child(String(_art.bolt_node), true, false) as Node3D
	_cycle_part_of = _weapon
	return _cycle_part


# native-twin: GSSimWeaponCycle.cant
func _apply_cycle_cant() -> void:
	if _aim_node == null or _cycle_cant <= 0.001 or _art == null or _aim_fraction > 0.0:
		return
	if not cycle_native():
		super()
		return
	var pump := _art.cycle_style == &"pump"
	if _art.bolt_lift == 0.0 and not pump:
		return
	# perf-lint: allow dynamic_call the optional library has no script type
	_aim_node.transform = cycle_twin().cant(pump, _cycle_cant, _art.view_transform().origin, _aim_node.transform)
