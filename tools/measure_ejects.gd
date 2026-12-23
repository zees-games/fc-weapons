extends Node
## Each ejecting gun's port against its model, the first-person case's worst path against the camera, and (with a display) one
## side-on picture per gun: magenta = eject port, green = muzzle, blue = grip. Args: out dir under the project.

const FOV := 80.0
const CELL := Vector2i(480, 270)
const COLS := 4
const HandReach := preload("res://addons/fc_weapons/view/aw_hand_reach.gd")


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = ProjectSettings.globalize_path("res://" + (args[0] if not args.is_empty() else "screenshots/ports"))
	DirAccess.make_dir_recursive_absolute(out)
	var guns: Array[StringName] = []
	for d: GSWeaponDef in AwWeaponPack.weapons({}, "", false):
		if str(AwWeaponArt.row_of(d.id).get("motion", "")) == "gun":
			guns.append(d.id)
	var camera := Camera3D.new()
	camera.fov = FOV
	add_child(camera)
	camera.current = true
	for id in guns:
		for aimed: bool in [false, true]:
			_path(id, aimed, camera)
	camera.current = false
	if DisplayServer.get_name() != "headless":
		await _pictures(guns, out)
	get_tree().quit()


func _art(id: StringName) -> AwWeaponVisual:
	var art := AwWeaponVisual.make(id)
	AwArtDress.apply(art, AwWeaponArt.row_of(id))
	return art


func _path(id: StringName, aimed: bool, camera: Camera3D) -> void:
	var view := AwViewModel.new()
	view.process_mode = Node.PROCESS_MODE_DISABLED
	camera.add_child(view)
	view.equip(_art(id))
	view.aim(aimed)
	for _i in 120:
		view.advance(1.0 / 60.0)
	var kind: StringName = AwWeaponSound.class_for(id, GSWeaponOutcome.KIND_SHOT)
	var profile: Dictionary = AwShotFx.FLASH.get(kind, {})
	if view.ejects() and profile.has("case"):
		var port := view.eject_transform()
		var box := HandReach.bounds_in(view._weapon, view._weapon)
		var local: Vector3 = view._weapon.global_transform.affine_inverse() * port.origin
		var hull: bool = profile.get("hull", false)
		var drawn := minf(view.eject_scale(), AwShotFx.FP_CASE_SCALE_MAX * (0.75 if hull else 1.0))
		var length: float = float(profile["case"]) * drawn
		var fx := AwShotFx.new()
		fx.first_person = true
		var tall := tan(deg_to_rad(FOV * 0.5))
		var near := INF
		var big := 0.0
		var centre := 0
		var seen := 0
		for speed: float in [1.0, 1.5]:
			for pick in 12:
				seed(pick + 1)
				var vel: Vector3 = fx._case_throw(profile, port.basis.x, port.basis.y, port.basis.z) * speed * view.eject_speed() * drawn
				for step in 43:
					var t := step / 60.0
					var p: Vector3 = port.origin + vel * t + Vector3.DOWN * (4.9 * drawn * t * t)
					var at := camera.global_transform.affine_inverse() * p
					near = minf(near, at.length())
					if at.z >= -0.02:
						continue
					var y := at.y / (-at.z * tall)
					var x := at.x / (-at.z * tall * 16.0 / 9.0)
					if absf(x) < 1.0 and absf(y) < 1.0:
						seen += 1
						big = maxf(big, rad_to_deg(length / at.length()))
						if absf(x) < 0.12 and absf(y) < 0.18:
							centre += 1
		fx.free()
		var eye := camera.global_transform.affine_inverse() * port.origin
		print("RESULT %s %s port=(%.3f, %.3f, %.3f) z_frac=%.2f box_z=(%.3f, %.3f) box_y=(%.3f, %.3f) eye=(%.3f, %.3f, %.3f) case=%s near=%.3f max_deg=%.1f centre=%d seen=%d" % [
			id, "aim" if aimed else "hip", local.x, local.y, local.z, (local.z - box.position.z) / box.size.z, box.position.z, box.end.z,
			box.position.y, box.end.y, eye.x, eye.y, eye.z, kind, near, big, centre, seen])
	view.free()


func _pictures(guns: Array[StringName], out: String) -> void:
	get_window().size = CELL
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.45, 0.55, 0.65)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.8, 0.8, 0.8)
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 70, 0)
	add_child(sun)
	var side := Camera3D.new()
	side.projection = Camera3D.PROJECTION_ORTHOGONAL
	side.rotation_degrees = Vector3(0, 90, 0)
	add_child(side)
	side.current = true
	var sheet := Image.create(CELL.x * COLS, CELL.y * ceili(guns.size() / float(COLS)), false, Image.FORMAT_RGB8)
	for i in guns.size():
		var art := _art(guns[i])
		var gun := AwModelCache.instantiate(art.model_path)
		add_child(gun)
		var box := HandReach.bounds_in(gun, gun)
		var mid := box.get_center()
		side.size = maxf(box.size.z * 9.0 / 16.0, box.size.y) * 1.12
		side.position = Vector3(2.0, mid.y, mid.z)
		var marks: Array[Node3D] = [_dot(Vector3.ZERO, Color.BLUE), _dot(Vector3(0.0, art.muzzle_offset.y, -art.muzzle_distance), Color.GREEN)]
		if art.ejects:
			marks.append(_dot(HandReach.eject_local(gun, art), Color.MAGENTA))
		var label := Label.new()
		label.text = String(guns[i])
		add_child(label)
		for _f in 3:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		img.resize(CELL.x, CELL.y)
		sheet.blit_rect(img, Rect2i(Vector2i.ZERO, CELL), Vector2i(i % COLS, i / COLS) * CELL)
		label.free()
		gun.free()
		for m in marks:
			m.free()
	sheet.save_png(out.path_join("ports.png"))
	print("RESULT sheet %s" % out.path_join("ports.png"))


func _dot(at: Vector3, colour: Color) -> Node3D:
	var mark := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 0.008
	ball.height = 0.016
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_color = colour
	paint.no_depth_test = true
	ball.material = paint
	mark.mesh = ball
	mark.position = at
	add_child(mark)
	return mark
