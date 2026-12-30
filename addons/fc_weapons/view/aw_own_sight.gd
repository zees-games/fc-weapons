extends RefCounted

## The sight a model was made with, read off its mesh, so the eye looks over the model's own notch or through its own aperture onto its own post.
## No `class_name`: preloaded by path, as gs_weapon_iron_sight.gd is. GameSpice Sim slices the mesh along its centre line and sweeps it from the top down.

const IronSight := preload("res://addons/gs_weapon/view/gs_weapon_iron_sight.gd")

static var _cache: Dictionary = {}
static var _native: Object = GSNativeHooks.make(&"GSSimSightMesh", "a gun's own sight is not found")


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


## The sweep: `{kind, y, s, front_t, back_t}` (and `post`) in the forward/side/up frame, or `{}`.
static func _profile(weapon: Node, space: Node3D, f: Vector3) -> Dictionary:
	return _native.own_sight(IronSight.faces_of(weapon, space), f)
