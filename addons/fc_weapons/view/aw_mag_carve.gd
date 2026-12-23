extends RefCounted

## Splits a gun's magazine out of a model drawn as one welded mesh, so it is a node a reload can pull out, carry in the support hand and seat again.
## The triangles whose middle lies in a box move to a new "Magazine" mesh; the rest stay on the gun. Where the box was read off
## the model (BOXES below) only the parts wholly inside it move, so the gun is never cut.

const HandReach := preload("aw_hand_reach.gd")
const Job := preload("aw_mag_carve_job.gd")
const MIN_TRIANGLES := 12

## Magazine boxes written for guns drawn welded into their bodies (x0, y0, z0, x1, y1, z1 in the holder's or Aim space, read off
## the game's tools/render_reload.gd --probe), keyed by model file; the row's `reload.mag_box` wins, and a gun without either is
## measured from the well by the first person view. An empty array means the mesh holds no magazine to take out.
const BOXES := {
	"machine_pistol.glb": [-0.0098, -0.175, -0.0555, 0.12, 0.036, -0.0095],
	"marksman.glb": [-0.12, -0.04, -0.232, 0.12, 0.04, -0.148],
	"sniper_ph.glb": [-0.12, -0.01, -0.17, 0.12, 0.045, -0.09],
	"lmg.glb": [],
}

## key -> {mesh path: [rest ArrayMesh, magazine ArrayMesh, magazine triangle count]}, so a weapon equipped twice is split once.
static var _cache: Dictionary = {}
## model path -> the magazine's box in the weapon's parent (holder) space, kept by the first person view that measured it so the
## watcher's model of the same gun splits the same triangles.
static var _boxes: Dictionary = {}
## model path -> true when only whole parts leave the gun at that box.
static var _whole: Dictionary = {}


static func remember(model_path: String, box: AABB, whole := false) -> void:
	_boxes[model_path] = box
	_whole[model_path] = whole


## The box [method remember] was given for [param model_path]; else the one written for it ([param reload] is the row's `reload`),
## so a watcher who never held the gun sees its magazine move too; else an empty AABB.
static func recall(model_path: String, reload: Dictionary = {}) -> AABB:
	if _boxes.has(model_path):
		return _boxes[model_path]
	var written: Variant = reload.get("mag_box", BOXES.get(model_path.get_file(), null))
	if not (written is Array) or (written as Array).size() != 6:
		return AABB()
	var h: Array = written
	return AABB(Vector3(h[0], h[1], h[2]), Vector3(h[3] - h[0], h[4] - h[1], h[5] - h[2]))


## Drops the remembered box for [param model_path] (a suite's way back to a client that never held the gun).
static func forget(model_path: String) -> void:
	_boxes.erase(model_path)


## True when [param model_path]'s box takes whole parts only, as [method remember] was told.
static func takes_whole(model_path: String) -> bool:
	return _whole.get(model_path, false)


## Puts a carved magazine back into the mesh it came from and frees its node, so a gun nobody is reloading is one mesh again.
static func merge_back(mag: Node3D) -> void:
	if mag == null or not is_instance_valid(mag):
		return
	var source: Variant = mag.get_meta(&"source", null)
	var whole: Variant = mag.get_meta(&"whole", null)
	if source is MeshInstance3D and is_instance_valid(source) and whole is Mesh:
		(source as MeshInstance3D).mesh = whole
	mag.get_parent().remove_child(mag)
	mag.queue_free()


## The cache key for [param model_path]'s split at [param box].
static func key_of(model_path: String, box: AABB) -> String:
	return "%s|%s|%s" % [model_path, box, takes_whole(model_path)]


## A split of [param weapon] at [param box] to step over several calls (aw_mag_carve_job.gd), or null when [param key] is
## split already. Hand it to [method split_store] once it is done; [method carve] then finds it.
static func split_job(weapon: Node3D, space: Node3D, to_space: Transform3D, box: AABB, key: String, whole := false) -> RefCounted:
	if _cache.has(key):
		return null
	return Job.new(weapon, space, to_space, box, HandReach.meshes(weapon), key, whole)


static func split_store(job: RefCounted) -> void:
	_cache[job.key] = job.entry


## Splits [param weapon]'s magazine out and returns the new node, or null when too little of the gun lies in [param box].
## The box is in the space [param to_space] takes [param space]'s own space to ([param space] is an ancestor of [param weapon]).
## [param key] names the split for the cache.
static func carve(weapon: Node3D, space: Node3D, to_space: Transform3D, box: AABB, key: String, whole := false) -> Node3D:
	if not _cache.has(key):
		var job := Job.new(weapon, space, to_space, box, HandReach.meshes(weapon), key, whole)
		job.run()
		_cache[key] = job.entry
	var entry: Dictionary = _cache[key]
	var best: MeshInstance3D = null
	var best_count := 0
	for mi: MeshInstance3D in HandReach.meshes(weapon):
		if mi.mesh == null or mi.get_meta(&"carved", false):
			continue
		var pair: Array = entry.get(str(weapon.get_path_to(mi)), [])
		if pair.is_empty():
			continue
		if int(pair[2]) > best_count:
			best_count = int(pair[2])
			best = mi
	if best == null or best_count < MIN_TRIANGLES:
		return null
	var chosen: Array = entry[str(weapon.get_path_to(best))]
	var mag := MeshInstance3D.new()
	mag.name = "Magazine"
	mag.mesh = chosen[1]
	mag.transform = best.transform
	mag.set_meta(&"carved", true)
	mag.set_meta(&"source", best)
	mag.set_meta(&"whole", best.mesh)
	mag.material_override = best.material_override
	mag.layers = best.layers
	mag.cast_shadow = best.cast_shadow
	best.mesh = chosen[0]
	best.get_parent().add_child(mag)
	# The closing cap is a surface past the source's own (_add_cap), with no override slot there.
	for s in mini(mag.mesh.get_surface_count(), best.get_surface_override_material_count()):
		var override := best.get_surface_override_material(s)
		if override != null:
			mag.set_surface_override_material(s, override)
	return mag
