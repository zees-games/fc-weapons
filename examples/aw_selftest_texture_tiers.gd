extends RefCounted

## Every model texture has its Low file, and the models follow `texture_quality` live.

const Tiers := preload("res://addons/fc_weapons/art/aw_texture_tiers.gd")
const DIR := "res://addons/fc_weapons"
const LOW_PX := 512


class Store:
	extends RefCounted
	signal changed(key: StringName, value: Variant, why: Variant)
	var value: int = 2

	func get_value(_key: StringName) -> Variant:
		return value

	func pick(next: int) -> void:
		value = next
		changed.emit(&"texture_quality", next, null)


var _host: Node


func _init(host: Node) -> void:
	_host = host


## The checks [method run] adds only where gs-fx has GSFxTextureTiers.
static func expected() -> int:
	return 4 if Tiers.module() != null else 0


func run() -> void:
	run_files()
	if Tiers.module() != null:
		run_follow()


func run_files() -> void:
	var missing: Array[String] = []
	for sub: String in ["models", "attachments"]:
		for file: String in ResourceLoader.list_directory("%s/assets/%s" % [DIR, sub]):
			if not (file.ends_with(".jpg") or file.ends_with(".png")):
				continue
			var texture := load("%s/assets/%s/%s" % [DIR, sub, file]) as Texture2D
			var low := "%s/tiers/low/%s/%s" % [DIR, sub, file]
			if maxi(texture.get_width(), texture.get_height()) > LOW_PX and not ResourceLoader.exists(low):
				missing.append(file)
	_host._check("every weapon and attachment texture over 512 px has a Low file (tools/texture_tiers.py) %s" % [missing], missing.is_empty())


func run_follow() -> void:
	var tiers := Tiers.module()
	var store := Store.new()
	tiers.call(&"reset")
	tiers.call(&"watch", store, null)
	var materials: Array[BaseMaterial3D] = []
	var models: Array[Node] = []
	for file: String in ResourceLoader.list_directory("%s/assets/models" % DIR):
		if not file.ends_with(".glb"):
			continue
		# A fresh read: earlier checks shrank the cached models' textures to 4x4.
		var packed := ResourceLoader.load("%s/assets/models/%s" % [DIR, file], "", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as PackedScene
		var model := packed.instantiate()
		models.append(model)
		Tiers.follow(model)
		for node: Node in model.find_children("*", "MeshInstance3D", true, false):
			var mesh_node := node as MeshInstance3D
			for surface: int in mesh_node.mesh.get_surface_count():
				var material := mesh_node.get_active_material(surface) as BaseMaterial3D
				if material != null and material.albedo_texture != null:
					materials.append(material)
	var shipped := _largest(materials)
	var copy := materials[0].duplicate() as BaseMaterial3D
	Tiers.register(copy)
	materials.append(copy)
	store.pick(0)
	_host._check("Low puts every model and view copy on 512 px or less, live (was %d)" % shipped, shipped > LOW_PX and _largest(materials) <= LOW_PX)
	store.pick(2)
	_host._check("High puts the shipped textures back", _largest(materials) == shipped)
	store.pick(3)
	var ultra := str(tiers.get(&"wanted"))
	store.pick(4)
	_host._check("setting step 3 is Ultra and 4 is Very High", ultra == "ultra" and str(tiers.get(&"wanted")) == "very_high")
	_host._check("a tier with no files above the shipped one keeps the shipped textures", _largest(materials) == shipped)
	for model: Node in models:
		model.free()
	tiers.call(&"reset")


func _largest(materials: Array[BaseMaterial3D]) -> int:
	var out := 0
	for material: BaseMaterial3D in materials:
		for texture: Texture2D in [material.albedo_texture, material.normal_texture, material.roughness_texture, material.metallic_texture]:
			if texture != null and texture.resource_path.begins_with(DIR):
				out = maxi(out, maxi(texture.get_width(), texture.get_height()))
	return out
