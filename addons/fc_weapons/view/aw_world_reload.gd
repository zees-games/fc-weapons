extends Node

## Steps gs-sim's [code]GSSimWorldReload[/code], which plays every third-person reload, once a frame. One node under the
## tree's root; aw_world_model_reload.gd opens and closes the guns.

const NATIVE_CLASS := &"GSSimWorldReload"

## The library's player, or null without the library.
var core: RefCounted = null

static var _shared: Node = null


## The one driver for [param tree]; null without the library.
static func shared(tree: SceneTree) -> Node:
	if _shared != null and is_instance_valid(_shared):
		return _shared
	if tree == null or not ClassDB.class_exists(NATIVE_CLASS):
		return null
	var made: Node = (load("res://addons/fc_weapons/view/aw_world_reload.gd") as GDScript).new()
	made.name = "AwWorldReload"
	made.core = ClassDB.instantiate(NATIVE_CLASS)
	tree.root.add_child.call_deferred(made)
	_shared = made
	return _shared


func _process(delta: float) -> void:  # native-twin: GSSimWorldReload.step
	core.call(&"step", delta)
