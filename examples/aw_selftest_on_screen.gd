extends RefCounted

## Every gun's first-person model is on the screen: the real view model, held at the hip in open air and with the eye
## [constant WALL_AT] metres from a wall (the closest a player's body lets it come), its drawn triangles projected onto a
## grid. A gun that covers less than [constant LEAST] of the frame is a muzzle flash with no gun.

const Band := preload("aw_selftest_hip_band.gd")
const WALL_AT := 0.35
## Share of the frame's cells: the smallest sidearm covers several times this.
const LEAST := 0.006
const COLS := 64
const ROWS := 36
## Seconds of drawing and settling per gun, in steps of [constant STEP].
const SETTLE := 2.4
const STEP := 0.05

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._begin("gun on screen")
	var defs := AwWeaponPack.weapons({}, AwSpawnProvider.id_prefix, false)
	var rules: AwAdsRules = Band.new(suite)._rules(defs, false)
	var arts: Array[AwWeaponVisual] = []
	for made: AwWeaponVisual in AwPackSource.stand_in_art(AwSpawnProvider.weapon_defs(), AwSpawnProvider):
		var role := StringName(String(made.id).trim_prefix(AwSpawnProvider.id_prefix))
		if str(AwWeaponArt.row_of(role).get("motion", "")) == "gun" and made.model_path != "":
			arts.append(made)

	var camera := Camera3D.new()
	suite.add_child(camera)
	await _sweep("in the open", camera, rules, arts)
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(20.0, 20.0, 1.0)
	shape.shape = box
	wall.add_child(shape)
	suite.add_child(wall)
	wall.global_position = camera.global_position + Vector3(0.0, 0.0, -WALL_AT - 0.5)
	await suite.get_tree().physics_frame
	await suite.get_tree().physics_frame
	await _sweep("against a wall", camera, rules, arts)
	wall.queue_free()
	camera.queue_free()
	suite._end()


func _sweep(label: String, camera: Camera3D, rules: AwAdsRules, arts: Array[AwWeaponVisual]) -> void:
	var gone: Array[String] = []
	var least := INF
	var least_id := &""
	var pushed := 0.0
	for art: AwWeaponVisual in arts:
		var view := AwViewModel.new()
		view.show_arms = false
		view.ads_rules = rules
		camera.add_child(view)
		view.equip(art)
		await suite.get_tree().process_frame
		for _i in int(SETTLE / STEP):
			view.advance(STEP)
		pushed = maxf(pushed, view.wall_amount())
		var share := _share(view, camera)
		if share < least:
			least = share
			least_id = art.id
		if share < LEAST:
			gone.append("%s %.3f" % [art.id, share])
		view.free()
	print("gun on screen %s: %d guns, least %s %.3f, deepest wall push %.2f m" % [label, arts.size(), least_id, least, pushed])
	suite._check("%s: every gun's first-person model covers at least %.3f of the frame (%d measured; off: %s)" % [label, LEAST, arts.size(), ", ".join(gone)], not arts.is_empty() and gone.is_empty())
	if label == "against a wall":
		suite._check("the wall really pushed the guns (%.2f m)" % pushed, pushed > 0.1)


## The share of the grid's cells a drawn triangle covers. The view model's own transform already carries the hands lens
## ([method GSViewLens.apply]), so the meshes are projected through the camera as they stand.
func _share(view: AwViewModel, camera: Camera3D) -> float:
	var cells := PackedByteArray()
	cells.resize(COLS * ROWS)
	var grid := Vector2(COLS, ROWS)
	var into := camera.global_transform.affine_inverse()
	var t := tan(deg_to_rad(camera.fov) * 0.5)
	var lens := Vector2(t * float(COLS) / float(ROWS), t)
	for mesh: MeshInstance3D in view._drawn_meshes(view._animated):
		if mesh.mesh == null or mesh.skin != null or not mesh.is_visible_in_tree():
			continue
		var xf := into * mesh.global_transform
		var faces := mesh.mesh.get_faces()
		for i in range(0, faces.size(), 3):
			var p := xf * faces[i]
			var q := xf * faces[i + 1]
			var r := xf * faces[i + 2]
			# Behind the eye or through the near plane: not drawn.
			if maxf(p.z, maxf(q.z, r.z)) > -camera.near:
				continue
			var a := (Vector2(0.5, 0.5) + Vector2(p.x, -p.y) / (lens * -p.z * 2.0)) * grid
			var b := (Vector2(0.5, 0.5) + Vector2(q.x, -q.y) / (lens * -q.z * 2.0)) * grid
			var c := (Vector2(0.5, 0.5) + Vector2(r.x, -r.y) / (lens * -r.z * 2.0)) * grid
			var lo := a.min(b).min(c).floor().max(Vector2.ZERO)
			var hi := a.max(b).max(c).floor().min(grid - Vector2.ONE)
			for y in range(int(lo.y), int(hi.y) + 1):
				for x in range(int(lo.x), int(hi.x) + 1):
					if cells[y * COLS + x] == 0 and Geometry2D.point_is_inside_triangle(Vector2(x + 0.5, y + 0.5), a, b, c):
						cells[y * COLS + x] = 1
	return float(cells.count(1)) / float(COLS * ROWS)
