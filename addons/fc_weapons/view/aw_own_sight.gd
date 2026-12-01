extends RefCounted

## The sight a model was made with, read off its mesh, so the eye looks over the model's own notch or through its own aperture onto its own post.
## No `class_name`: preloaded by path, as gs_weapon_iron_sight.gd is. The mesh is sliced along its centre line and swept from the top down.

const IronSight := preload("res://addons/gs_weapon/view/gs_weapon_iron_sight.gd")
const Extent := preload("aw_face_extent.gd")
const Job := preload("aw_own_sight_job.gd")

static var _cache: Dictionary = {}


## [param weapon]'s own sight in [param space]: `{rear, front, back, kind, post, own: true}` on a line along [param forward] at the post's tip
## or the aperture's middle, with `rear` at [param rear_t] along forward; `{}` when the mesh shows no notch, aperture or post.
## [param key] (the model path) caches the measurement, which walks every triangle.
static func measure(weapon: Node, space: Node3D, forward: Vector3, rear_t: float, key: String = "") -> Dictionary:
	var f := forward.normalized()
	if f == Vector3.ZERO or absf(f.dot(Vector3.UP)) > 0.5:
		return {}
	var cache_key := cache_key_of(key, f)
	var found: Dictionary = _cache[cache_key] if key != "" and _cache.has(cache_key) else _profile(weapon, space, f)
	if key != "":
		_cache[cache_key] = found
	if found.is_empty():
		return {}
	var side := Vector3.UP.cross(f).normalized()
	var at := side * float(found.s) + Vector3.UP * float(found.y)
	var front_t := float(found.front_t)
	var rear := minf(rear_t, front_t - 0.05)
	return {"rear": at + f * rear, "front": at + f * front_t, "back": at + f * float(found.back_t),
		"kind": found.kind, "post": found.has("post"), "own": true}


## The key [method measure] caches the sweep of model [param key] along [param f] (normalised) by.
static func cache_key_of(key: String, f: Vector3) -> String:
	return "%s|%s" % [key, f]  # perf-lint: allow string_build once per weapon fit (equip or prewarm), never per frame


## The sweep as a job to step a frame at a time ([code]aw_own_sight_job.gd[/code]), keyed for [method store]; null when [param key]'s
## sweep along [param forward] is cached already, [param key] is empty or [method measure] would not sweep that way.
static func job(weapon: Node, space: Node3D, forward: Vector3, key: String) -> RefCounted:
	var f := forward.normalized()
	if key == "" or f == Vector3.ZERO or absf(f.dot(Vector3.UP)) > 0.5 or _cache.has(cache_key_of(key, f)):
		return null
	return Job.new(Extent.faces_of(weapon, space), f, cache_key_of(key, f))


## Keeps the answer of a done [param done_job] from [method job], which the next [method measure] reads back.
static func store(done_job: RefCounted) -> void:
	_cache[done_job.key] = done_job.result


## The sweep at once: `{kind, y, s, front_t, back_t}` in the forward/side/up frame, or `{}`.
static func _profile(weapon: Node, space: Node3D, f: Vector3) -> Dictionary:
	return Job.new(Extent.faces_of(weapon, space), f).run()
