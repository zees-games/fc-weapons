extends RefCounted

## A view model's light watch in gs-sim (GSSimViewLights): the world's lights, the view's own and ones added later all
## end up in their place on the view layer.

const SECTION := "gs-sim's light watch places every light"
const CLASS := &"GSSimViewLights"
const ViewLights := preload("res://addons/fc_weapons/view/aw_view_lights.gd")
const LAYER := 18
const GROUP := &"aw_selftest_view_light"

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	if not ClassDB.class_exists(CLASS):
		return
	suite._begin(SECTION)
	var lights: Array[Light3D] = _add_lights()
	var watch := ViewLights.new()
	suite.add_child(watch)
	watch.sweep(LAYER, GROUP)
	suite._check("the watch runs in gs-sim", watch._native != null)
	lights.append_array(_add_lights())
	for _i: int in 2:
		await suite.get_tree().process_frame
	var want: Array[String] = ["off", "on", "on"]  # sun, own sun, lamp
	var apart := ""
	for i: int in lights.size():
		var got := _answer(lights[i], LAYER)
		if got != want[i % 3]:
			apart += " light %d (want %s): %s" % [i, want[i % 3], got]
	suite._check("every light has its place, before and after the sweep%s" % apart, apart == "")
	watch.free()
	for light: Light3D in lights:
		light.free()
	suite._end()


## A world sun, a sun of the view's own (in the group only once it is in the tree) and a lamp.
func _add_lights() -> Array[Light3D]:
	var out: Array[Light3D] = [DirectionalLight3D.new(), DirectionalLight3D.new(), OmniLight3D.new()]
	for light: Light3D in out:
		light.layers = 1
		light.light_cull_mask = 0xFFFFF
		suite.add_child(light)
	out[1].add_to_group(GROUP)
	return out


## "off": the layer is out of the light's cull mask. "on": it lights the layer and is drawn on it.
func _answer(light: Light3D, layer: int) -> String:
	if (light.light_cull_mask & (1 << (layer - 1))) == 0:
		return "off"
	return "on" if light.get_layer_mask_value(layer) else "untouched"
