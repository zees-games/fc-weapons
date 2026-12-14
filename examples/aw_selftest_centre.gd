extends RefCounted

## The suite's ADS centre section: aimed, only the sights may sit on the screen's centre. Judges read the drum shotgun's,
## the carbine's, the LMG's and the quad launcher's own body across the crosshair when aimed (FC videos 2026-12-14): the LMG's
## top-cover lip stood 0.06 m past the rear sight because the sight cut stopped at the first thing on the axis instead of
## the marked front post. Each open-sighted gun (the game's own art, aimed and settled) is cast with rays from the eye: the
## centre, a ring of 8 at [constant RING] degrees and the upper half of a ring at [constant WIDE] degrees (below the line is
## the gun itself, which a sight picture shows). A hit passes when its mesh is a sight part or it lies within
## [constant SIGHT_DEPTH] of the front or rear sight's depth (the post's base, the rear's ears). Scoped guns are skipped (the
## scope covers the view by design), and so are the arms (a skinned mesh casts its rest pose).

const RING := 1.0
const WIDE := 2.0
const WIDE_ANGLES: Array[float] = [0.0, 45.0, 90.0, 135.0, 180.0]
const SIGHT_DEPTH := 0.03
const SIGHT_WORDS: Array[String] = ["post", "tower", "sight", "lens", "reticle", "ring", "rear", "front", "scope", "reddot"]
const SETTLE := 80
const STEP := 0.02

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._begin("ADS centre clear of all but the sights")
	var arts := {}
	for made: AwWeaponVisual in AwPackSource.stand_in_art(AwSpawnProvider.weapon_defs(), AwSpawnProvider):
		arts[StringName(String(made.id).trim_prefix(AwSpawnProvider.id_prefix))] = made
	var camera := Camera3D.new()
	camera.fov = 75.0
	suite.add_child(camera)
	var covered: Array[String] = []
	var measured := 0
	for role: StringName in AwWeaponArt.WEAPONS:
		var row := AwWeaponArt.row_of(role)
		if str(row.get("motion", "")) != "gun" or not arts.has(role):
			continue
		if bool((row.get("view", {}) as Dictionary).get("scoped", false)):
			continue
		var view := AwViewModel.new()
		view.show_arms = false
		camera.add_child(view)
		view.equip(arts[role])
		view.aim(true)
		for _i in SETTLE:
			view.advance(STEP)
		var bad := centre_hits(view)
		measured += 1
		if not bad.is_empty():
			covered.append("%s: %s" % [role, " ".join(bad)])
		view.free()
	camera.queue_free()
	suite._check("aimed, only sight parts or the sights' own depth lie within %.0f degrees of the centre (%d measured; covered: %s)" % [
		WIDE, measured, "; ".join(covered)], measured >= 8 and covered.is_empty())
	suite._end()


## Every ray hit near the centre that is neither a sight part nor at a sight's depth, as "r<deg>/<angle>:<mesh>@<depth>".
static func centre_hits(view: AwViewModel) -> Array[String]:
	var sp := view.sight_points()
	var depths: Array[float] = []
	for key: String in ["front", "rear"]:
		if sp.has(key):
			depths.append(-(sp[key] as Vector3).z)
	var to_view: Transform3D = view._animated.transform * view._aim_node.transform * view._holder.transform
	var holder_inv: Transform3D = view._holder.global_transform.affine_inverse()
	var meshes: Array[MeshInstance3D] = []
	var tris: Array[TriangleMesh] = []
	for mi: MeshInstance3D in view._holder.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or not mi.is_visible_in_tree() or _is_sight(mi.name):
			continue
		var tm := mi.mesh.generate_triangle_mesh()
		if tm != null:
			meshes.append(mi)
			tris.append(tm)
	var rays: Array[Vector2] = [Vector2.ZERO]
	for k in 8:
		rays.append(Vector2(RING, k * 45.0))
	for a: float in WIDE_ANGLES:
		rays.append(Vector2(WIDE, a))
	var out: Array[String] = []
	for ray: Vector2 in rays:
		var t := tan(deg_to_rad(ray.x))
		var dir := Vector3(t * cos(deg_to_rad(ray.y)), t * sin(deg_to_rad(ray.y)), -1.0).normalized()
		for j in meshes.size():
			var xf: Transform3D = to_view * (holder_inv * meshes[j].global_transform)
			var inv := xf.affine_inverse()
			var hit := tris[j].intersect_ray(inv * Vector3.ZERO, inv.basis * dir)
			if hit.is_empty():
				continue
			var depth := -(xf * (hit.position as Vector3)).z
			var near := false
			for d: float in depths:
				near = near or absf(depth - d) <= SIGHT_DEPTH
			if not near:
				out.append("r%d/%d:%s@%.3f" % [int(ray.x), int(ray.y), meshes[j].name, depth])
	return out


static func _is_sight(mesh_name: String) -> bool:
	var low := mesh_name.to_lower()
	for word: String in SIGHT_WORDS:
		if word in low:
			return true
	return false
