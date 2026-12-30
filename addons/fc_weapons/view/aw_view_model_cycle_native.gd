@tool
extends "aw_view_model_cycle.gd"

## The weapon cycle, run by gs-sim's GSSimViewModelFrame: the stroke, the drawn part and the gun's cant. Without the library
## the part stays home and the cycle ends at once. A subclass may still override any method here.

var _cycle_part: Node3D = null


# native-twin: GSSimViewModelFrame.cycle
func _advance_cycle(delta: float) -> void:
	if _frame != null:
		_frame.cycle(self, delta)  # perf-lint: allow dynamic_call one native call does the whole step
	elif _cycle_t >= 0.0:
		_end_cycle()


## Draws [member AwWeaponVisual.bolt_node] [param back] (0..1) of [member AwWeaponVisual.bolt_travel] toward the stock, turned
## [param lift] (0..1; below 0: up whenever back) about [member AwWeaponVisual.bolt_pivot]; the handle's motion goes to [member _cycle_shift].
# native-twin: GSSimViewModelFrame.set_bolt
func _set_bolt(back: float, lift: float = -1.0) -> void:
	if _frame != null:
		_frame.set_bolt(self, back, lift)  # perf-lint: allow dynamic_call one native call does the whole step
