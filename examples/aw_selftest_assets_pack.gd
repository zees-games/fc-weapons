extends RefCounted

## The suite's assets-pack section: models come from a mounted pack when the build lacks them. Reports through the suite's
## `_begin`, `_check` and `_end`.

var suite: Node


func _init(host: Node) -> void:
	suite = host


## A build without the models (the web shell) draws them from a mounted pack listed with add_fallback_root.
## The pack is built here with PCKPacker: one box scene, under a synthetic gs-cloud mount; no CDN.
func run() -> void:
	suite._begin("models come from a mounted pack when the build lacks them")
	const ROOT := "res://gs_cloud/aw_synth/1/fc_weapons/assets"
	var path := AwModelCache.ASSETS_BASE + "models/selftest_pack_gun.tscn"
	var outside := "res://aw_selftest_elsewhere/models/selftest_pack_gun.tscn"
	AwModelCache.clear()
	suite._check("the build does not carry the pack's model", not AwModelCache.scene(path).ok and not AwModelCache.exists(path))
	suite._check("a missing model measures as an empty box", AwModelCache.bounds(path).size == Vector3.ZERO)
	var made := _synth(ROOT + "/models/selftest_pack_gun.tscn")
	suite._check("synthetic assets pack mounts", made != "" and ProjectSettings.load_resource_pack(made, false))
	suite._check("mounted but not listed, the model is still missing", not AwModelCache.scene(path).ok)
	AwModelCache.add_fallback_root(ROOT + "/")
	suite._check("listed, the model loads from the pack", AwModelCache.scene(path).ok and AwModelCache.exists(path))
	var model := AwModelCache.instantiate(path)
	suite._check("and instantiates", model != null)
	if model != null:
		model.free()
	suite._check("the empty box measured before is dropped and the model measured", is_equal_approx(AwModelCache.bounds(path).size.x, 0.2))
	suite._check("a path outside the addon's assets is not redirected", not AwModelCache.exists(outside))
	AwModelCache.remove_fallback_root(ROOT)
	suite._check("unlisted again, the model is gone and the list empty", not AwModelCache.exists(path) and AwModelCache.fallback_roots().is_empty())
	AwModelCache.clear()
	suite._end()


## True when the carbine's albedo is one dark neutral paint. The source's tan desert paint with large dark blotches read as
## stone in game (luminance spread 19 at 64 px, red 20 over blue; repainted: 7 and -3, tools/carbine_parkerize.py).
static func carbine_is_black() -> bool:
	var image := Image.new()
	var bytes := FileAccess.get_file_as_bytes("res://addons/fc_weapons/assets/models/carbine_material_baseColor.jpg")
	if bytes.is_empty() or image.load_jpg_from_buffer(bytes) != OK:
		return false
	image.resize(64, 64, Image.INTERPOLATE_TRILINEAR)
	var sum := 0.0
	var squares := 0.0
	var warmth := 0.0
	for y in 64:
		for x in 64:
			var color := image.get_pixel(x, y)
			var light := 255.0 * color.get_luminance()
			sum += light
			squares += light * light
			warmth += 255.0 * (color.r - color.b)
	var mean := sum / 4096.0
	return mean < 65.0 and sqrt(maxf(squares / 4096.0 - mean * mean, 0.0)) < 16.0 and warmth / 4096.0 < 8.0


## The carried magazine is the gun's own node under the same view tint, so the SMG's stays well under its body's.
static func smg_magazine_under_body() -> bool:
	var tints: Dictionary = AwWeaponArt.row_of(&"smg")["view_tints"]
	return (tints["Maglow"] as Color).get_luminance() < 0.85 * (tints["material"] as Color).get_luminance()


## Writes a pck holding a 0.2 m box scene at [param inside]; the pck's path, or "" if it could not.
func _synth(inside: String) -> String:
	var root := Node3D.new()
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.2, 0.1, 0.4)
	mesh.mesh = box
	root.add_child(mesh)
	mesh.owner = root
	var packed := PackedScene.new()
	var packed_ok := packed.pack(root) == OK
	root.free()
	var scene_file := ProjectSettings.globalize_path("user://aw_selftest_pack_gun.tscn")
	if not packed_ok or ResourceSaver.save(packed, scene_file) != OK:
		return ""
	var out := ProjectSettings.globalize_path("user://aw_selftest_assets.pck")
	var packer := PCKPacker.new()
	if packer.pck_start(out) != OK or packer.add_file(inside, scene_file) != OK or packer.flush() != OK:
		return ""
	return out


## The incendiary body's paint was overwritten by neighbouring atlas islands (20% of it read grey; 8% after the repair).
static func incendiary_body_is_painted() -> bool:
	var root: Node = (load("res://addons/fc_weapons/assets/models/incendiary_grenade.glb") as PackedScene).instantiate()
	var body := root.find_child("body", true, false) as MeshInstance3D
	var arrays := body.mesh.surface_get_arrays(0)
	var image := (body.mesh.surface_get_material(0) as BaseMaterial3D).albedo_texture.get_image()
	if image.is_compressed():
		image.decompress()
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var size := Vector2(image.get_size())
	var grey := 0
	var total := 0
	for t in range(0, index.size(), 3):
		for i in range(1, 8):
			for j in range(1, 8 - i):
				var at := (uv[index[t]] * i + uv[index[t + 1]] * j + uv[index[t + 2]] * (8 - i - j)) / 8.0 * size
				var c := image.get_pixelv(Vector2i(at))
				grey += 1 if maxf(c.r, maxf(c.g, c.b)) - minf(c.r, minf(c.g, c.b)) < 0.05 else 0
				total += 1
	root.free()
	return total > 0 and float(grey) / total < 0.12
