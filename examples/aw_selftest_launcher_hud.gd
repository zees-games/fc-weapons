extends RefCounted

## What a launcher in hand draws over Fatal Contact's right HUD column (weapon slots and ammunition), measured on its
## triangles rather than its box: at the hip and all through its reload, on a 16:9 screen and an ultrawide one.

const Cover := preload("aw_selftest_hip_cover.gd")
const Band := preload("aw_selftest_hip_band.gd")
const ASPECTS := {"16:9": 16.0 / 9.0, "ultrawide": 2914.0 / 1182.0}
## The most of the HUD column a launcher may draw over: on the ultrawide screen the footage came from, and on a 16:9 one.
const MOST := {"16:9": 0.4, "ultrawide": 0.02}
## Half a sleeved forearm's width, metres, and how much of the arm behind the hand is forearm.
const ARM := 0.045
const FOREARM := 0.28
const STEPS := 40
## Most of the quad launcher the loading arm hides at any moment of the reload.
const ARM_OVER := 0.25
## Points sampled on each of its meshes.
const SPOTS := 300
## The drum against the frame round it: the darker by at least this many times, as drawn.
const DRUM_APART := 2.0
## The least linear albedo the flat grip and stock draw at: below it they are a black slab with no shape in shade.
const FURNITURE_MIN := 0.035
## Cells across and down the HUD column.
const CELLS := Vector2i(16, 40)
const NEAR := 0.05


var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._begin("launchers in hand, off the HUD")
	_rocket_off_hud()
	_quad_empties()
	_quad_arm()
	_drum_reads()
	suite._end()


func _rocket_off_hud() -> void:
	var view := held(suite, suite._dressed(&"launcher"))
	var camera := view.get_parent() as Camera3D
	var hip := hud_share(camera, view._weapon)
	var worst := {"16:9": 0.0, "ultrawide": 0.0}
	view.on_reload_begin(0, 1, 0.0, 3.0)
	for k in STEPS + 1:
		view.on_reload(float(k) / STEPS)
		view._frame.frame(view, 0.0)
		var share := hud_share(camera, view._weapon)
		for name: String in worst:
			worst[name] = maxf(worst[name], share[name])
	for name: String in MOST:
		suite._check("the launcher at the hip leaves the HUD column clear, %s (%.3f)" % [name, hip[name]], float(hip[name]) <= float(MOST[name]))
		suite._check("the launcher in its reload leaves the HUD column clear, %s (%.3f)" % [name, worst[name]], float(worst[name]) <= float(MOST[name]))
	camera.free()


func _quad_empties() -> void:
	var view := held(suite, suite._dressed(&"quad_launcher"))
	for rounds: int in [4, 2, 0]:
		view.set_rounds_in(rounds)
		var open := open_tubes(view)
		suite._check("the quad launcher with %d rounds in shows %d open tubes (%d)" % [rounds, 4 - rounds, open], open == 4 - rounds)
	view.on_reload_begin(0, 4, 0.0, 3.0)
	view.on_reload(0.5)
	view._frame.frame(view, 0.0)
	suite._check("the quad launcher's reload draws its own tubes", open_tubes(view) == 0)
	view.get_parent().free()


static func open_tubes(view: AwViewModel) -> int:
	var bores := view._weapon.get_node_or_null(^"EmptyBores") as Node3D
	var out := 0
	if bores != null:
		for bore: Node in bores.get_children():
			out += 1 if (bore as Node3D).is_visible_in_tree() else 0
	return out


func _quad_arm() -> void:
	var over := arm_over(suite, suite._dressed(&"quad_launcher"))
	suite._check("the arm loading the quad launcher leaves the launcher in sight (%.2f of it hidden at worst)" % over, over <= ARM_OVER)


## The most of the launcher's own surface behind the loading forearm on screen, over the whole reload.
static func arm_over(host: Node, art: AwWeaponVisual) -> float:
	var view := held(host, art, {}, true)
	var camera := view.get_parent() as Camera3D
	var eye := camera.global_transform.affine_inverse()
	var spots := PackedVector3Array()
	for mi: MeshInstance3D in meshes(view._weapon):
		var faces := mi.mesh.get_faces()
		var xf := view._weapon.global_transform.affine_inverse() * mi.global_transform
		for i in range(0, faces.size(), maxi(1, faces.size() / SPOTS)):
			spots.append(xf * faces[i])
	view.on_reload_begin(0, 4, 0.0, 3.0)
	var worst := 0.0
	for k in range(1, STEPS):
		view.on_reload(float(k) / STEPS)
		view._frame.frame(view, 0.0)
		var arms := view._arms as AwViewArms
		var hand: Vector3 = eye * arms.global_transform * (arms.last_hands["left"] as Vector3)
		var shoulder: Vector3 = eye * arms.global_transform * (arms.last_hands["left_shoulder"] as Vector3)
		var elbow := hand.move_toward(shoulder, FOREARM)
		var hidden := 0
		for spot in spots:
			# The arm hides the spot when the sight line to it passes through the arm.
			var near := Geometry3D.get_closest_points_between_segments(Vector3.ZERO, eye * view._weapon.global_transform * spot, hand, elbow)
			hidden += 1 if near[0].distance_to(near[1]) < ARM else 0
		worst = maxf(worst, float(hidden) / maxi(1, spots.size()))
	camera.free()
	return worst


## The drum is dark steel, not the frame's pale grey: its paint is its own, opaque and well under the frame's.
func _drum_reads() -> void:
	var view := held(suite, suite._dressed(&"grenade_launcher"))
	var drum := 1.0
	var frame := 0.0
	var furniture := 1.0
	var solid := true
	for mi: MeshInstance3D in meshes(view._weapon):
		for surface in mi.mesh.get_surface_count():
			var material := mi.get_active_material(surface) as BaseMaterial3D
			if material == null:
				continue
			var light := material.albedo_color.srgb_to_linear().get_luminance() * _texture_light(material.albedo_texture)
			if mi.name == &"cylinder":
				drum = light
				solid = solid and material.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED
			elif mi.name == &"body" or mi.name == &"frame":
				frame = maxf(frame, light)
			elif mi.name == &"grip" or mi.name == &"stock":
				furniture = minf(furniture, light)
	suite._check("the grenade launcher's drum reads dark against its frame (%.3f to %.3f) and is solid" % [drum, frame],
		solid and drum * DRUM_APART <= frame)
	suite._check("the grenade launcher's grip and stock are dark, not a black slab (%.3f, frame %.3f)" % [furniture, frame],
		furniture >= FURNITURE_MIN and furniture < frame)
	view.get_parent().free()


static func _texture_light(texture: Texture2D) -> float:
	if texture == null:
		return 1.0
	var image := texture.get_image().duplicate() as Image
	if image.is_compressed():
		image.decompress()
	image.convert(Image.FORMAT_RGBA8)
	image.resize(1, 1, Image.INTERPOLATE_LANCZOS)
	return image.get_pixel(0, 0).srgb_to_linear().get_luminance()


## A view of [param id] settled at the hip under the game's own hands lens, on a camera of its own (free the camera).
## [param own] is laid over the gun's ADS row.
static func held(host: Node, art: AwWeaponVisual, own: Dictionary = {}, arms: bool = false) -> AwViewModel:
	var camera := Camera3D.new()
	host.add_child(camera)
	camera.fov = 75.0
	var view := AwViewModel.new()
	view.show_arms = arms
	view.ads_rules = Band.new(host)._rules(AwWeaponPack.weapons({}, "", false), true)
	if not own.is_empty():
		var row: Dictionary = (AwWeaponArt.row_of(art.id).get("ads", {}) as Dictionary).merged(own, true)
		view.ads_rules.set_def_row(art.id, row)
	view.hands_depth_comp = 0.0
	camera.add_child(view)
	view.equip(art)
	for _i in 80:
		view._frame.frame(view, 0.02)
	return view


## The HUD column's share under [param root]'s drawn triangles, per aspect. The column hangs off the right edge, its size a
## share of the screen's height.
static func hud_share(camera: Camera3D, root: Node3D) -> Dictionary:
	var hud: Rect2 = Cover.HUD_BLOCK
	var out: Dictionary = {}
	var masks: Dictionary = {}
	var boxes: Dictionary = {}
	var wide := hud.size.x * 16.0 / 9.0
	for name: String in ASPECTS:
		boxes[name] = Rect2(float(ASPECTS[name]) * 0.5 - wide, hud.position.y - 0.5, wide, hud.size.y)
		var mask := PackedByteArray()
		mask.resize(CELLS.x * CELLS.y)
		masks[name] = mask
	var t := 2.0 * tan(deg_to_rad(camera.fov) * 0.5)
	var eye := camera.global_transform.affine_inverse()
	for mi: MeshInstance3D in meshes(root):
		var xf := eye * mi.global_transform
		var faces := mi.mesh.get_faces()
		for i in faces.size():
			faces[i] = xf * faces[i]
		for f in range(0, faces.size(), 3):
			var poly := _clipped(faces[f], faces[f + 1], faces[f + 2], t)
			if poly.size() < 3:
				continue
			var span := Rect2(poly[0], Vector2.ZERO)
			for p in poly:
				span = span.expand(p)
			for name: String in boxes:
				if span.intersects(boxes[name]):
					_fill(masks[name], boxes[name], poly, span)
	for name: String in masks:
		out[name] = float((masks[name] as PackedByteArray).count(1)) / (CELLS.x * CELLS.y)
	return out


static func meshes(root: Node3D) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh != null and mi.is_visible_in_tree():
			out.append(mi)
	return out


## One triangle cut at the near plane, in screen heights from the middle, y down.
static func _clipped(a: Vector3, b: Vector3, c: Vector3, t: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var corners: Array[Vector3] = [a, b, c]
	for i in 3:
		var p := corners[i]
		var q := corners[(i + 1) % 3]
		if p.z <= -NEAR:
			out.append(Vector2(p.x, -p.y) / (-p.z * t))
		if (p.z <= -NEAR) != (q.z <= -NEAR):
			var cut := p.lerp(q, (-NEAR - p.z) / (q.z - p.z))
			out.append(Vector2(cut.x, -cut.y) / (NEAR * t))
	return out


static func _fill(mask: PackedByteArray, box: Rect2, poly: PackedVector2Array, span: Rect2) -> void:
	var cell := box.size / Vector2(CELLS)
	var lo := ((span.position - box.position) / cell).floor().clamp(Vector2.ZERO, Vector2(CELLS - Vector2i.ONE))
	var hi := ((span.end - box.position) / cell).floor().clamp(Vector2.ZERO, Vector2(CELLS - Vector2i.ONE))
	for y in range(int(lo.y), int(hi.y) + 1):
		for x in range(int(lo.x), int(hi.x) + 1):
			if mask[y * CELLS.x + x] == 0 and Geometry2D.is_point_in_polygon(box.position + (Vector2(x, y) + Vector2(0.5, 0.5)) * cell, poly):
				mask[y * CELLS.x + x] = 1
