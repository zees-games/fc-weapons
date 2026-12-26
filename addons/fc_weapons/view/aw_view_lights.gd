extends Node
## One view model's watch over the world's lights. Suns light every layer by default, so the gun went silver or near-black as the camera turned: the view layer
## leaves their cull masks (not a view model's own lights: that left those guns on ambient). World lamps do light the gun, so they go on the view layer, all the
## wall-free pass sees. Lights built later get the same: a match's sun comes after the view model and, left out, darkened a gun touching a wall.

const NATIVE := &"GSSimViewLights"

## Off: the watch below runs in script (examples/aw_selftest_lights_native.gd compares the two).
static var native_watch := true

var view_group: StringName
var _bit := 0
## gs-sim's watch, null without the library: then no script runs for the nodes a match adds.
var _native: Object = null


## Every light in the tree now, and each one added from here on, for view layer [param layer].
func sweep(layer: int, group: StringName) -> void:
	var tree := get_tree()
	_bit = 1 << (layer - 1)
	view_group = group
	if _watch_natively(tree, layer):
		return
	if not tree.node_added.is_connected(_on_node_added):
		tree.node_added.connect(_on_node_added)
	for n: Node in tree.root.find_children("*", "Light3D", true, false):  # perf-lint: allow all a once-per-viewmodel walk of the tree
		_keep_off(n.get_instance_id())


## True when gs-sim walks and watches the lights. A script extending this one keeps the script watch, and its overrides.
func _watch_natively(tree: SceneTree, layer: int) -> bool:
	if _native == null:
		if not native_watch or (get_script() as Script).get_base_script() != null or not ClassDB.class_exists(NATIVE):
			return false
		_native = ClassDB.instantiate(NATIVE)
	_native.call(&"sweep", tree, layer, view_group)  # perf-lint: allow all once per view model built
	return true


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
