@tool
extends "aw_view_model_materials.gd"

## The bolt, pump or slide of AwViewModel: the cycle it works after a shot, and drawing that part at any point of its stroke.

## How far a lifted bolt's gun is rolled toward the eye at the middle of its stroke, degrees.
const CYCLE_CANT_DEGREES := 20.0
## Where the gun is brought, in the view's space, at the middle of a lifted bolt's stroke: nearer the eye and a little in, so the
## receiver and the handle fill enough of the frame to read lifting, drawing back, pushing home and turning down (FC judge D4).
const CYCLE_PRESENT := Vector3(-0.14, 0.07, 0.34)
## A pump's rack: the gun dips a little, down and out the way the fore-end slides, only while it is back, so the fore-end and
## glove travel across the frame. Never rolled or tilted: that hides the stroke or, summed with the kick, reads as the gun
## flung 40 degrees up. A deep dip held all cycle reads as a second toy-sized pose. See viewarms_pump and PUMP_YAW_DEG.
const PUMP_PRESENT := Vector3(0.08, -0.07, 0.03)
## The dip alone moves the fore-end under the 18% of screen a 4 fps frame catches, so the rack also yaws the muzzle out to the
## gun's side while the fore-end is back (fore-end 18%, barrel 11 degrees). The depth stretch nearly doubles a yaw on screen,
## and a yaw toward the middle cancels the slide; a yaw never lifts the muzzle (the fling is pitch and roll).
const PUMP_YAW_DEG := -6.0



## The cycle a bolt, pump or slide gun works after a shot ([member AwWeaponVisual.cycle_style]): seconds since the shot, -1 when none
## runs. It waits a beat for the recoil, works the part back, holds, and closes it, all inside the fire interval so the gun is
## ready again as the next shot is. A reload cuts it short.
func _start_cycle(interval: float) -> void:
	if _art == null or _art.cycle_style == &"" or _art.cycle_time <= 0.0 or _art.bolt_node == &"" or _seq != null:
		return
	var gap := interval if interval > 0.0 else _art.cycle_time + CYCLE_WAIT
	if _art.cycle_style == &"slide":
		# A slide is blown back by the shot itself: no beat for the recoil, home before the next round.
		_cycle_wait = 0.0
		_cycle_len = maxf(minf(_art.cycle_time, gap * 0.8), 0.03)
	else:
		_cycle_wait = minf(CYCLE_WAIT, gap * 0.25)
		_cycle_len = maxf(minf(_art.cycle_time, gap - _cycle_wait - 0.02), 0.05)
	_cycle_t = 0.0
	_cycle_heard = 0


# native-twin: GSSimWeaponCycle.stroke
func _advance_cycle(delta: float) -> void:
	if _cycle_t < 0.0:
		return
	if _seq != null or _art == null:
		_end_cycle()
		return
	_cycle_t += delta
	var f := (_cycle_t - _cycle_wait) / _cycle_len
	if _art.cycle_style == &"slide":
		_set_bolt(slide_back(f), 0.0)
	elif _art.bolt_lift != 0.0:
		var stroke := lifted_stroke(_stroke_f(f))
		_set_bolt(stroke.y, stroke.x)
		_cycle_cant = sin(PI * clampf(f, 0.0, 1.0))
	elif _art.cycle_style == &"pump":
		# The gun dips only while the fore-end is back (rm16 shotgun D1: held over the whole cycle it read as a second pose).
		var back := pump_back(f)
		_set_bolt(back)
		_cycle_cant = back
	else:
		_set_bolt(cycle_back(f))
	if CYCLE_CUES.has(_art.cycle_style):
		if _cycle_heard == 0 and f >= 0.0:
			_cycle_heard = 1
			cycle_cue.emit(CYCLE_CUES[_art.cycle_style][0], -3.0)
		elif _cycle_heard == 1 and _stroke_f(f) >= (PUMP_SPLIT[1] if _art.cycle_style == &"pump" else CYCLE_SPLIT[1]):
			_cycle_heard = 2
			cycle_cue.emit(CYCLE_CUES[_art.cycle_style][1], -3.0)
	if f >= 1.0:
		_end_cycle()


func _end_cycle() -> void:
	_cycle_t = -1.0
	_cycle_back = 0.0
	_cycle_shift = Vector3.ZERO
	_cycle_lift = 0.0
	_cycle_cant = 0.0
	_bolt_w = 0.0


## The least [method _set_bolt] draws the bolt back: 1 while a gun that locks open is empty (aw_view_model_last_shot.gd).
var _bolt_hold := 0.0

## The share of a grenade's cook by which the hand is all the way back.
const COOK_COCKED_AT := 0.1


## Draws [member AwWeaponVisual.bolt_node] [param back] (0..1) of [member AwWeaponVisual.bolt_travel] toward the stock, turned
## [param lift] (0..1; below 0: up whenever back) about [member AwWeaponVisual.bolt_pivot]; the handle's motion goes to [member _cycle_shift].
# native-twin: GSSimWeaponCycle.draw_part
func _set_bolt(back: float, lift: float = -1.0) -> void:
	back = maxf(back, _bolt_hold)
	if _art == null or _art.bolt_node == &"" or _art.bolt_travel <= 0.0 or not is_instance_valid(_weapon):
		return
	var bolt := _weapon.find_child(String(_worked), true, false) as Node3D
	if bolt == null:
		return
	if not bolt.has_meta(&"aw_bolt_rest"):
		bolt.set_meta(&"aw_bolt_rest", bolt.transform)
	var rest: Transform3D = bolt.get_meta(&"aw_bolt_rest")
	back = clampf(back, 0.0, 1.0)
	lift = clampf(back * 4.0 if lift < 0.0 else lift, 0.0, 1.0)
	var moved := rest.translated(_art.bolt_axis * (_art.bolt_travel * back))
	if _art.bolt_lift != 0.0 and lift > 0.0:
		var turn := Transform3D(Basis(_art.bolt_axis.normalized(), deg_to_rad(_art.bolt_lift * lift)), Vector3.ZERO)
		var pivot := Transform3D(Basis.IDENTITY, _art.bolt_pivot)
		moved = pivot * turn * pivot.affine_inverse() * moved
	bolt.transform = moved
	_cycle_back = back
	_cycle_lift = lift if _art.bolt_lift != 0.0 else 0.0
	_cycle_shift = _shift_of(bolt, moved * rest.affine_inverse() * _art.cycle_at - _art.cycle_at)


## [method _set_bolt]'s [param moved] (the handle's move in the bolt's parent's space) taken through the parents up to the holder.
# native-twin: GSSimWeaponCycle.draw_part
func _shift_of(bolt: Node3D, moved: Vector3) -> Vector3:
	var parent := bolt.get_parent() as Node3D
	var world := parent.global_transform.basis * moved
	return _holder.transform.basis * (_holder.global_transform.basis.inverse() * world)


## While a lifted bolt is worked the gun is rolled toward the eye about its grip (CYCLE_CANT_DEGREES at the stroke's middle), so the
## handle, the port and the case read in the frame instead of a gun that only shakes.
# native-twin: GSSimWeaponCycle.cant
func _apply_cycle_cant() -> void:
	if _aim_node == null or _cycle_cant <= 0.001 or _art == null or _aim_fraction > 0.0:
		return
	var pump := _art.cycle_style == &"pump"
	if _art.bolt_lift == 0.0 and not pump:
		return
	var turn := Basis(Vector3.UP, deg_to_rad(PUMP_YAW_DEG * _cycle_cant)) if pump else Basis(Vector3.BACK, deg_to_rad(CYCLE_CANT_DEGREES * _cycle_cant))
	var about := _art.view_transform().origin
	var present := PUMP_PRESENT if pump else CYCLE_PRESENT
	_aim_node.transform = Transform3D(turn, about - turn * about + present * _cycle_cant) * _aim_node.transform
