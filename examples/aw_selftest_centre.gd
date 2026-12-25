extends RefCounted

## ADS centre section: aimed, only sights may sit mid-screen. Each open-sighted gun is cast with rays from the eye (centre,
## 8 at [constant RING] degrees, upper half at [constant WIDE]; below is the gun itself). A hit passes on a sight part or
## within [constant SIGHT_DEPTH] of a sight's depth. A scoped gun allows only its scope meshes (else a body across the glass).

const RING := 1.0
const WIDE := 2.0
const WIDE_ANGLES: Array[float] = [0.0, 45.0, 90.0, 135.0, 180.0]
const SIGHT_DEPTH := 0.03
const SIGHT_WORDS: Array[String] = ["post", "tower", "sight", "lens", "reticle", "ring", "rear", "front", "scope", "reddot"]
const SETTLE := 80
const STEP := 0.02
## The least half angle a rear sight that stands whole leaves open, degrees: the front post and a margin each side.
const CLEAR := 0.25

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
	var measured_scoped := 0
	var armed := 0
	var unpulled := 0
	var standing := 0
	var narrow: Array[String] = []
	for role: StringName in AwWeaponArt.WEAPONS:
		var row := AwWeaponArt.row_of(role)
		if str(row.get("motion", "")) != "gun" or not arts.has(role):
			continue
		var scoped := bool((row.get("view", {}) as Dictionary).get("scoped", false))
		var view := AwViewModel.new()
		view.show_arms = true
		camera.add_child(view)
		view.equip(arts[role])
		view.aim(true)
		for _i in SETTLE:
			view.advance(STEP)
		var bad := centre_hits(view, scoped)
		measured += 1
		measured_scoped += 1 if scoped else 0
		armed += 1 if view._arms != null and not view._arms.find_children("*", "MeshInstance3D", true, false).is_empty() else 0
		unpulled += 1 if view._arms != null and is_equal_approx(view._arms.world_pull_share(), 1.0) else 0
		var walls := rear_hits(view)
		standing += 1 if walls >= 0 else 0
		if walls > 0:
			narrow.append("%s on %d rays" % [role, walls])
		if not bad.is_empty():
			covered.append("%s: %s" % [role, " ".join(bad)])
		view.free()
	camera.queue_free()
	suite._check("the arms report no world pull of their own (%d of %d with arms)" % [unpulled, armed], armed > 0 and unpulled == armed)
	suite._check("aimed, only sight parts or the sights' own depth lie within %.0f degrees of the centre (%d measured, %d scoped, %d with arms; covered: %s)" % [
		WIDE, measured, measured_scoped, armed, "; ".join(covered)], measured >= 8 and measured_scoped >= 2 and armed >= 8 and covered.is_empty())
	suite._check("a rear sight the hole leaves whole is open for %.2f degrees round the line, or for its hole if that is less (%d such guns; in the way: %s)" % [CLEAR, standing, ", ".join(narrow)],
			standing >= 2 and narrow.is_empty())
	suite._end()


## How many rays along the rim of the clear middle and halfway in meet the gun before the hole begins (`iron_cut_past`: the
## rear sight there is not cut), or -1 for a gun whose hole begins at the eye.
static func rear_hits(view: AwViewModel) -> int:
	var rules := AwAdsRules.new()
	if view._sight_line.is_empty() or float(rules.value_for(view._art.id, "iron_cut_past")) < 0.0:
		return -1
	var cone: Dictionary = AwViewModel.SightFit.cone_for(view._art, rules, [view._weapon], view._holder, view._aim_target(), view._sight_line)
	if cone.is_empty():
		return -1
	var axis: Vector3 = cone.axis
	var eye: Vector3 = cone.eye
	var side := axis.cross(Vector3.UP).normalized()
	var hits := 0
	for mi: MeshInstance3D in view._weapon.find_children("*", "MeshInstance3D", true, false):
		var faces := mi.mesh.generate_triangle_mesh() if mi.mesh != null and mi.is_visible_in_tree() else null
		if faces == null:
			continue
		var to_mesh := mi.global_transform.affine_inverse() * view._holder.global_transform
		for k in 32:
			var rim := side.rotated(axis, TAU * k / 32.0) * minf(float(cone.tan), tan(deg_to_rad(CLEAR))) * (1.0 if k % 2 == 0 else 0.5)
			var end := eye + (axis + rim) * float(cone.start)
			if not faces.intersect_segment(to_mesh * eye, to_mesh * end).is_empty():
				hits += 1
	return hits


## Every ray hit near the centre that is neither a sight part nor at a sight's depth, as "r<deg>/<angle>:<mesh>@<depth>".
## A [param scoped] gun is aimed through its scope: only the scope's own meshes (housing, ocular, lens) may be in the cone, at any depth.
static func centre_hits(view: AwViewModel, scoped: bool = false) -> Array[String]:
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
		if mi.mesh == null or not mi.is_visible_in_tree() or (not scoped and _is_sight(mi.name)):
			continue
		var tm := mi.mesh.generate_triangle_mesh()
		if tm != null:
			meshes.append(mi)
			tris.append(tm)
	# The arms: skinned meshes, so each is skinned on the CPU in the settled pose; no part of them is a sight, whatever its depth.
	var arm_tris: Array[TriangleMesh] = []
	var arm_xfs: Array[Transform3D] = []
	var arm_names: Array[String] = []
	var view_inv: Transform3D = view.global_transform.affine_inverse()
	if view._arms != null:
		for mi: MeshInstance3D in view._arms.find_children("*", "MeshInstance3D", true, false):
			if mi.mesh == null or not mi.is_visible_in_tree():
				continue
			var skeleton := mi.get_node_or_null(mi.skeleton) as Skeleton3D if mi.get_skin_reference() != null else null
			var skinned := skinned_triangles(mi, skeleton) if skeleton != null else mi.mesh.generate_triangle_mesh()
			if skinned != null:
				arm_tris.append(skinned)
				arm_xfs.append(view_inv * (skeleton.global_transform if skeleton != null else mi.global_transform))
				arm_names.append("arm:" + mi.name)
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
			var near := scoped and _is_scope(meshes[j].name)
			for d: float in depths:
				near = near or absf(depth - d) <= SIGHT_DEPTH
			if not near:
				out.append("r%d/%d:%s@%.3f" % [int(ray.x), int(ray.y), meshes[j].name, depth])
	for j in arm_tris.size():
		var inv := arm_xfs[j].affine_inverse()
		for ray: Vector2 in rays:
			var t := tan(deg_to_rad(ray.x))
			var dir := Vector3(t * cos(deg_to_rad(ray.y)), t * sin(deg_to_rad(ray.y)), -1.0).normalized()
			var hit := arm_tris[j].intersect_ray(inv * Vector3.ZERO, inv.basis * dir)
			if not hit.is_empty():
				out.append("r%d/%d:%s@%.3f" % [int(ray.x), int(ray.y), arm_names[j], -(arm_xfs[j] * (hit.position as Vector3)).z])
	return out


## [param mi]'s surfaces skinned on the CPU in [param skeleton]'s present pose (skeleton space), as a triangle mesh; null without skin data.
static func skinned_triangles(mi: MeshInstance3D, skeleton: Skeleton3D) -> TriangleMesh:
	var skin := mi.get_skin_reference().get_skin() if mi.get_skin_reference() != null else null
	if skin == null:
		return null
	var mats: Array[Transform3D] = []
	for i in skin.get_bind_count():
		var bone := skin.get_bind_bone(i)
		if bone < 0:
			bone = skeleton.find_bone(skin.get_bind_name(i))
		mats.append(skeleton.get_bone_global_pose(bone) * skin.get_bind_pose(i) if bone >= 0 else Transform3D.IDENTITY)
	var faces := PackedVector3Array()
	for s in mi.mesh.get_surface_count():
		var arrays := mi.mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: Variant = arrays[Mesh.ARRAY_BONES]
		var weights: Variant = arrays[Mesh.ARRAY_WEIGHTS]
		if verts.is_empty() or bones == null or weights == null:
			continue
		var per := (bones as PackedInt32Array).size() / verts.size()
		var moved := PackedVector3Array()
		moved.resize(verts.size())
		for v in verts.size():
			var p := Vector3.ZERO
			for k in per:
				var w: float = (weights as PackedFloat32Array)[v * per + k]
				if w > 0.0:
					var b: int = (bones as PackedInt32Array)[v * per + k]
					p += w * (mats[b] * verts[v] if b < mats.size() else verts[v])
			moved[v] = p
		var index: Variant = arrays[Mesh.ARRAY_INDEX]
		if index != null and not (index as PackedInt32Array).is_empty():
			for i in (index as PackedInt32Array):
				faces.append(moved[i])
		else:
			faces.append_array(moved)
	if faces.is_empty():
		return null
	var tm := TriangleMesh.new()
	if not tm.create_from_faces(faces):
		return null
	return tm


static func _is_scope(mesh_name: String) -> bool:
	var low := mesh_name.to_lower()
	for word: String in ["scope", "housing", "ocular", "lens", "eyecup", "reticle"]:
		if word in low:
			return true
	return false


static func _is_sight(mesh_name: String) -> bool:
	var low := mesh_name.to_lower()
	for word: String in SIGHT_WORDS:
		if word in low:
			return true
	return false
