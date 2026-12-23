extends Node

## Every gun x every optic it takes, aimed: a ray from the eye down the screen centre (and a small cone round it) meets no
## opaque surface, the lens is see-through, and the reticle is on the axis the shot leaves on. A 6x scope (full scope picture)
## must instead take the gun off the screen. Each bad pair is one line.
## Run: godot --headless --path . res://examples/aw_selftest_ads_optics.tscn

const Centre := preload("res://examples/aw_selftest_centre.gd")
## Cone half angles in degrees: centre, a ring, and for a gun's own dot the upper half (below is the sight's own base and the gun).
const RING := 0.6
const WIDE := 1.4
const WIDE_ANGLES: Array[float] = [0.0, 45.0, 90.0, 135.0, 180.0]
## A fitted optic is also asked for a ring this far out in its glass, as a share of the glass's half width.
const IN_GLASS := 0.75
## The most a reticle's middle may sit off the view axis, degrees (0.25 is 0.4 m at 100 m).
const RETICLE_OFF := 0.25
## The most a lens may hide: its material's alpha.
const LENS_ALPHA := 0.5
## Geometry nearer the eye than this is behind the near plane.
## The least a fitted optic must fill from the eye, degrees: its glass's half width and its dot's width (8 px at 1080p is 0.4).
const WINDOW_MIN := 1.6
const DOT_MIN := 0.38
const NEAR := 0.01
const SETTLE := 90
const STEP := 0.02
## A window normal whose z lies between these is tilted: neither a face nor a rim.
const BENT_LOW := 0.1
const BENT_HIGH := 0.99

var _checks := 0
var _failures := 0


func _ready() -> void:
	print("fc-weapons ADS optics self-test")
	AwWeaponPose.breathing = false
	AwAttachmentPack.register_art()
	var cat := AwSpawnProvider.attachment_defs()
	var rows := AwSpawnProvider.art_rows()
	var camera := Camera3D.new()
	camera.fov = 75.0
	add_child(camera)
	var blocked := PackedStringArray()
	var opaque := PackedStringArray()
	var off := PackedStringArray()
	var uncovered := PackedStringArray()
	var small := PackedStringArray()
	var bent := PackedStringArray()
	var pairs := 0
	for def in AwSpawnProvider.weapon_defs():
		if not rows.has(def.id):
			continue
		var choices := cat.choices_for(def)
		for id: StringName in choices.get(GSWeaponAttachment.MOUNT_OPTIC, []):
			pairs += 1
			var tag := "%s/%s" % [String(def.id).trim_prefix(AwSpawnProvider.id_prefix), id]
			var fit := GSWeaponFitting.make(def.id)
			fit.fit(GSWeaponAttachment.MOUNT_OPTIC, id)
			var art := AwWeaponVisual.make(def.id)
			AwArtDress.apply(art, rows[def.id])
			var view := AwViewModel.new()
			view.show_arms = true
			camera.add_child(view)
			view.equip(art)
			view.set_fitting(fit)
			view.aim(true)
			for _i in SETTLE:
				view.advance(STEP)
			# The sight the refit replaced is freed at the frame's end, as in a game.
			await get_tree().process_frame
			if view.has_scope():
				if not view.is_scoped() or view._holder.is_visible_in_tree():
					uncovered.append("%s (scoped %s)" % [tag, view.is_scoped()])
			else:
				# Past the glass is the optic's own frame: the outer ring stays inside the window.
				var found := centre_blockers(view, false, window_angle(view) * IN_GLASS)
				if not found.is_empty():
					blocked.append("%s: %s" % [tag, " ".join(found)])
				var dot := dot_angle(view)
				if window_angle(view) < WINDOW_MIN or (dot >= 0.0 and dot < DOT_MIN):
					small.append("%s: window %.2f deg, dot %.2f deg" % [tag, window_angle(view), dot])
				var curved := bent_pane(view)
				if curved != "":
					bent.append("%s: %s" % [tag, curved])
				var lens := opaque_lens(view)
				if lens != "":
					opaque.append("%s: %s" % [tag, lens])
				var angle := reticle_angle(view)
				if angle < 0.0 or angle > RETICLE_OFF:
					off.append("%s: %s" % [tag, "no reticle shown" if angle < 0.0 else "%.2f deg" % angle])
			view.free()
		var own_filled := await _own_dot_blockers(def, rows, camera)
		if not own_filled.is_empty():
			blocked.append(own_filled)
	_check("a good many gun x optic pairs were aimed (%d)" % pairs, pairs >= 30)
	_check("nothing opaque lies on the screen centre of any pair (%d bad)" % blocked.size(), blocked.is_empty(), blocked)
	_check("every lens is see-through (%d bad)" % opaque.size(), opaque.is_empty(), opaque)
	_check("every reticle is on the view axis (%d bad)" % off.size(), off.is_empty(), off)
	_check("a scope takes the gun off the screen (%d bad)" % uncovered.size(), uncovered.is_empty(), uncovered)
	_check("every window and dot is big enough to read (%d bad)" % small.size(), small.is_empty(), small)
	_check("every window's face is flat, so no light glints off it in spots (%d bad)" % bent.size(), bent.is_empty(), bent)
	print("")
	print("%d checks, %d failed" % [_checks, _failures])
	print("RESULT: %s" % ("PASS" if _failures == 0 else "FAIL"))
	get_tree().quit(0 if _failures == 0 else 1)


## A gun with a dot of its own (no optic mount): nothing may fill its window either. The bad line, or empty.
func _own_dot_blockers(def: Variant, rows: Dictionary, camera: Camera3D) -> String:
	var own := AwWeaponVisual.make(def.id)
	AwArtDress.apply(own, rows[def.id])
	if not (own.sight_own and own.sight_red_dot):
		return ""
	var bare := AwViewModel.new()
	bare.show_arms = true
	camera.add_child(bare)
	bare.equip(own)
	bare.aim(true)
	for _i in SETTLE:
		bare.advance(STEP)
	await get_tree().process_frame
	var filled := centre_blockers(bare, true)
	bare.free()
	if filled.is_empty():
		return ""
	return "%s/own dot: %s" % [String(def.id).trim_prefix(AwSpawnProvider.id_prefix), " ".join(filled)]


func _check(label: String, ok: bool, lines: PackedStringArray = PackedStringArray()) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("  %s %s" % ["ok  " if ok else "FAIL", label])
	for line in lines:
		print("      " + line)


static func _rays(wide: bool, window: float) -> Array[Vector3]:
	var polar: Array[Vector2] = [Vector2.ZERO]
	for k in 8:
		polar.append(Vector2(RING, k * 45.0))
	if window > 0.0:
		for k in 8:
			polar.append(Vector2(window, k * 45.0))
	if wide:
		for a: float in WIDE_ANGLES:
			polar.append(Vector2(WIDE, a))
	var out: Array[Vector3] = []
	for ray: Vector2 in polar:
		var t := tan(deg_to_rad(ray.x))
		out.append(Vector3(t * cos(deg_to_rad(ray.y)), t * sin(deg_to_rad(ray.y)), -1.0).normalized())
	return out


static func _to_view(view: AwViewModel, node: Node3D) -> Transform3D:
	var base: Transform3D = view._animated.transform * view._aim_node.transform * view._holder.transform
	return base * (view._holder.global_transform.affine_inverse() * node.global_transform)


static func _is_reticle(mat: Material) -> bool:
	return mat != null and mat.resource_name.to_lower().begins_with("reticle")


## "surface@depth" for every opaque gun, sight or arm surface a centre ray meets.
static func centre_blockers(view: AwViewModel, wide: bool, window := 0.0) -> Array[String]:
	var tris: Array[TriangleMesh] = []
	var xfs: Array[Transform3D] = []
	var names: Array[String] = []
	for mi: MeshInstance3D in view._holder.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or not mi.is_visible_in_tree() or mi.name == &"Reticle":
			continue
		for s in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(s)
			if _is_reticle(mat) or (mat is BaseMaterial3D and (mat as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED):
				continue
			var tm := _surface_triangles(mi.mesh, s)
			if tm != null:
				tris.append(tm)
				xfs.append(_to_view(view, mi))
				var owner_tag := "optic:" if str(mi.get_path()).contains("socket_optic") else "gun:"
				names.append("%s%s/%s" % [owner_tag, mi.name, mat.resource_name if mat != null else str(s)])
	var view_inv := view.global_transform.affine_inverse()
	if view._arms != null:
		for mi: MeshInstance3D in view._arms.find_children("*", "MeshInstance3D", true, false):
			if mi.mesh == null or not mi.is_visible_in_tree():
				continue
			var skeleton := mi.get_node_or_null(mi.skeleton) as Skeleton3D if mi.get_skin_reference() != null else null
			var skinned := Centre.skinned_triangles(mi, skeleton) if skeleton != null else mi.mesh.generate_triangle_mesh()
			if skinned != null:
				tris.append(skinned)
				xfs.append(view_inv * (skeleton.global_transform if skeleton != null else mi.global_transform))
				names.append("arm:" + mi.name)
	var out: Array[String] = []
	for j in tris.size():
		var inv := xfs[j].affine_inverse()
		for dir in _rays(wide, window):
			var from := inv * (dir * NEAR)
			var hit := tris[j].intersect_ray(from, inv.basis * dir)
			if not hit.is_empty():
				out.append("%s@%.3f(ray %.1f deg)" % [names[j], -(xfs[j] * (hit.position as Vector3)).z, rad_to_deg(dir.angle_to(Vector3.FORWARD))])
				break
	return out


static func _surface_triangles(mesh: Mesh, s: int) -> TriangleMesh:
	var arrays := mesh.surface_get_arrays(s)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var index: Variant = arrays[Mesh.ARRAY_INDEX]
	var faces := PackedVector3Array()
	if index != null and not (index as PackedInt32Array).is_empty():
		for i in (index as PackedInt32Array):
			faces.append(verts[i])
	else:
		faces = verts
	if faces.is_empty():
		return null
	var tm := TriangleMesh.new()
	return tm if tm.create_from_faces(faces) else null


## The half angle the fitted optic's glass fills, in degrees; 0 with no glass.
static func window_angle(view: AwViewModel) -> float:
	for part: Node3D in view._dressed.get("parts", []):
		for mi: MeshInstance3D in part.find_children("*_glass", "MeshInstance3D", true, false):
			var box := _to_view(view, mi) * mi.mesh.get_aabb()
			return rad_to_deg(atan(minf(box.size.x, box.size.y) * 0.5 / -box.get_center().z))
	return 0.0


## The angle the fitted optic's `reticle` dot fills across, in degrees, or -1 with none.
static func dot_angle(view: AwViewModel) -> float:
	for part: Node3D in view._dressed.get("parts", []):
		for mi: MeshInstance3D in part.find_children("reticle", "MeshInstance3D", true, false):
			var box := _to_view(view, mi) * mi.mesh.get_aabb()
			return rad_to_deg(2.0 * atan(minf(box.size.x, box.size.y) * 0.5 / -box.get_center().z))
	return -1.0


## The first lens surface of the fitted optic that hides what is behind it, or empty.
static func opaque_lens(view: AwViewModel) -> String:
	for part: Node3D in view._dressed.get("parts", []):
		for mi: MeshInstance3D in part.find_children("*", "MeshInstance3D", true, false):
			for s in mi.mesh.get_surface_count():
				var mat := mi.get_active_material(s) as BaseMaterial3D
				if mat == null or not mat.resource_name.to_lower().contains("glass"):
					continue
				if mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED or mat.albedo_color.a > LENS_ALPHA:
					return "%s alpha %.2f" % [mat.resource_name, mat.albedo_color.a]
	return ""


## The first fitted `*_glass` mesh with a normal that is neither along the view axis nor across it, or "": bent normals on a
## glossy flat pane light it in round spots (the holo's specks).
static func bent_pane(view: AwViewModel) -> String:
	for part: Node3D in view._dressed.get("parts", []):
		for mi: MeshInstance3D in part.find_children("*_glass", "MeshInstance3D", true, false):
			for s in mi.mesh.get_surface_count():
				var normals: PackedVector3Array = mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_NORMAL]
				for n: Vector3 in normals:
					if absf(n.z) > BENT_LOW and absf(n.z) < BENT_HIGH:
						return "%s normal z %.2f" % [mi.name, n.z]
	return ""


## The angle off the view axis of the fitted optic's reticle (the middle of its bounds), or -1 with none shown.
static func reticle_angle(view: AwViewModel) -> float:
	var box := AABB()
	var seen := false
	for part: Node3D in view._dressed.get("parts", []):
		for mi: MeshInstance3D in part.find_children("*", "MeshInstance3D", true, false):
			if not mi.is_visible_in_tree():
				continue
			for s in mi.mesh.get_surface_count():
				if not _is_reticle(mi.mesh.surface_get_material(s)):
					continue
				var xf := _to_view(view, mi)
				for v: Vector3 in mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
					if seen:
						box = box.expand(xf * v)
					else:
						box = AABB(xf * v, Vector3.ZERO)
						seen = true
	if not seen:
		return -1.0
	var c := box.get_center()
	return rad_to_deg(Vector2(c.x, c.y).length() / maxf(-c.z, 0.0001)) if c.z < 0.0 else 180.0
