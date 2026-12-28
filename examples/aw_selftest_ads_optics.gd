extends Node

## Every gun x every optic it takes, aimed: a ray from the eye down the screen centre (and a small cone round it) meets no opaque surface, the lens is see-through and the reticle is on the shot axis.
## A 6x scope (full scope picture) must instead take the gun off the screen. Each bad pair is one line.
## Run: godot --headless --path . res://examples/aw_selftest_ads_optics.tscn

const Centre := preload("res://examples/aw_selftest_centre.gd")
## Cone half angles in degrees: centre, a ring, and a wider upper half for `wide` callers.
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
## Guns aimed bare over irons, the ring their rear sight is looked for in and the fewest rays of 16 that must meet it.
## battle_rifle is not here: its ring is wider than the rays look.
const BARE_IRONS: Array[String] = ["rifle", "lmg"]
const REAR_RING := 1.2
const REAR_RAYS := 3
## The loose-piece grid (see loose_pieces): its cell, and its half width in cells (6 degrees).
const ISLAND_STEP := 0.05
const ISLAND_HALF := 120
## Guns whose sight picture must be all one piece with the gun: a stub the cut leaves hanging in the air fails.
const WHOLE_IRONS: Array[String] = ["battle_rifle", "carbine", "lmg", "rifle"]
## The added iron-sight parts of the guns that aim over them bare: a fitted optic takes every one of them off.
const ADDED_IRONS: Dictionary[String, Array] = {
	"smg": ["rear_base", "rear_ring", "front_post", "front_bead"],
	"shotgun": ["rear_base", "rear_ring", "front_post", "front_bead"],
}
const HANDS_FOV := 60.0
const RASTER_W := 192
const RASTER_H := 108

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
	var irons := PackedStringArray()
	var loose := PackedStringArray()
	var dotted := PackedStringArray()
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
				var angle := reticle_angle(view, id == &"prism_4x")
				if angle < 0.0 or angle > RETICLE_OFF:
					off.append("%s: %s" % [tag, "no reticle shown" if angle < 0.0 else "%.2f deg" % angle])
			view.free()
		await _held_faults(def, rows, camera, irons, loose, dotted)
	_check("a good many gun x optic pairs were aimed (%d)" % pairs, pairs >= 30)
	_check("nothing opaque lies on the screen centre of any pair (%d bad)" % blocked.size(), blocked.is_empty(), blocked)
	_check("every lens is see-through (%d bad)" % opaque.size(), opaque.is_empty(), opaque)
	_check("every reticle is on the view axis (%d bad)" % off.size(), off.is_empty(), off)
	_check("a scope takes the gun off the screen (%d bad)" % uncovered.size(), uncovered.is_empty(), uncovered)
	_check("every window and dot is big enough to read (%d bad)" % small.size(), small.is_empty(), small)
	_check("every window's face is flat, so no light glints off it in spots (%d bad)" % bent.size(), bent.is_empty(), bent)
	_check_held(irons, loose)
	var handless := await _handless(rows, camera)
	_check("an aimed gun without a scope draws no arm or hand (%d bad)" % handless.size(), handless.is_empty(), handless)
	_check("no gun with nothing fitted shows a dot when aimed (%d bad)" % dotted.size(), dotted.is_empty(), dotted)
	await _iron_rule(rows, cat, camera)
	print("")
	print("%d checks, %d failed" % [_checks, _failures])
	print("RESULT: %s" % ("PASS" if _failures == 0 else "FAIL"))
	get_tree().quit(0 if _failures == 0 else 1)


## Iron sights unless an optic is fitted: each [constant ADDED_IRONS] gun refitted in hand, bare, then every optic, then bare.
func _iron_rule(rows: Dictionary, cat: Variant, camera: Camera3D) -> void:
	var bad := PackedStringArray()
	var asked := 0
	var covered := 0
	for def in AwSpawnProvider.weapon_defs():
		var short := String(def.id).trim_prefix(AwSpawnProvider.id_prefix)
		if not ADDED_IRONS.has(short) or not rows.has(def.id):
			continue
		var art := AwWeaponVisual.make(def.id)
		AwArtDress.apply(art, rows[def.id])
		var view := AwViewModel.new()
		camera.add_child(view)
		view.equip(art)
		var optics: Array = cat.choices_for(def).get(GSWeaponAttachment.MOUNT_OPTIC, [])
		var steps: Array[StringName] = [&""]
		for id: StringName in optics:
			steps.append_array([id, &""])
		covered += 1 if not optics.is_empty() else 0
		for id in steps:
			var fit := GSWeaponFitting.make(def.id)
			if id != &"":
				fit.fit(GSWeaponAttachment.MOUNT_OPTIC, id)
				asked += 1
			view.set_fitting(fit)
			# The hip, part way up and fully aimed: the rear pieces fade in with the aim.
			view.aim(false)
			for _i in SETTLE:
				view.advance(STEP)
			_iron_faults(view, short, id, "hip", bad)
			view.aim(true)
			for _i in 5:
				view.advance(STEP)
			_iron_faults(view, short, id, "raising", bad)
			for _i in SETTLE:
				view.advance(STEP)
			_iron_faults(view, short, id, "aimed", bad)
			await get_tree().process_frame
		view.free()
	_check("iron sights aim unless an optic is fitted, then only the optic (%d guns, %d fittings, %d bad)" % [covered, asked, bad.size()], covered == ADDED_IRONS.size() and bad.is_empty(), bad)


## With an optic no added sight part shows and the sight line is the optic's; bare, the line is the irons' and aimed every part shows.
func _iron_faults(view: AwViewModel, short: String, optic: StringName, pose: String, bad: PackedStringArray) -> void:
	var tag := "%s/%s %s" % [short, optic if optic != &"" else &"bare", pose]
	# A long scope leaves the gun's own line alone: its picture takes the gun off the screen instead.
	var fitted: bool = view._sight_line.get("fitted", false) or view._dressed.get("scoped", false)
	if fitted != (optic != &""):
		bad.append("%s: aims over the %s" % [tag, "optic" if fitted else "irons"])
	for part: String in ADDED_IRONS[short]:
		var node := view.weapon_node().find_child(part, true, false) as Node3D
		if node == null:
			bad.append("%s: no %s" % [tag, part])
		elif optic != &"" and node.visible:
			bad.append("%s: %s shows" % [tag, part])
		elif optic == &"" and pose == "aimed" and not node.visible:
			bad.append("%s: %s hidden" % [tag, part])


## The bare-iron checks over every gun held plain; `_held_faults` filled the lists.
func _check_held(irons: PackedStringArray, loose: PackedStringArray) -> void:
	_check("the bare iron sights survive the sight cut (%d bad)" % irons.size(), irons.is_empty(), irons)
	_check("no piece of a gun hangs free in the sight picture (%d bad)" % loose.size(), loose.is_empty(), loose)
	var grip := _grip_faults()
	_check("the angled grip is a wedge along the rail, not a tilted box (%d bad)" % grip.size(), grip.is_empty(), grip)


## Every unscoped weapon aimed with its arms: those whose arms or hands still show on screen.
func _handless(rows: Dictionary, camera: Camera3D) -> PackedStringArray:
	var bad := PackedStringArray()
	var measured := 0
	for def in AwSpawnProvider.weapon_defs():
		if not rows.has(def.id):
			continue
		var art := AwWeaponVisual.make(def.id)
		AwArtDress.apply(art, rows[def.id])
		var view := AwViewModel.new()
		view.show_arms = true
		view.ads_rules = AwAdsRules.new()
		camera.add_child(view)
		view.equip(art)
		view.aim(true)
		for _i in SETTLE:
			view.advance(STEP)
		await get_tree().process_frame
		if not view.has_scope() and view.can_aim():
			measured += 1
			var share := hands_share(view, camera)
			if share > 0.0:
				bad.append("%s: %.4f" % [String(def.id).trim_prefix(AwSpawnProvider.id_prefix), share])
		view.free()
	if measured == 0:
		bad.append("no weapon measured")
	return bad


## The share of the screen the view model's arms show at, drawn in software with a depth buffer so the gun hides them.
static func hands_share(view: AwViewModel, camera: Camera3D) -> float:
	var depth := PackedFloat32Array()
	depth.resize(RASTER_W * RASTER_H)
	var arm := PackedByteArray()
	arm.resize(RASTER_W * RASTER_H)
	var tangent := tan(deg_to_rad(HANDS_FOV * 0.5)) * view.aim_fov_scale()
	var inverse := camera.global_transform.affine_inverse()
	for node: MeshInstance3D in view.find_children("*", "MeshInstance3D", true, false):
		if node.mesh == null or not node.is_visible_in_tree():
			continue
		var id := 1 if view._arms != null and view._arms.is_ancestor_of(node) else 2
		var placed := inverse * node.global_transform
		var faces := node.mesh.get_faces()
		for i in range(0, faces.size(), 3):
			_raster(placed * faces[i], placed * faces[i + 1], placed * faces[i + 2], id, tangent, depth, arm)
	return float(arm.count(1)) / float(RASTER_W * RASTER_H)


## One camera-space triangle into the depth buffer; one reaching behind the near plane is left out.
static func _raster(a: Vector3, b: Vector3, c: Vector3, id: int, tangent: float, depth: PackedFloat32Array,
		who: PackedByteArray) -> void:
	if a.z > -NEAR or b.z > -NEAR or c.z > -NEAR:
		return
	var p := _pixel(a, tangent)
	var q := _pixel(b, tangent)
	var r := _pixel(c, tangent)
	var area := (q - p).cross(r - p)
	if absf(area) < 1e-9:
		return
	for y in range(maxi(floori(minf(p.y, minf(q.y, r.y))), 0), mini(ceili(maxf(p.y, maxf(q.y, r.y))), RASTER_H - 1) + 1):
		for x in range(maxi(floori(minf(p.x, minf(q.x, r.x))), 0), mini(ceili(maxf(p.x, maxf(q.x, r.x))), RASTER_W - 1) + 1):
			var at := Vector2(x + 0.5, y + 0.5)
			var u := (r - q).cross(at - q) / area
			var v := (p - r).cross(at - r) / area
			var w := 1.0 - u - v
			if u < 0.0 or v < 0.0 or w < 0.0:
				continue
			var near_first := u / -a.z + v / -b.z + w / -c.z
			var k := y * RASTER_W + x
			if near_first > depth[k]:
				depth[k] = near_first
				who[k] = id


static func _pixel(v: Vector3, tangent: float) -> Vector2:
	var tall := v.y / -v.z / tangent
	var wide := v.x / -v.z / (tangent * float(RASTER_W) / RASTER_H)
	return Vector2((wide * 0.5 + 0.5) * RASTER_W, (0.5 - tall * 0.5) * RASTER_H)


## A gun aimed with nothing fitted: adds its faults to the lists.
func _held_faults(def: Variant, rows: Dictionary, camera: Camera3D, irons: PackedStringArray, loose: PackedStringArray,
		dotted: PackedStringArray) -> void:
	var short := String(def.id).trim_prefix(AwSpawnProvider.id_prefix)
	var plain := AwWeaponVisual.make(def.id)
	AwArtDress.apply(plain, rows[def.id])
	var held := AwViewModel.new()
	camera.add_child(held)
	held.equip(plain)
	held.aim(true)
	for _i in SETTLE:
		held.advance(STEP)
	await get_tree().process_frame
	for dot: String in [AwViewModel.SightFit.GLOW_NODE_NAME, AwViewModel.SightFit.RED_DOT_NAME]:
		for node: Node3D in held._holder.find_children(dot, "Node3D", true, false):
			if node.is_visible_in_tree():
				dotted.append("%s: %s" % [short, dot])
	if short in BARE_IRONS:
		var near := rear_sight_rays(held)
		if near < REAR_RAYS:
			irons.append("%s: %d of 16 rays at %.1f deg meet the sight" % [short, near, REAR_RING])
	if short in WHOLE_IRONS:
		for piece in loose_pieces(held):
			loose.append("%s: %s" % [short, piece])
	held.free()


func _check(label: String, ok: bool, lines: PackedStringArray = PackedStringArray()) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("  %s %s" % ["ok  " if ok else "FAIL", label])
	for line in lines:
		print("      " + line)


## The angled grip's body: flat along the rail (part y 0 and down), deeper at the muzzle end than at the rear.
static func _grip_faults() -> PackedStringArray:
	var part: Node = (load("res://addons/fc_weapons/assets/attachments/angled_grip.tscn") as PackedScene).instantiate()
	var body := part.find_child("ramp", true, false) as MeshInstance3D
	var faults := PackedStringArray()
	if body == null:
		faults.append("no ramp mesh")
	else:
		var faces := body.mesh.get_faces()
		var box := body.mesh.get_aabb()
		var along := Vector2(box.end.z, box.position.z)
		var front := 0.0
		var rear := 0.0
		for v in faces:
			if v.y > box.end.y - 0.002:
				along = Vector2(minf(along.x, v.z), maxf(along.y, v.z))
			if v.z < box.get_center().z:
				front = minf(front, v.y)
			else:
				rear = minf(rear, v.y)
		if box.end.y > 0.0005:
			faults.append("pokes up through the rail, top %.4f" % box.end.y)
		if along.y - along.x < 0.07:
			faults.append("top face spans %.3f m of the rail" % maxf(along.y - along.x, 0.0))
		if front > rear - 0.005:
			faults.append("front %.3f is not deeper than rear %.3f" % [front, rear])
	part.free()
	return faults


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


## How many of 16 rays [constant REAR_RING] degrees off the aim point meet the gun: its rear sight stands there.
static func rear_sight_rays(view: AwViewModel) -> int:
	var met := {}
	for mi: MeshInstance3D in view._holder.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		var tris := mi.mesh.generate_triangle_mesh()
		if tris == null:
			continue
		var space := _to_view(view, mi)
		var into := space.affine_inverse()
		var t := tan(deg_to_rad(REAR_RING))
		for k in 16:
			var dir := Vector3(t * cos(TAU * k / 16.0), t * sin(TAU * k / 16.0), -1.0).normalized()
			if not tris.intersect_ray(into * (dir * NEAR), into.basis * dir).is_empty():
				met[k] = true
	return met.size()


## Each piece of the aimed picture round the aim point that hangs free of the gun: cells of a [constant ISLAND_STEP] degree
## grid the gun fills, joined across one empty cell, with no path to the grid's bottom row.
static func loose_pieces(view: AwViewModel) -> PackedStringArray:
	var filled := {}
	for mi: MeshInstance3D in view._holder.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		var tris := mi.mesh.generate_triangle_mesh()
		if tris == null:
			continue
		var space := _to_view(view, mi)
		var into := space.affine_inverse()
		var cells := _cells(space, mi.mesh.get_aabb())
		for x in range(cells.position.x, cells.end.x):
			for y in range(cells.position.y, cells.end.y):
				var dir := Vector3(tan(deg_to_rad(x * ISLAND_STEP)), tan(deg_to_rad(y * ISLAND_STEP)), -1.0)
				if not filled.has(Vector2i(x, y)) and not tris.intersect_ray(into.origin, into.basis * dir).is_empty():
					filled[Vector2i(x, y)] = true
	var loose := PackedStringArray()
	var seen := {}
	for start: Vector2i in filled:
		if seen.has(start):
			continue
		var piece: Array[Vector2i] = [start]
		seen[start] = true
		var lowest := start.y
		var sum := Vector2.ZERO
		var at := 0
		while at < piece.size():
			var cell := piece[at]
			at += 1
			lowest = mini(lowest, cell.y)
			sum += Vector2(cell)
			for dx in range(-2, 3):
				for dy in range(-2, 3):
					var near := cell + Vector2i(dx, dy)
					if filled.has(near) and not seen.has(near):
						seen[near] = true
						piece.append(near)
		if lowest > -ISLAND_HALF:
			var mid := sum / piece.size() * ISLAND_STEP
			loose.append("%d cells round (%.2f, %.2f) deg" % [piece.size(), mid.x, mid.y])
	return loose


## The loose-piece grid's cells a mesh's box can cover; all of them when the box reaches behind the eye.
static func _cells(space: Transform3D, box: AABB) -> Rect2i:
	var all := Rect2i(-ISLAND_HALF, -ISLAND_HALF, ISLAND_HALF * 2 + 1, ISLAND_HALF * 2 + 1)
	var low := Vector2(INF, INF)
	var high := -low
	for i in 8:
		var corner := space * box.get_endpoint(i)
		if corner.z > -NEAR:
			return all
		var at := Vector2(rad_to_deg(atan(corner.x / -corner.z)), rad_to_deg(atan(corner.y / -corner.z))) / ISLAND_STEP
		low = low.min(at)
		high = high.max(at)
	var from := Vector2i(low.floor())
	return all.intersection(Rect2i(from, Vector2i(high.ceil()) - from + Vector2i.ONE))


static func _to_view(view: AwViewModel, node: Node3D) -> Transform3D:
	var base: Transform3D = view._animated.transform * view._aim_node.transform * view._holder.transform
	return base * (view._holder.global_transform.affine_inverse() * node.global_transform)


static func _is_reticle(mat: Material) -> bool:
	return mat != null and mat.resource_name.to_lower().begins_with("reticle")


## Whether [param mat] lets the view through: a transparent standard material, or an optic's glass pane thin enough.
static func see_through(mat: Material) -> bool:
	if mat is ShaderMaterial:
		var density: Variant = (mat as ShaderMaterial).get_shader_parameter(&"density")
		return density != null and float(density) <= LENS_ALPHA
	return mat is BaseMaterial3D and (mat as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED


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
			if _is_reticle(mat) or see_through(mat):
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
				var mat := mi.get_active_material(s)
				if mat == null or not (mat.resource_name.to_lower().contains("glass") or mat.resource_name.begins_with("lens")):
					continue
				var alpha := (mat as BaseMaterial3D).albedo_color.a if mat is BaseMaterial3D else 0.0
				if not see_through(mat) or alpha > LENS_ALPHA:
					return "%s is not see-through (alpha %.2f)" % [mat.resource_name, alpha]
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


## The angle off the view axis of the fitted optic's aim point, or -1 with none shown: the middle of the reticle's bounds, or their
## top edge for a [param chevron], which is aimed with its apex (the middle lies half its height below the mark).
static func reticle_angle(view: AwViewModel, chevron := false) -> float:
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
	if chevron:
		c.y = box.end.y
	return rad_to_deg(Vector2(c.x, c.y).length() / maxf(-c.z, 0.0001)) if c.z < 0.0 else 180.0
