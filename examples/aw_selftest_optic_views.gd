extends Node

## Every weapon as sold: hip and aimed views agree about the optic. No collimated sight without a fitted optic (the gun's own
## irons, on the screen centre, instead); a gun with its own scope is a scope in both views.
## Run: godot --headless --path . res://examples/aw_selftest_optic_views.tscn

const SETTLE := 90
const STEP := 0.02
## The most the sight line's rear and front points may sit off the view axis, degrees.
const LINE_OFF := 0.25
## Guns whose model carries no iron sights at all (the M134 has none): aimed along the written hold, still with no optic.
const NO_SIGHTS := ["minigun"]
## The front sight is seen when the first thing met by a ray within this many degrees of the centre is at its depth.
const FRONT_WITHIN := 0.6
const FRONT_DEPTH := 0.03
## The meshes are cast at this many times their size: the engine's ray test takes a triangle of a few square millimetres for one that is
## parallel to the ray and misses it, and a front blade is made of those.
const CAST_SCALE := 100.0

## How far ahead of the optic's eye end its window may sit, metres (the rail alone reaches 0.012 past it).
const WINDOW_DEPTH := 0.016
var _checks := 0
var _failures := 0


func _ready() -> void:
	print("fc-weapons hip/aim optic self-test")
	AwWeaponPose.breathing = false
	AwAttachmentPack.register_art()
	var rows := AwSpawnProvider.art_rows()
	var camera := Camera3D.new()
	camera.fov = 75.0
	add_child(camera)
	var phantom := PackedStringArray()
	var off := PackedStringArray()
	var unseen := PackedStringArray()
	var guns := 0
	for def in AwSpawnProvider.weapon_defs():
		if not rows.has(def.id):
			continue
		var short := String(def.id).trim_prefix(AwSpawnProvider.id_prefix)
		var art := AwWeaponVisual.make(def.id)
		AwArtDress.apply(art, rows[def.id])
		var view := AwViewModel.new()
		view.show_arms = true
		camera.add_child(view)
		view.equip(art)
		for _i in SETTLE:
			view.advance(STEP)
		await get_tree().process_frame
		var hip := _optic_shown(view)
		view.aim(true)
		for _i in SETTLE:
			view.advance(STEP)
		await get_tree().process_frame
		var aimed := _optic_shown(view)
		guns += 1
		if not hip.is_empty() or not aimed.is_empty() or art.sight_red_dot:
			phantom.append("%s: hip [%s], aimed [%s], built-in red dot %s" % [short, " ".join(hip), " ".join(aimed), art.sight_red_dot])
		var how := "scope" if art.aim_scoped else ("off" if not art.aim_enabled else "irons")
		if art.aim_enabled and not art.aim_scoped and str(rows[def.id].get("motion", "")) not in ["melee", "throw"] and short not in NO_SIGHTS:
			var points := view.sight_points()
			if points.is_empty():
				off.append("%s: no sight line (aims at a written hold)" % short)
				how = "written hold"
			else:
				var worst := maxf(_off_axis(points.rear), _off_axis(points.front))
				how = "irons %.3f deg%s" % [worst, " built" if view._sight != null and view._sight.name != &"OwnSight" else " own"]
				if worst > LINE_OFF:
					off.append("%s: %.2f deg off the screen centre" % [short, worst])
				var hider := _front_hider(view, -(points.front as Vector3).z)
				if not hider.is_empty():
					unseen.append("%s: front sight at depth %.3f is behind %s" % [short, -(points.front as Vector3).z, hider])
		print("    %s: %s" % [short, how])
		view.free()
	_check("every weapon was equipped (%d)" % guns, guns >= 25)
	_check("no gun shows an optic it does not carry, at the hip or aimed (%d bad)" % phantom.size(), phantom.is_empty(), phantom)
	_check("every unscoped gun's sight line is on the screen centre aimed (%d bad)" % off.size(), off.is_empty(), off)
	_check("every unscoped gun's front sight is seen from the eye aimed (%d bad)" % unseen.size(), unseen.is_empty(), unseen)
	print("")
	var deep := _deep_windows()
	_check("every see-through optic's window and reticle sit at the eye end, so the hip shows them (%d bad)" % deep.size(), deep.is_empty(), deep)
	print("%d checks, %d failed" % [_checks, _failures])
	print("RESULT: %s" % ("PASS" if _failures == 0 else "FAIL"))
	get_tree().quit(0 if _failures == 0 else 1)


## Empty when the eye sees the gun itself at [param depth] beside the screen centre, else what it meets instead: a front sight that is
## missing, off to a side or hidden behind the body or a hand leaves the aimed picture with nothing to aim by.
static func _front_hider(view: AwViewModel, depth: float) -> String:
	var to_view: Transform3D = view._animated.transform * view._aim_node.transform * view._holder.transform
	var holder_inv: Transform3D = view._holder.global_transform.affine_inverse()
	var tris: Array[TriangleMesh] = []
	var xfs: Array[Transform3D] = []
	var names := PackedStringArray()
	for mi: MeshInstance3D in view._holder.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		var faces := Transform3D(Basis.from_scale(Vector3.ONE * CAST_SCALE), Vector3.ZERO) * mi.mesh.get_faces()
		var tm := TriangleMesh.new()
		if tm.create_from_faces(faces):
			tris.append(tm)
			xfs.append(to_view * (holder_inv * mi.global_transform) * Transform3D(Basis.from_scale(Vector3.ONE / CAST_SCALE), Vector3.ZERO))
			names.append(mi.name)
	var met := PackedStringArray()
	for step in 13:
		var down := FRONT_WITHIN * step / 12.0
		for side: float in [0.0, -0.1, 0.1]:
			var dir := Vector3(tan(deg_to_rad(side)), -tan(deg_to_rad(down)), -1.0).normalized()
			var first := INF
			var by := "nothing"
			for j in tris.size():
				var inv := xfs[j].affine_inverse()
				var hit := tris[j].intersect_ray(inv * Vector3.ZERO, inv.basis * dir)
				var deep := INF if hit.is_empty() else -(xfs[j] * (hit.position as Vector3)).z
				if deep < first:
					first = deep
					by = "%s at %.3f" % [names[j], deep]
			if absf(first - depth) <= FRONT_DEPTH:
				return ""
			if by not in met:
				met.append(by)
	return ", ".join(met.slice(0, 6))


## The names of the collimated-sight pieces drawn now.
static func _optic_shown(view: AwViewModel) -> PackedStringArray:
	var shown := PackedStringArray()
	var red := AwViewModel.SightFit.red_of(view._sight) if view._sight != null else null
	if red == null:
		return shown
	for piece: Node in red.get_children():
		if piece is Node3D and (piece as Node3D).is_visible_in_tree():
			shown.append(piece.name)
	return shown


## Windows and reticles further than [constant WINDOW_DEPTH] ahead of their optic's eye end: from the hip the housing hides them.
static func _deep_windows() -> PackedStringArray:
	var bad := PackedStringArray()
	for id: StringName in [&"holo", &"red_dot", &"prism_3x"]:
		var part := AwModelCache.instantiate_merged(str(AwAttachmentArt.of(id).get("path", "")))
		if part == null:
			bad.append("%s: no model" % id)
			continue
		var back := -INF
		var seen := {}
		for mesh: MeshInstance3D in part.find_children("*", "MeshInstance3D", true, false):
			var end := mesh.get_aabb().end.z
			back = maxf(back, end)
			if mesh.name.ends_with("_glass") or mesh.name.begins_with("reticle"):
				seen[String(mesh.name)] = end
		if seen.size() < 2:
			bad.append("%s: no window or no reticle" % id)
		for piece: String in seen:
			if back - float(seen[piece]) > WINDOW_DEPTH:
				bad.append("%s %s is %.3f m ahead of the eye end" % [id, piece, back - float(seen[piece])])
		part.free()
	return bad


static func _off_axis(point: Vector3) -> float:
	return rad_to_deg(point.angle_to(Vector3.FORWARD))


func _check(label: String, ok: bool, lines: PackedStringArray = PackedStringArray()) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("  %s %s" % ["ok  " if ok else "FAIL", label])
	for line in lines:
		print("      " + line)
