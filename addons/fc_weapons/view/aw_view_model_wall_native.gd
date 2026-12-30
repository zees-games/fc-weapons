@tool
extends "aw_view_model_wall.gd"

## The wall push, worked by gs-sim's GSSimViewModelFrame over GSSimViewPush: this layer keeps the spring's state in
## [AwWallSlam]. A subclass may override [method _advance_wall]. Without the library the gun is not pushed off walls.


## Whether this view model's wall push is worked by gs-sim.
func wall_native() -> bool:
	return _pusher != null


# native-twin: GSSimViewModelFrame.wall
func _advance_wall(delta: float) -> void:
	if _frame != null:
		_frame.wall(self, delta)  # perf-lint: allow dynamic_call one native call does the whole step
