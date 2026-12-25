extends Node

## Bare guns aimed over their irons, measured from the eye through the hands lens: how much of the lower view the gun and hands take, how near
## the eye its closest part is, whether the view over the sight line is open, and how far the muzzle flash reaches over the sights.
## Run: godot --headless --path . res://examples/aw_selftest_aim_view.tscn

const Optics := preload("res://examples/aw_selftest_ads_optics.gd")
const Centre := preload("res://examples/aw_selftest_centre.gd")

## The guns players aimed into their own stock, hands or flash.
const GUNS: Array[StringName] = [&"bullpup", &"rifle", &"carbine", &"burst_rifle", &"lmg", &"smg", &"shotgun", &"revolver", &"derringer", &"launcher", &"machine_pistol", &"quad_launcher", &"grenade_launcher", &"beamer"]
## No part of an aimed gun is nearer the eye than this, metres: what is nearer is stock, a blur across the lower view.
const NEAREST := 0.2
## The widest the gun may be from the row below the sights to the bottom of the view, degrees (the view is 80 wide).
const WIDE_MAX := 10.0
const LOW_ROWS: Array[float] = [-3.0, -4.0, -6.0, -8.0, -10.0, -14.0, -18.0, -22.0, -25.0]
## Over the sight line, where the target stands: the gun and hands may take this much of a row 20 degrees wide.
const OVER_MAX := 3.0
const OVER_ROWS: Array[float] = [1.0, 2.0, 4.0, 6.0]
## The hands stay off the rows right under the sights, degrees.
const HANDS_MAX := 3.0
const HAND_ROWS: Array[float] = [-1.0, -2.0, -3.0, -4.0]
## The aimed flash: its top edge over the sight line and its reach from the muzzle, degrees.
const FLASH_OVER := 0.8
const FLASH_REACH := 3.0
const SHOTS := 8
## The guns whose stock is cut off square to the eye. A dark hollow there read as looking into a muzzle: the end is flat (metres behind
## the cut) and no part of it is near black.
const CUT_ENDS: Array[StringName] = [&"smg", &"carbine", &"rifle", &"burst_rifle", &"shotgun", &"lmg"]
const END_DEPTH_MAX := 0.002
const END_DARKEST := 0.15
## The cut end is gunmetal: lighter than this it read as a flat grey plate stuck on the back of the gun.
const END_BRIGHTEST := 0.28
## The least share of a cut plate shaded as leaning more than [constant END_LEAN] degrees off the eye: under it the end is one blank panel.
const END_SHADED := 0.25
const END_LEAN := 20.0
## The end's panel stands this proud of the cut at least (a flat one reads as a blank plate) and its middle this near the gun's own, metres:
## the carbine's leaned to the side its charging knob is on.
const END_RELIEF := 0.002
const END_OFF_CENTRE := 0.001
## The long guns that filled the lower view with their back ends: the most of it each may cover, square degrees.
const AREA_MAX := {&"bullpup": 180.0, &"smg": 115.0, &"carbine": 95.0, &"rifle": 85.0, &"burst_rifle": 72.0}
const AREA_ROWS := 25
## The least the rear sight leaves open just over the line, side to side in degrees. The shotgun's notch and the smg's ears left 1.2 and 2.4:
## some 16 pixels of a 1280 wide picture, under a gun ten times as wide.
const WINDOW_MIN := {&"shotgun": 2.6, &"smg": 2.6}
const WINDOW_MAX := 6.0
const WINDOW_ROW := 0.3
const WINDOW_STEP := 0.05
const WINDOW_HALF := 5.0
## The guns whose body stood in front of both hands: the least of the lower view where a hand is what the eye meets, square degrees.
const HANDS_SHOW := {&"beamer": 40.0, &"shotgun": 40.0}
## The most of the gun the gloves may cover, square degrees: wrapped round the stock's comb they hid its whole rear.
const HIDDEN_MAX := {&"shotgun": 5.0}
## Ray spacing and half width of a row, degrees.
const STEP := 0.25
const HALF := 25.0
const OVER_HALF := 10.0

var _checks := 0
var _failures := 0
var _tris: Array[TriangleMesh] = []
var _to_mesh: Array[Transform3D] = []
var _is_arm: Array[bool] = []
## Per mesh: 0 the gun or a sleeve, 1 the right glove, 2 the left.
var _hand: Array[int] = []


func _ready() -> void:
	print("fc-weapons aimed view self-test")
	seed(1)
	AwWeaponPose.breathing = false
	AwAttachmentPack.register_art()
	var rows := AwWeaponArt.weapon_rows("")
	var camera := Camera3D.new()
	camera.fov = 75.0
	add_child(camera)
	for id: StringName in GUNS:
		var art := AwWeaponVisual.make(id)
		AwArtDress.apply(art, rows[id])
		var view := AwViewModel.new()
		view.show_arms = true
		view.ads_rules = AwAdsRules.new()
		camera.add_child(view)
		view.equip(art)
		var hip_flash := view.flash_scale()
		view.aim(true)
		for _i in 90:
			view.advance(0.02)
		await get_tree().process_frame
		_check("%s: a hip shot keeps its full flash" % id, is_equal_approx(hip_flash, 1.0))
		_gather(view)
		_check_gun(id)
		_check_flash(id, view)
		if AREA_MAX.has(id):
			var area := _area()
			_check("%s: the gun leaves the lower view open (%.0f square degrees, at most %.0f)" % [id, area, AREA_MAX[id]], area <= AREA_MAX[id])
			if id != &"bullpup":  # its body already sat a degree under the sights before the eye moved
				var hits := Centre.centre_hits(view)
				_check("%s: only the sights sit at the centre (%s)" % [id, " ".join(hits)], hits.is_empty())
		if WINDOW_MIN.has(id):
			var open := _window(view)
			_check("%s: a rear sight is drawn, open enough to aim through (%.2f degrees, %.1f to %.1f)" % [id, open, WINDOW_MIN[id], WINDOW_MAX], open >= WINDOW_MIN[id] and open <= WINDOW_MAX)
		if HANDS_SHOW.has(id):
			var h := _hand_report()
			_check("%s: the gun leaves the gloves in view (%.0f square degrees, at least %.0f)" % [id, h[0] + h[2], HANDS_SHOW[id]], h[0] + h[2] >= HANDS_SHOW[id])
			if HIDDEN_MAX.has(id):
				_check("%s: the gloves leave the gun in view (%.0f square degrees of it covered, %.0f allowed)" % [id, h[5], HIDDEN_MAX[id]], h[5] <= HIDDEN_MAX[id])
		if id in CUT_ENDS:
			_check_cut_end(id, view, float(art.ads_cut["z"]))
		view.free()
	print("%d checks, %d failed" % [_checks, _failures])
	print("RESULT: %s" % ("PASS" if _failures == 0 else "FAIL"))
	get_tree().quit(0 if _failures == 0 else 1)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("  %s %s" % ["ok  " if ok else "FAIL", label])


func _check_gun(id: StringName) -> void:
	var near := INF
	var wide := 0.0
	var wide_at := 0.0
	for y: float in LOW_ROWS:
		var row := _row(y, HALF)
		if row.x > wide:
			wide = row.x
			wide_at = y
		near = minf(near, row.z)
	var over := 0.0
	for y: float in OVER_ROWS:
		var row := _row(y, OVER_HALF)
		over = maxf(over, row.x + row.y)
	var hands := 0.0
	for y: float in HAND_ROWS:
		hands = maxf(hands, _row(y, HALF).y)
	_check("%s: nothing of the gun is nearer the eye than %.2f m (%.3f)" % [id, NEAREST, near], near >= NEAREST)
	_check("%s: the gun takes at most %.1f degrees of any row under the sights (%.2f at %.0f)" % [id, WIDE_MAX, wide, wide_at], wide <= WIDE_MAX)
	_check("%s: the view over the sight line is open (%.2f of 20 degrees taken, %.1f allowed)" % [id, over, OVER_MAX], over <= OVER_MAX)
	_check("%s: the hands stay off the sights (%.2f degrees, %.1f allowed)" % [id, hands, HANDS_MAX], hands <= HANDS_MAX)


## The square degrees of the lower view where the gun is what the eye meets first, one row a degree.
func _area() -> float:
	var sum := 0.0
	for k in AREA_ROWS:
		sum += _row(-0.5 - k, HALF).x
	return sum


## The degrees open around the centre inside the rear sight, up to [constant WINDOW_HALF] a side: all of it when no rear sight is drawn.
func _window(view: AwViewModel) -> float:
	var faces := PackedVector3Array()
	for mi: MeshInstance3D in view._holder.find_children("rear_*", "MeshInstance3D", true, false):
		if mi.is_visible_in_tree() and mi.transparency < 0.5:
			# Scaled up: a ray misses a triangle of a few square millimetres, which is all a ring is made of.
			faces.append_array(Transform3D(Basis.from_scale(Vector3.ONE * 100.0)) * Optics._to_view(view, mi) * mi.mesh.get_faces())
	var sight := TriangleMesh.new()
	if faces.is_empty() or not sight.create_from_faces(faces):
		return WINDOW_HALF * 2.0
	var open := 0.0
	for side: float in [-1.0, 1.0]:
		for k in int(WINDOW_HALF / WINDOW_STEP):
			var dir := Vector3(tan(deg_to_rad(side * k * WINDOW_STEP)), tan(deg_to_rad(WINDOW_ROW)), -1.0)
			if not sight.intersect_ray(Vector3.ZERO, dir.normalized()).is_empty():
				break
			open += WINDOW_STEP
	return open


## Fires at full aim and measures the flash core and petals from the eye; the pack flash is drawn at the same scale.
func _check_flash(id: StringName, view: AwViewModel) -> void:
	var fx := AwShotFx.new()
	add_child(fx)
	fx.binbun_flash = false  # without a display the pack flash draws nothing and the core and petals are skipped with it
	fx.first_person_flash_scale = view.flash_scale()
	var muzzle := view.muzzle_transform()
	var eye := view.global_transform.affine_inverse()
	var at := _angles(eye * muzzle.origin)
	var kind := AwWeaponSound.class_for(id, GSWeaponOutcome.KIND_SPAWN if id == &"launcher" else GSWeaponOutcome.KIND_SHOT)
	var top := -INF
	var reach := 0.0
	var parts := 0
	for _shot in SHOTS:
		fx.stop_flashes()
		fx._flash(muzzle, 1.0, kind, id, true)
		for entry: Dictionary in fx._live:
			var node := AwShotFx._node_of(entry) as MeshInstance3D
			if node == null or not (entry["kind"] in [&"flash", &"petal"]):
				continue
			parts += 1
			var box := node.get_aabb()
			for c in 8:
				var a := _angles(eye * (node.global_transform * box.get_endpoint(c)))
				top = maxf(top, a.y)
				reach = maxf(reach, a.distance_to(at))
	fx.free()
	_check("%s: the aimed flash stays under the sights (top %.2f degrees, %.1f allowed)" % [id, top, FLASH_OVER], parts > 0 and top <= FLASH_OVER)
	_check("%s: the aimed flash is small (%.2f degrees from the muzzle, %.1f allowed)" % [id, reach, FLASH_REACH], parts > 0 and reach <= FLASH_REACH)


func _check_cut_end(id: StringName, view: AwViewModel, cut_z: float) -> void:
	var deep := 0.0
	var darkest := INF
	var brightest := 0.0
	var ends := 0
	var area := 0.0
	var leaning := 0.0
	var proud := 0.0
	var panel := 0.0
	var aside := 0.0
	for mi: MeshInstance3D in view._weapon.find_children("*", "MeshInstance3D", true, false):
		for s in (mi.mesh.get_surface_count() if mi.mesh != null else 0):
			var mat := mi.mesh.surface_get_material(s)
			if mat == null or mat.resource_name != "ads_cap":
				continue
			ends += 1
			var arrays := mi.mesh.surface_get_arrays(s)
			# A part the sight hole made keeps an empty placeholder surface, with no colours.
			if arrays[Mesh.ARRAY_COLOR] == null:
				continue
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			for t in range(0, index.size() - 2, 3):
				var a := index[t]
				var b := index[t + 1]
				var c := index[t + 2]
				var size := (points[b] - points[a]).cross(points[c] - points[a]).length()
				area += size
				# The mean of three leaning corners stands nearer the axis than each of them, so take the corners' own lean.
				var lean := (normals[a].angle_to(Vector3.BACK) + normals[b].angle_to(Vector3.BACK) + normals[c].angle_to(Vector3.BACK)) / 3.0
				leaning += size if rad_to_deg(lean) > END_LEAN else 0.0
				if minf(points[a].z, minf(points[b].z, points[c].z)) - cut_z >= END_RELIEF:
					panel += size
					aside += size * (points[a].x + points[b].x + points[c].x) / 3.0
			for p: Vector3 in points:
				deep = maxf(deep, cut_z - p.z)
				proud = maxf(proud, p.z - cut_z)
			for c: Color in arrays[Mesh.ARRAY_COLOR]:
				darkest = minf(darkest, c.get_luminance())
				brightest = maxf(brightest, c.get_luminance())
	_check("%s: the cut end is flat, not a hole into the gun (%.3f m deep, %.3f allowed)" % [id, deep, END_DEPTH_MAX], ends > 0 and deep <= END_DEPTH_MAX)
	_check("%s: no part of the cut end is near black (darkest %.2f, at least %.2f)" % [id, darkest, END_DARKEST], ends > 0 and darkest >= END_DARKEST)
	_check("%s: the cut end is no light panel (brightest %.2f, at most %.2f)" % [id, brightest, END_BRIGHTEST], ends > 0 and brightest <= END_BRIGHTEST)
	var shaded := leaning / area if area > 0.0 else 0.0
	_check("%s: the cut end is shaded, not one blank plate (%.2f of it leans, at least %.2f)" % [id, shaded, END_SHADED], shaded >= END_SHADED)
	_check("%s: the cut end has real relief (%.1f mm proud, at least %.1f)" % [id, proud * 1000.0, END_RELIEF * 1000.0], proud >= END_RELIEF)
	var off := absf(aside / panel) if panel > 0.0 else INF
	_check("%s: the cut end's panel sits on the gun's middle (%.2f mm off, at most %.1f)" % [id, off * 1000.0, END_OFF_CENTRE * 1000.0], off <= END_OFF_CENTRE)


static func _angles(p: Vector3) -> Vector2:
	return Vector2(rad_to_deg(atan2(p.x, -p.z)), rad_to_deg(atan2(p.y, -p.z)))


## The view's opaque triangles in view space, gun and hands apart.
func _gather(view: AwViewModel) -> void:
	_tris.clear()
	_to_mesh.clear()
	_is_arm.clear()
	_hand.clear()
	for mi: MeshInstance3D in view._holder.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or not mi.is_visible_in_tree() or (view._arms != null and view._arms.is_ancestor_of(mi)):
			continue
		for s in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(s)
			if Optics._is_reticle(mat) or (mat is BaseMaterial3D and (mat as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED):
				continue
			_keep(Optics._surface_triangles(mi.mesh, s), Optics._to_view(view, mi), false)
	if view._arms == null:
		return
	var inv_view := view.global_transform.affine_inverse()
	for mi: MeshInstance3D in view._arms.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		var skeleton := mi.get_node_or_null(mi.skeleton) as Skeleton3D if mi.get_skin_reference() != null else null
		var tm := Centre.skinned_triangles(mi, skeleton) if skeleton != null else mi.mesh.generate_triangle_mesh()
		var side := 0
		if mi.name == &"Hand":
			side = 2 if String(mi.get_parent().name) == "arm-left" else 1
		_keep(tm, inv_view * (skeleton.global_transform if skeleton != null else mi.global_transform), true, side)


func _keep(tm: TriangleMesh, xf: Transform3D, arm: bool, side: int = 0) -> void:
	if tm != null:
		_tris.append(tm)
		_to_mesh.append(xf.affine_inverse())
		_is_arm.append(arm)
		_hand.append(side)


## The lower view, square degrees: each glove's shown and whole silhouette (right, then left), the gun's silhouette, and how much
## of it a glove stands in front of.
func _hand_report() -> PackedFloat32Array:
	var sum := PackedFloat32Array([0, 0, 0, 0, 0, 0])
	for k in AREA_ROWS:
		for x in range(-int(HALF / STEP), int(HALF / STEP) + 1):
			var dir := Vector3(tan(deg_to_rad(x * STEP)), tan(deg_to_rad(-0.5 - k)), -1.0)
			var at: Array[float] = [INF, INF, INF]  # nearest right glove, left glove, gun
			var best := INF
			var who := -1
			for j in _tris.size():
				var from := _to_mesh[j] * (dir * 0.01)
				var way := _to_mesh[j].basis * dir
				var hit := _tris[j].intersect_ray(from, way.normalized())
				if hit.is_empty():
					continue
				var depth := 0.01 + from.distance_to(hit["position"]) / way.length()
				var slot := _hand[j] - 1 if _hand[j] > 0 else (-1 if _is_arm[j] else 2)
				if slot >= 0:
					at[slot] = minf(at[slot], depth)
				if depth < best:
					best = depth
					who = j
			for side in 2:
				if at[side] < INF:
					sum[side * 2 + 1] += STEP
					if _hand[who] == side + 1:
						sum[side * 2] += STEP
			if at[2] < INF:
				sum[4] += STEP
				if _hand[who] > 0:
					sum[5] += STEP
	return sum


## One row of the view at [param y] degrees, [param half] to each side: the degrees where the gun is what the eye meets first, the same
## for the hands, and the gun's least depth in metres.
func _row(y: float, half: float) -> Vector3:
	var gun := 0
	var arm := 0
	var near := INF
	for x in range(-int(half / STEP), int(half / STEP) + 1):
		var dir := Vector3(tan(deg_to_rad(x * STEP)), tan(deg_to_rad(y)), -1.0)
		var best := INF
		var who := -1
		for j in _tris.size():
			var inv := _to_mesh[j]
			var from := inv * (dir * 0.01)
			var way := inv.basis * dir
			var hit := _tris[j].intersect_ray(from, way.normalized())
			if not hit.is_empty():
				# dir has unit depth, so the ray's length in `way` is the depth.
				var depth := 0.01 + from.distance_to(hit["position"]) / way.length()
				if depth < best:
					best = depth
					who = j
		if who < 0:
			continue
		if _is_arm[who]:
			arm += 1
		else:
			gun += 1
			near = minf(near, best)
	return Vector3(gun * STEP, arm * STEP, near)
