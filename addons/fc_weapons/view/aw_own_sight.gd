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
	return GSSimRigHooks.sight_own(weapon, space, forward, rear_t, key, false)


## The key [method measure] caches the sweep of model [param key] along [param f] (normalised) by.
static func cache_key_of(key: String, f: Vector3) -> String:
	return "%s|%s" % [key, f]  # perf-lint: allow string_build once per weapon fit (equip or prewarm), never per frame


## The sweep: `{kind, y, s, front_t, back_t}` (and `post`) in the forward/side/up frame, or `{}`.
static func _profile(weapon: Node, space: Node3D, f: Vector3) -> Dictionary:
	return _native.own_sight(IronSight.faces_of(weapon, space), f)
