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
