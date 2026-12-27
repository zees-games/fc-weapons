@tool
extends "aw_view_model_cycle.gd"

## The weapon cycle, run by gs-sim's GSSimWeaponCycle: the stroke, the drawn part and the gun's cant. Without the library
## the part stays home and the cycle ends at once. A subclass may still override any method here.

const CYCLE_CLASS := &"GSSimWeaponCycle"

static var _cycle_twin: Object = ClassDB.instantiate(CYCLE_CLASS) if ClassDB.class_exists(CYCLE_CLASS) else null

var _cycle_points: PackedVector3Array = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _cycle_part: Node3D = null


# native-twin: GSSimWeaponCycle.work
func _advance_cycle(delta: float) -> void:
	if _cycle_t < 0.0:
		return
	if _seq != null or _art == null or _cycle_twin == null:
		_end_cycle()
		return
	_cycle_t += delta
	var f := (_cycle_t - _cycle_wait) / _cycle_len
	# perf-lint: allow dynamic_call the optional library has no script type
	var s: PackedFloat64Array = _cycle_twin.work(_art.cycle_style, _art.bolt_lift, _grip_works_bolt(), f, _cycle_heard)
	_set_bolt(s[0], s[1])
	if s[2] >= 0.0:
		_cycle_cant = s[2]
	if s[3] >= 0.0:
		_cycle_heard = int(s[3]) + 1
		cycle_cue.emit(CYCLE_CUES[_art.cycle_style][int(s[3])], -3.0)
	if f >= 1.0:
		_end_cycle()


## Draws [member AwWeaponVisual.bolt_node] [param back] (0..1) of [member AwWeaponVisual.bolt_travel] toward the stock, turned
## [param lift] (0..1; below 0: up whenever back) about [member AwWeaponVisual.bolt_pivot]; the handle's motion goes to [member _cycle_shift].
# native-twin: GSSimWeaponCycle.draw_part
func _set_bolt(back: float, lift: float = -1.0) -> void:
	back = maxf(back, _bolt_hold)
	if _cycle_twin == null or _art == null or _art.bolt_node == &"" or _art.bolt_travel <= 0.0 or not is_instance_valid(_weapon):
		return
	if not is_instance_valid(_cycle_part):
		_cycle_part = null
	# perf-lint: allow dynamic_call the optional library has no script type
	_cycle_part = _cycle_twin.worked_part(_weapon, _cycle_part, _art.bolt_node)
	var part := _cycle_part
	if part == null:
		return
	if not part.has_meta(&"aw_bolt_rest"):
		part.set_meta(&"aw_bolt_rest", part.transform)
	_cycle_points[0] = _art.bolt_axis
	_cycle_points[1] = _art.bolt_pivot
	_cycle_points[2] = _art.cycle_at
	# perf-lint: allow dynamic_call the optional library has no script type
	_cycle_shift = _cycle_twin.draw_part(part, _holder, part.get_meta(&"aw_bolt_rest"), _cycle_points, _art.bolt_travel, _art.bolt_lift, back, lift)
	_cycle_back = clampf(back, 0.0, 1.0)
	_cycle_lift = clampf(_cycle_back * 4.0 if lift < 0.0 else lift, 0.0, 1.0) if _art.bolt_lift != 0.0 else 0.0


## While a lifted bolt or a pump is worked the gun is rolled or dipped toward the eye, so the handle and the port read.
# native-twin: GSSimWeaponCycle.cant
func _apply_cycle_cant() -> void:
	if _cycle_twin == null or _aim_node == null or _cycle_cant <= 0.001 or _art == null or _aim_fraction > 0.0:
		return
	var pump := _art.cycle_style == &"pump"
	if _art.bolt_lift == 0.0 and not pump:
		return
	# perf-lint: allow dynamic_call the optional library has no script type
	_aim_node.transform = _cycle_twin.cant(pump, _cycle_cant, _art.view_transform().origin, _aim_node.transform)
