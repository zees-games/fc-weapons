@tool
extends "aw_view_model_hands.gd"

## Explicit placement for equip and tool calls. The native frame drives the hands directly.
func _place_hands() -> void:
	if _art != null and _aim_node != null:
		Stow.native.drive(self)
