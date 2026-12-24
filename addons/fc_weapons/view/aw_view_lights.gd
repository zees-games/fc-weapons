extends Node
## One view model's watch over the world's lights. The world's suns light every layer by default, so the gun went silver or
## near-black as the camera turned: the view layer comes out of their cull masks (not of a view model's own lights: that left
## those guns on ambient). World lamps do light the gun, so they go on the view layer, which is all the wall-free pass sees.
## Lights built later get the same (a match's sun is built after the view model): one left out lit the gun in the player's
## camera only, so the gun darkened as it touched a wall.

var view_group: StringName
var _bit := 0


## Every light in the tree now, and each one added from here on, for view layer [param layer].
func sweep(layer: int, group: StringName) -> void:
	var tree := get_tree()
	_bit = 1 << (layer - 1)
	view_group = group
	if not tree.node_added.is_connected(_on_node_added):
		tree.node_added.connect(_on_node_added)
	for n: Node in tree.root.find_children("*", "Light3D", true, false):  # perf-lint: allow all a once-per-viewmodel walk of the tree
		_keep_off(n.get_instance_id())


## Deferred: a view light joins its group after it enters the tree.
# hot-script: one type test per node added to the tree, outside any tick or frame loop
func _on_node_added(node: Node) -> void:
	if node is Light3D:
		_keep_off.call_deferred(node.get_instance_id())


# hot-script: runs once per light, when it is added
func _keep_off(id: int) -> void:
	var light := instance_from_id(id) as Light3D
	if light == null or (light.light_cull_mask & _bit) == 0:
		return
	if light is DirectionalLight3D and not light.is_in_group(view_group):
		light.light_cull_mask &= ~_bit
	else:
		light.layers |= _bit
