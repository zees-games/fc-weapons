extends RefCounted

## A view model's light watch in gs-sim (GSSimViewLights) against the script one, each on a layer of its own: the
## world's lights, the view's own and ones added later must end up the same on both layers.

const SECTION := "gs-sim's light watch gives the script's answers"
const CLASS := &"GSSimViewLights"
const ViewLights := preload("res://addons/fc_weapons/view/aw_view_lights.gd")
const SCRIPT_LAYER := 17
const NATIVE_LAYER := 18
const GROUP := &"aw_selftest_view_light"

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	if not ClassDB.class_exists(CLASS):
		return
	suite._begin(SECTION)
	var was: bool = ViewLights.native_watch
	var lights: Array[Light3D] = _add_lights()
	var watches: Array[ViewLights] = []
	for i: int in 2:
		var watch := ViewLights.new()
		suite.add_child(watch)
		ViewLights.native_watch = i == 1
		watch.sweep(NATIVE_LAYER if i == 1 else SCRIPT_LAYER, GROUP)
		watches.append(watch)
	ViewLights.native_watch = was
	suite._check("one watch runs in script and one in gs-sim", watches[0]._native == null and watches[1]._native != null)
	lights.append_array(_add_lights())
	for _i: int in 2:
		await suite.get_tree().process_frame
	var want: Array[String] = ["off", "on", "on"]  # sun, own sun, lamp
	var apart := ""
	for i: int in lights.size():
		var by_script := _answer(lights[i], SCRIPT_LAYER)
		var by_native := _answer(lights[i], NATIVE_LAYER)
		if by_script != by_native or by_script != want[i % 3]:
			apart += " light %d (want %s): script %s, gs-sim %s" % [i, want[i % 3], by_script, by_native]
	suite._check("both give every light the same place, before and after the sweep%s" % apart, apart == "")
	for watch: ViewLights in watches:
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
