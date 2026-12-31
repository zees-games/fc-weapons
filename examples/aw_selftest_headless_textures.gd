extends RefCounted

## A headless build keeps each model's textures as 4x4 downsamples (the dummy renderer holds a full
## decoded copy otherwise): the glove reads the same colours, and the bounds come from the same pass.
## Split out of aw_selftest_fx.gd for file size; reports through the suite's `_check`, inside the section that calls it.

const EquipCache := preload("res://addons/fc_weapons/view/aw_equip_cache.gd")
const SightCut := preload("res://addons/fc_weapons/view/aw_sight_cut.gd")

var suite: Node


func _init(host: Node) -> void:
	suite = host


func _collect_bounds(node: Node, at: Transform3D, into: Array[AABB]) -> void:
	var here := at
	if node is Node3D:
		here = at * (node as Node3D).transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		into.append(here * (node as MeshInstance3D).mesh.get_aabb())
	for child in node.get_children():
		_collect_bounds(child, here, into)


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
		_collect_bounds(whole, Transform3D.IDENTITY, boxes)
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
	_trim(path)


## Every mesh's box under [param node], in the root's space.
static func _collect_bounds(node: Node, at: Transform3D, boxes: Array[AABB]) -> void:
	var here := at * (node as Node3D).transform if node is Node3D else at
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		boxes.append(here * (node as MeshInstance3D).mesh.get_aabb())
	for child in node.get_children():
		_collect_bounds(child, here, boxes)


## [method AwModelCache.trim]: past [member AwModelCache.keep_scenes] the least recently used scene and its view materials go.
func _trim(path: String) -> void:
	var keep := AwModelCache.keep_scenes
	AwModelCache.keep_scenes = 0
	var rows := AwSpawnProvider.art_rows()
	var other := ""
	for id: Variant in rows:
		var row := AwWeaponVisual.make(id)
		AwArtDress.apply(row, rows[id])
		if row.model_path != path and AwModelCache.exists(row.model_path):
			other = row.model_path
			break
	var view := AwViewModel.new()
	suite.add_child(view)
	# Earlier sections leave view materials behind; the count below is of these two models' alone.
	AwViewModel._view_materials.clear()
	var art := AwWeaponVisual.make(&"first")
	art.model_path = path
	view.equip(art)
	var one := AwViewModel._view_materials.size()
	var second := AwWeaponVisual.make(&"second")
	second.model_path = other
	view.equip(second)
	var two := AwViewModel._view_materials.size()
	var unlimited: bool = AwModelCache.trim() == 0 and AwModelCache.describe().scenes == 2
	AwModelCache.keep_scenes = 1
	var gone := AwModelCache.trim()
	suite._check("trim drops the least recently used model and its view materials", unlimited and other != "" and two > one and gone == 1
		and AwModelCache.describe().scenes == 1 and AwViewModel._view_materials.size() == two - one and AwModelCache._scenes.has(other))
	var again := AwModelCache.instantiate(path)
	suite._check("a dropped model loads again", again != null)
	if again != null:
		again.free()
	view.free()
	_recut(rows)
	_pins()
	AwModelCache.keep_scenes = keep
	AwModelCache.clear()


## A cut whose model was trimmed is put back from [member AwSightCut.geometry], the same mesh, and holds nothing meanwhile.
func _recut(rows: Dictionary) -> void:
	var view := AwViewModel.new()
	view.cache_equips = false
	suite.add_child(view)
	AwModelCache.keep_scenes = 0
	var art: AwWeaponVisual = null
	for id: Variant in rows:
		var row := AwWeaponVisual.make(id)
		AwArtDress.apply(row, rows[id])
		if not row.has_model() or not AwModelCache.exists(row.model_path):
			continue
		SightCut.cache.clear()
		SightCut.geometry.clear()
		view.equip(row)
		if _cut_shape(view).size() > 0:
			art = row
			break
	var before := _cut_shape(view)
	var kept := SightCut.geometry.size()
	view.clear()
	var other := AwWeaponVisual.make(&"other")
	other.model_path = "res://addons/fc_weapons/assets/models/combat_knife.glb"
	view.equip(other)
	view.clear()
	AwModelCache.keep_scenes = 1
	AwModelCache.trim(other.model_path)
	var others := SightCut.geometry.size()
	var held := 0
	for key: String in SightCut.cache:
		var mesh: Mesh = SightCut.cache[key].mesh
		if art != null and SightCut.source_of(mesh).resource_path.begins_with(art.model_path + "::"):
			held += 1
	if art != null:
		view.equip(art)
	suite._check("a trimmed model's cuts are let go and put back from their arrays", art != null and kept > 0 and held == 0
		and _cut_shape(view) == before and SightCut.geometry.size() == others)
	view.free()


## [surface count, vertex count of each] of every cut mesh the view wears.
func _cut_shape(view: AwViewModel) -> Array:
	var out: Array = []
	if view.weapon_node() == null:
		return out
	for n in view.weapon_node().find_children("*", "MeshInstance3D", true, false):
		var mesh := (n as MeshInstance3D).mesh
		if mesh == null or not mesh.has_meta(SightCut.SOURCE_META):
			continue
		for s in mesh.get_surface_count():
			out.append((mesh as ArrayMesh).surface_get_array_len(s))
	return out


## A pinned weapon is never the one pushed out of the built store, and goes like any other once unpinned.
func _pins() -> void:
	var store := EquipCache.new()
	store.limit = 1
	AwViewModel.register_loadout([&"held"] as Array[StringName])
	store.put("held", {"id": &"held", "roots": []})
	store.put("other", {"id": &"other", "roots": []})
	store.put("third", {"id": &"third", "roots": []})
	var kept: bool = store.has("held")
	AwViewModel.register_loadout([] as Array[StringName])
	store.put("fourth", {"id": &"fourth", "roots": []})
	suite._check("a loadout weapon stays built past the limit until unpinned", kept and not store.has("held"))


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
