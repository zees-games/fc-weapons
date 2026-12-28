@tool
extends "aw_view_model_materials.gd"

## The bolt, pump or slide of AwViewModel: the cycle it works after a shot, and drawing that part at any point of its stroke.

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
