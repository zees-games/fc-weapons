class_name AwModelCache
extends RefCounted

## Loads a weapon mesh once, measures it once, and hands out copies; merging mesh bounds on every switch would hitch.
## Measuring finds the muzzle: hand-authored offsets drift from the model (`blaster-e` has its origin at the stock).
## A dedicated server keeps the models warm too; headless, textures are shrunk on load ([member shrink_textures_headless]).

const TextureTiers := preload("res://addons/fc_weapons/art/aw_texture_tiers.gd")
const CHANNEL := "aw.models"
const OpticMaterials := preload("res://addons/fc_weapons/view/aw_optic_materials.gd")

## Path -> PackedScene.
static var _scenes: Dictionary = {}

## Path -> AABB in the model's own space.
static var _bounds: Dictionary = {}

## Path -> the model with its parts merged by material ([method instantiate_merged]).
static var _merged: Dictionary = {}

## The most model scenes [method trim] leaves cached, with the textures and view materials each holds; the one loaded or
## held longest ago goes first. 0 keeps every one (all 74 guns: 4.9 GB of textures at High, 9.4 GB at Ultra).
static var keep_scenes := 24


const _VIEW_MATERIALS_PATH := "res://addons/fc_weapons/view/aw_view_model_materials.gd"

## Mesh parts [method instantiate_merged] keeps as their own nodes, by name pattern: looked up by name later (a sight's glass
## and reticle, a scope's baked lens).
const KEEP_SEPARATE := ["*_glass", "reticle*", "scope_*"]

## "path|forward" -> the bore's offset from the forward axis ([method muzzle_bore]).
static var _bores: Dictionary = {}

## How far back from the barrel's far end (metres) the mesh counts as the muzzle's face in [method muzzle_bore]. Thin,
## so a front sight or a bayonet lug a centimetre or two behind the crown stays out of it; 0 turns the measurement off
## and every muzzle sits on the model's forward axis again.
static var muzzle_face_depth := 0.01

## Paths already reported as missing, so a model that is not there is logged once
## rather than once per frame for as long as somebody is holding it.
static var _complained: Dictionary = {}

## Where `res://assets/` is on this machine. `res://` everywhere but inside a mounted pack.
static var _asset_root: String = "res://"

## Where this addon's own models are in a full build.
const ASSETS_BASE := "res://addons/fc_weapons/assets/"
## The art table's script, loaded by path (a mounted pack overlay does not register uids).
const _TABLE_PATH := "res://addons/fc_weapons/art/aw_weapon_art_table.gd"

## Folders laid out like [constant ASSETS_BASE], tried in order for a model the build lacks.
## The web shell leaves the models out to stay small and mounts them as a pack on join.
static var _fallback_roots: PackedStringArray = PackedStringArray()


## Mounts the art somewhere other than `res://assets/`: a delivered pack's art sits under `res://gs_cloud/<id>/<version>/`
## while [AwWeaponArtTable] and [AwViewArms] keep naming `res://assets/…`, so without this every weapon is invisible.
## The game calls it on load with its mount root and clears it (`res://`) on exit, because a static outlives the game.
static func set_asset_root(root: String) -> void:
	_asset_root = root if root.ends_with("/") else root + "/"
	_scenes.clear()
	_merged.clear()
	_bounds.clear()
	_complained.clear()


## Lets models under [constant ASSETS_BASE] come from [param root] when the build lacks them.
## Cached misses are dropped, so a weapon drawn invisible before the pack mounted is drawn now.
static func add_fallback_root(root: String) -> void:
	var r := root.trim_suffix("/")
	if r == "" or r in _fallback_roots:
		return
	_fallback_roots.append(r)
	_drop_misses()
	# The table dressed its rows only where a model was readable; redress them now that more are.
	# Loaded, not named: the table names this cache (a parser cycle Godot 4.7 never frees).
	load(_TABLE_PATH).drop_cache()


## Undoes [method add_fallback_root], for a shell leaving the game that mounted the pack.
static func remove_fallback_root(root: String) -> void:
	var i := _fallback_roots.find(root.trim_suffix("/"))
	if i < 0:
		return
	_fallback_roots.remove_at(i)
	clear()
	load(_TABLE_PATH).drop_cache()


## The folders [method add_fallback_root] listed, in the order they are tried.
static func fallback_roots() -> PackedStringArray:
	return _fallback_roots.duplicate()


## [param path], under [method set_asset_root] when it names the shipped art. A path that
## is already under the root, or names anything else, comes back unchanged.
static func resolve(path: String) -> String:
	if _asset_root == "res://" or not path.begins_with("res://assets/"):
		return path

	return _asset_root + path.trim_prefix("res://")


const LATE_PENDING := "gs_cloud/late_groups/pending"


## True while a web shell is still fetching the addon groups it left out of the first overlay (project setting set by gs-cloud's
## GSCloudAddonSet.mark_late_pending, off otherwise). A view that finds its model missing then tries again once it is false.
static func late_pending() -> bool:
	return bool(ProjectSettings.get_setting(LATE_PENDING, false))


## The scene at [param path], loaded at most once.
static func scene(path: String) -> GSResult:
	if path == "":
		return GSResult.fail(GSError.CODE_INVALID, "No model path.")

	if _scenes.has(path):
		return GSResult.success(_scenes[path])

	# A read begun by [method request] is waited for here rather than raced by a second, synchronous one.
	if _reading.has(path):
		var _done := reading(path, true)
		if _scenes.has(path):
			return GSResult.success(_scenes[path])

	var real := _locate(resolve(path))

	if not ResourceLoader.exists(real):
		return GSResult.fail(
			GSError.CODE_IO,
			"No model at %s. A weapon delivered in a content pack needs that pack " % real
			+ "mounted before it can be drawn."
		)

	if not _imported(real):
		return GSResult.fail(
			GSError.CODE_IO,
			"%s has an import marker but no imported scene; the project was not (fully) imported." % real
		)

	var loaded: Variant = load(real)

	if not (loaded is PackedScene):
		return GSResult.fail(
			GSError.CODE_INVALID, "%s is not a scene." % path
		)

	_keep(path, loaded as PackedScene)
	return GSResult.success(loaded)


## Caches [param packed] as [param path]'s scene.
static func _keep(path: String, packed: PackedScene) -> void:
	_scenes[path] = packed
	if shrink_textures_headless and DisplayServer.get_name() == "headless":
		_shrink(packed, path)
	elif TextureTiers.module() != null:
		var model := packed.instantiate()
		TextureTiers.follow(model)
		model.free()


## model path -> resolved path, for each read [method request] began and [method reading] has not yet collected.
static var _reading: Dictionary = {}


## Begins reading [param path]'s scene on a loader thread, so a prewarm's frame does not wait on the file (a rifle: up to 166 ms).
## True while it runs: poll [method reading] until false, then [method scene]. False when cached, missing, or loader threads do
## not run beside the frame ([method GSLoadBudget.loader_threads_usable]); the caller then loads it synchronously.
static func request(path: String) -> bool:
	if path == "" or _scenes.has(path):
		return false
	if _reading.has(path):
		return true
	if not GSLoadBudget.loader_threads_usable():
		return false
	var real := _locate(resolve(path))
	if not ResourceLoader.exists(real) or not _imported(real):
		return false
	if ResourceLoader.load_threaded_request(real) != OK:
		return false
	_reading[path] = real
	return true


## True while [param path]'s read from [method request] is still running. Once it is done the scene is cached; a read that failed
## leaves nothing cached, and [method scene] then tries the file itself and reports. [param wait] blocks until the read ends.
static func reading(path: String, wait: bool = false) -> bool:
	if not _reading.has(path):
		return false
	var real: String = _reading[path]
	if not wait and ResourceLoader.load_threaded_get_status(real) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return true
	_reading.erase(path)
	if ResourceLoader.load_threaded_get_status(real) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		return false
	var loaded := ResourceLoader.load_threaded_get(real)
	if loaded is PackedScene:
		_keep(path, loaded as PackedScene)
	return false


## Whether a headless build swaps a loaded model's textures for 4x4 downsamples. The dummy renderer
## keeps a decoded copy of each texture it never draws (12 MB a rifle, 270 MB for the kit); the
## 4x4 is what AwViewArmsColour.texture_mean reads, so the glove fit is unchanged. False keeps them.
static var shrink_textures_headless := true


## Shrinks the textures of [param packed]'s materials in place (they are shared by every instance)
## and measures its bounds while the instance is at hand.
static func _shrink(packed: PackedScene, path: String) -> void:
	var node := packed.instantiate()
	var small := {}
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		var mi := n as MeshInstance3D
		if mi == null:
			continue
		var mats: Array[Material] = [mi.material_override, mi.material_overlay]
		for i in mi.get_surface_override_material_count():
			mats.append(mi.get_surface_override_material(i))
		if mi.mesh != null:
			for s in mi.mesh.get_surface_count():
				mats.append(mi.mesh.surface_get_material(s))
		for mat in mats:
			while mat != null:
				_shrink_material(mat, small)
				mat = mat.next_pass
	if node is Node3D and not _bounds.has(path):
		var boxes: Array[AABB] = []
		_collect_bounds(node, Transform3D.IDENTITY, boxes)
		var box := AABB()
		for i in range(boxes.size()):
			box = boxes[i] if i == 0 else box.merge(boxes[i])
		_bounds[path] = box
	node.free()


static func _shrink_material(mat: Material, small: Dictionary) -> void:
	for prop in mat.get_property_list():
		if prop["type"] != TYPE_OBJECT:
			continue
		var tex := mat.get(prop["name"]) as Texture2D
		if tex == null or (tex.get_width() <= 4 and tex.get_height() <= 4):
			continue
		var key := tex.get_instance_id()
		if not small.has(key):
			var img := tex.get_image()
			if img == null or img.is_empty() or (img.is_compressed() and img.decompress() != OK):
				small[key] = tex
			else:
				img.resize(4, 4, Image.INTERPOLATE_BILINEAR)
				small[key] = ImageTexture.create_from_image(img)
		mat.set(prop["name"], small[key])


## True when [method scene] would find a file for [param path], here or under a fallback root.
static func exists(path: String) -> bool:
	if path == "":
		return false
	var real := _locate(resolve(path))
	return ResourceLoader.exists(real) and _imported(real)


## False when [param real]'s .import marker names an imported scene that is not on disk (an import cut
## short), which the loader counts as existing and then fails with engine errors. No marker, or no
## single [code]path[/code] in it, is left to the loader.
static func _imported(real: String) -> bool:
	if not FileAccess.file_exists(real + ".import"):
		return true
	var marker := ConfigFile.new()
	if marker.load(real + ".import") != OK:
		return true
	var out := str(marker.get_value("remap", "path", ""))
	return out == "" or FileAccess.file_exists(out)


## [param real], or the same file under a fallback root when the build lacks it.
static func _locate(real: String) -> String:
	if _fallback_roots.is_empty() or not real.begins_with(ASSETS_BASE) or (ResourceLoader.exists(real) and _imported(real)):
		return real
	var rel := real.substr(ASSETS_BASE.length())
	for root in _fallback_roots:
		if ResourceLoader.exists(root + "/" + rel) and _imported(root + "/" + rel):
			return root + "/" + rel
	return real


## Forgets the models that could not be found, and the empty boxes measured for them.
static func _drop_misses() -> void:
	for path: Variant in _complained.keys():
		_bounds.erase(path)
	_complained.clear()


## Loads every scene in [param paths] into the cache, so the first equip of each does not read
## its file (90-110 ms in the middle of a fight). Returns how many are cached.
static func warm(paths: Array) -> int:
	var cached := 0
	for path: Variant in paths:
		if scene(str(path)).ok:
			cached += 1
	return cached


## A fresh instance of the model at [param path], or null. A missing mesh must not stop the weapon working (invisible is a
## visual bug, not a simulation one), so it is only logged, once per path, at WARN.
static func instantiate(path: String) -> Node3D:
	var res := scene(path)

	if not res.ok:
		if not _complained.has(path):
			_complained[path] = true
			GSLog.warn(
				CHANNEL,
				"could not load a weapon model; the weapon will be invisible",
				{"path": path, "why": res.error.message}
			)
		return null

	var made: Node = (res.value as PackedScene).instantiate()

	if made is Node3D:
		return OpticMaterials.make_restyled(made)

	# A .glb always instantiates as a Node3D. A .tscn a game substituted might not, and
	# adding a Control to a 3D rig is a crash several frames later rather than here.
	made.queue_free()
	GSLog.warn(
		CHANNEL, "a weapon model is not a Node3D and was discarded", {"path": path}
	)
	return null


## A copy of the model at [param path] with mesh parts merged by material, or null as [method instantiate]. Same look, one draw
## per material instead of per part (30 players with sights: 1000 draw calls a frame against 630). Parts matching
## [constant KEEP_SEPARATE], or with children, a skin or blend shapes, stay their own nodes. Merged once per path, meshes shared.
static func instantiate_merged(path: String) -> Node3D:
	if not _merged.has(path):
		var source := instantiate(path)
		if source == null:
			return null
		var merged := merge_by_material(source)
		source.free()
		var packed := PackedScene.new()
		if packed.pack(merged) != OK:
			merged.free()
			return instantiate(path)
		merged.free()
		_merged[path] = packed
	return (_merged[path] as PackedScene).instantiate() as Node3D


## Drops the scenes held longest ago beyond [member keep_scenes], with their merged copies, spares and view materials,
## so textures of weapons nobody draws are freed. Nodes already built keep what they use. Returns how many went.
static func trim(in_use: String = "") -> int:
	# A Dictionary keeps insertion order: the one in use goes to the back, so what is left in front was loaded or held longest ago.
	if _scenes.has(in_use):
		var held: Variant = _scenes[in_use]
		_scenes.erase(in_use)
		_scenes[in_use] = held
	if keep_scenes <= 0 or _scenes.size() <= keep_scenes:
		return 0
	var materials: Dictionary[Material, bool] = {}
	var gone := 0
	for path: String in _scenes.keys().slice(0, _scenes.size() - keep_scenes):
		var model := (_scenes[path] as PackedScene).instantiate()
		for node in model.find_children("*", "MeshInstance3D", true, false) + [model]:
			var part := node as MeshInstance3D
			if part != null and part.mesh != null:
				for s in part.mesh.get_surface_count():
					materials[part.mesh.surface_get_material(s)] = true
					materials[part.get_active_material(s)] = true
		model.free()
		AwModelSpares.forget(path)
		load("res://addons/fc_weapons/view/aw_sight_cut.gd").let_go(path)
		_scenes.erase(path)
		_merged.erase(path)
		gone += 1
	materials.erase(null)
	load(_VIEW_MATERIALS_PATH).clear_sources(materials)
	return gone


## [param source]'s visible mesh parts merged into one mesh per shadow setting and layer mask, one surface per material,
## in a new tree named as [param source] (see [method instantiate_merged]); [param source] is left as it was.
static func merge_by_material(source: Node3D) -> Node3D:
	var root := Node3D.new()
	root.name = source.name
	root.transform = source.transform
	var tools := {}
	var looks := {}
	for node in source.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		if part.mesh == null or not _shown_under(part, source):
			continue
		var to_root := _transform_under(part, source)
		if _keeps_own_node(part):
			var copy := part.duplicate() as MeshInstance3D
			copy.transform = to_root
			root.add_child(copy)
			copy.owner = root
			for inner in copy.find_children("*", "", true, false):
				inner.owner = root
			continue
		var look := "%d|%d" % [part.cast_shadow, part.layers]
		looks[look] = part
		for s in part.mesh.get_surface_count():
			if part.mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
				continue
			var material := part.get_active_material(s)
			var key := "%s|%d" % [look, material.get_instance_id() if material != null else 0]
			if not tools.has(key):
				var st := SurfaceTool.new()
				tools[key] = [st, material, look]
			(tools[key][0] as SurfaceTool).append_from(part.mesh, s, to_root)
	var meshes := {}
	for key: String in tools:
		var row: Array = tools[key]
		var look: String = row[2]
		if not meshes.has(look):
			meshes[look] = ArrayMesh.new()
		var mesh: ArrayMesh = meshes[look]
		(row[0] as SurfaceTool).commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, row[1])
	var n := 0
	for look: String in meshes:
		var like: MeshInstance3D = looks[look]
		var merged := MeshInstance3D.new()
		merged.name = "Merged%d" % n if n > 0 else "Merged"
		merged.mesh = meshes[look]
		merged.cast_shadow = like.cast_shadow
		merged.layers = like.layers
		merged.gi_mode = like.gi_mode
		root.add_child(merged)
		merged.owner = root
		n += 1
	return root


static func _keeps_own_node(part: MeshInstance3D) -> bool:
	if part.get_child_count() > 0 or part.skin != null or part.mesh.get_blend_shape_count() > 0:
		return true
	for pattern: String in KEEP_SEPARATE:
		if String(part.name).match(pattern):
			return true
	return false


## [param node]'s transform in [param top]'s space, walking the parents (no tree needed).
static func _transform_under(node: Node3D, top: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	var up: Node = node
	while up != null and up != top:
		if up is Node3D:
			t = (up as Node3D).transform * t
		up = up.get_parent()
	return t


static func _shown_under(node: Node, top: Node) -> bool:
	var up: Node = node
	while up != null and up != top:
		if up is Node3D and not (up as Node3D).visible:
			return false
		up = up.get_parent()
	return true


## The merged bounding box of every mesh in the model, in the model's own space.
## Measured once per path.
## An empty box for a model that could not be loaded (not remembered, so the model's late-mounted group is measured once it is there).
static func bounds(path: String) -> AABB:
	if _bounds.has(path):
		return _bounds[path]

	var box := AABB()
	var node := instantiate(path)

	if node != null:
		var boxes: Array[AABB] = []
		_collect_bounds(node, Transform3D.IDENTITY, boxes)
		for i in range(boxes.size()):
			box = boxes[i] if i == 0 else box.merge(boxes[i])
		node.queue_free()
		_bounds[path] = box

	# A model that could not be loaded is not remembered: a late addon group may mount it a moment from now.
	return box


## Metres from the model origin to the far end of the mesh along [param forward]: the end of the barrel. Uses the furthest
## bounding box corner, so it holds for a centred origin and for one at the stock.
static func muzzle_distance(path: String, forward: Vector3) -> float:
	var box := bounds(path)

	if box.size.length_squared() <= 0.0:
		return 0.0

	var axis := forward.normalized()
	var best := -INF

	for i in range(8):
		var corner := box.get_endpoint(i)
		best = maxf(best, corner.dot(axis))

	return maxf(0.0, best)


## Where the bore leaves the mesh, off the forward axis: the centre of the mesh within [member muzzle_face_depth] of its far end
## along [param forward], forward part removed (model space, m). Needed because origins sit at the grip, 2-17 cm below the
## bore, which would put flash and tracer under the barrel. Measured once per model; zero with no model or no mesh there.
static func muzzle_bore(path: String, forward: Vector3) -> Vector3:
	var axis := forward.normalized()
	if muzzle_face_depth <= 0.0 or not axis.is_normalized():
		return Vector3.ZERO
	var key := "%s|%s|%s" % [path, axis, muzzle_face_depth]
	if _bores.has(key):
		return _bores[key]
	var out := Vector3.ZERO
	var node := instantiate(path)
	if node != null:
		# A model whose far end is not its bore (the quad launcher's hanging guard juts past its tubes) marks the bore
		# with a `muzzle_bore` empty.
		var mark := node.find_child("muzzle_bore", true, false) as Node3D
		if mark != null:
			var at := mark.transform
			var up := mark.get_parent()
			while up != node and up is Node3D:
				at = (up as Node3D).transform * at
				up = up.get_parent()
			node.queue_free()
			out = at.origin - axis * at.origin.dot(axis)
			_bores[key] = out
			return out
		# Sight parts (tools/add_sights.py: front_*, rear_*) stand on top near the muzzle and are not the bore.
		for pattern in ["front_*", "rear_*"]:
			for part in node.find_children(pattern, "", true, false):
				part.get_parent().remove_child(part)
				part.free()
		var points: Array[PackedVector3Array] = []
		_collect_vertices(node, Transform3D.IDENTITY, points)
		node.queue_free()
		var far := -INF
		for vs in points:
			for p in vs:
				far = maxf(far, p.dot(axis))
		var face := AABB()
		var seeded := false
		for vs in points:
			for p in vs:
				if p.dot(axis) >= far - muzzle_face_depth:
					face = AABB(p, Vector3.ZERO) if not seeded else face.expand(p)
					seeded = true
		if seeded:
			var c := face.get_center()
			out = c - axis * c.dot(axis)
	_bores[key] = out
	return out


## Every mesh surface's vertices under [param node], in the root's space.
static func _collect_vertices(node: Node, at: Transform3D, into: Array[PackedVector3Array]) -> void:
	var here := at
	if node is Node3D:
		here = at * (node as Node3D).transform
	if node is MeshInstance3D and (node as MeshInstance3D).visible:
		var mesh := (node as MeshInstance3D).mesh
		if mesh != null:
			for s in mesh.get_surface_count():
				var arrays := mesh.surface_get_arrays(s)
				if arrays.size() > Mesh.ARRAY_VERTEX and arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array:
					into.append(here * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array))
	for child in node.get_children():
		_collect_vertices(child, here, into)


## Drops everything. For a test, and for a game unmounting content it will not remount.
static func clear() -> void:
	AwModelSpares.clear()
	_scenes.clear()
	_merged.clear()
	_bounds.clear()
	_bores.clear()
	_complained.clear()


## How many models are held. For a console command and the self-test.
static func describe() -> Dictionary:
	return {
		"scenes": _scenes.keys().size(),
		"measured": _bounds.keys().size(),
		"missing": _complained.keys().size(),
		"fallback_roots": _fallback_roots.size(),
	}


## Every mesh's bounding box in the root's space, for the caller to merge starting from the first real box: merging into a
## default [AABB] stretches it to the origin, which puts an off-centre model's muzzle at the wrong end.
static func _collect_bounds(node: Node, at: Transform3D, into: Array[AABB]) -> void:
	var here := at

	if node is Node3D:
		here = at * (node as Node3D).transform

	if node is MeshInstance3D:
		var mesh := (node as MeshInstance3D).mesh
		if mesh != null:
			into.append(here * mesh.get_aabb())

	for child in node.get_children():
		_collect_bounds(child, here, into)
