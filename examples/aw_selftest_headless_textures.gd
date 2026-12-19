extends RefCounted

## A headless build keeps each model's textures as 4x4 downsamples (the dummy renderer holds a full
## decoded copy otherwise): the glove reads the same colours, and the bounds come from the same pass.
## Split out of aw_selftest_fx.gd for file size; reports through the suite's `_check`, inside the section that calls it.

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run(path: String) -> void:
	var was := AwModelCache.shrink_textures_headless
	var cached := AwViewArms.albedo_cache
	AwViewArms.albedo_cache = false
	# A fresh read of the file: the model may already be cached (and shrunk) by an earlier section.
	var fresh := ResourceLoader.load(AwModelCache.resolve(path), "", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as PackedScene
	var whole: Node = fresh.instantiate() if fresh != null else null
	var before: Array[Color] = []
	var box := AABB()
	if whole != null:
		before = AwViewArms.surface_albedos(whole)
		var boxes: Array[AABB] = []
		AwModelCache._collect_bounds(whole, Transform3D.IDENTITY, boxes)
		for b in boxes:
			box = b if box.size == Vector3.ZERO else box.merge(b)
	suite._check("the file itself has whole textures", whole != null and _largest_texture(whole) > 4)
	if whole != null:
		whole.free()
	AwModelCache.shrink_textures_headless = true
	AwModelCache.clear()
	var headless := DisplayServer.get_name() == "headless"
	var loaded := AwModelCache.scene(path).ok
	suite._check("headless, the bounds are measured as the model loads", loaded and (not headless or AwModelCache.describe().measured == 1) and AwModelCache.bounds(path).is_equal_approx(box))
	var small := AwModelCache.instantiate(path)
	var after: Array[Color] = []
	if small != null:
		after = AwViewArms.surface_albedos(small)
	var same := after.size() == before.size() and not after.is_empty()
	for i in mini(after.size(), before.size()):
		same = same and after[i].is_equal_approx(before[i])
	suite._check("headless, textures are 4x4 and the glove reads the same colours", small != null and same and (not headless or _largest_texture(small) == 4))
	if small != null:
		small.free()
	AwModelCache.shrink_textures_headless = was
	AwViewArms.albedo_cache = cached
	AwModelCache.clear()


## The widest texture side on any material under [param root].
func _largest_texture(root: Node) -> int:
	var widest := 0
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(s)
			if mat == null:
				continue
			for prop in mat.get_property_list():
				if prop["type"] != TYPE_OBJECT:
					continue
				var tex := mat.get(prop["name"]) as Texture2D
				if tex != null:
					widest = maxi(widest, maxi(tex.get_width(), tex.get_height()))
	return widest
