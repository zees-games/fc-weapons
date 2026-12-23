extends SceneTree
## One PNG per gun of the frame after the trigger: hip, aimed, hip and aimed with the longest muzzle attachment it takes, and third
## person side-on. The flash and the tracer must start at the drawn barrel tip and the case at the receiver. Args: out dir, and a
## comma list of gun ids (empty = every gun). Run with --fixed-fps 60 (tools/render_muzzle.sh).

const W := 640
const H := 360
const FOV := 80.0


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var out: String = ProjectSettings.globalize_path("res://" + a[0])
	DirAccess.make_dir_recursive_absolute(out)
	var defs := {}
	for d in AwWeaponPack.weapons({}, "", false):
		defs[d.id] = d
	var guns: Array = []
	if a.size() > 1 and a[1] != "":
		guns = Array(a[1].split(",")).map(func(g: String) -> StringName: return StringName(g))
	else:
		for id: StringName in AwWeaponArt.WEAPONS:
			if AwWeaponArt.row_of(id)["motion"] == "gun":
				guns.append(id)
	_stage()
	await process_frame
	var cat := AwSpawnProvider.attachment_defs()
	for id: StringName in guns:
		var def: GSWeaponDef = defs[id]
		var choices := cat.choices_for(def)
		var fit: GSWeaponFitting = null
		for att: StringName in [&"suppressor", &"compensator"]:
			if (choices.get(GSWeaponAttachment.MOUNT_MUZZLE, []) as Array).has(att):
				fit = GSWeaponFitting.make(id)
				fit.fit(GSWeaponAttachment.MOUNT_MUZZLE, att)
				break
		var sheet := Image.create(W * 5, H, false, Image.FORMAT_RGB8)
		await _first_person(def, null, false, sheet, 0)
		await _first_person(def, null, true, sheet, 1)
		if fit != null:
			await _first_person(def, fit, false, sheet, 2)
			await _first_person(def, fit, true, sheet, 3)
		await _third_person(def, fit, sheet, 4)
		sheet.save_png(out.path_join("%s.png" % id))
		print("RESULT %s fit=%s" % [id, fit.ids() if fit != null else []])
	quit()


func _camera(fov: float) -> Camera3D:
	var cam := Camera3D.new()
	cam.fov = fov
	cam.position = Vector3(0, 1.6, 0)
	root.add_child(cam)
	cam.current = true
	return cam


func _art(id: StringName) -> AwWeaponVisual:
	var art := AwWeaponVisual.make(id)
	AwArtDress.apply(art, AwWeaponArt.weapon_rows("")[id])
	return art


func _shot(def: GSWeaponDef) -> GSWeaponOutcome:
	var b := def.tuning as GSWeaponBallistics
	var out := GSWeaponOutcome.new()
	out.used = true
	out.kind = GSWeaponOutcome.KIND_SPAWN if b == null else GSWeaponOutcome.KIND_SHOT
	if b != null:
		out.recoil = Vector2(b.recoil_pitch, b.recoil_yaw)
		out.recoil_signed = true
		var shot := GSShot.new()
		shot.origin = Vector3(0, 1.6, 0)
		shot.direction = Vector3.FORWARD
		shot.max_range = 40.0
		out.shots.append(shot)
	return out


func _first_person(def: GSWeaponDef, fit: GSWeaponFitting, aimed: bool, sheet: Image, col: int) -> void:
	var id := def.id
	var cam := _camera(FOV)
	var view := AwViewModel.new()
	view.hands_fov = 55.0
	view.process_mode = Node.PROCESS_MODE_DISABLED
	cam.add_child(view)
	view.equip(_art(id))
	view.set_fitting(fit)
	view.set_kick_params(def.params)
	var fx := AwShotFx.new()
	fx.first_person = true
	fx.sounds = false
	fx.suppressed = AwAttachmentPack.suppresses(fit)
	root.add_child(fx)
	var category: String = AwShotFx.CLASS_CATEGORY.get(AwWeaponSound.class_for(id, GSWeaponOutcome.KIND_SHOT), "rifle")
	GSWeaponMuzzle.warm(fx, category, def, true)
	view.aim(aimed)
	for _i in 120:
		view.advance(1.0 / 60.0)
		cam.fov = FOV * view.aim_fov_scale()
		await process_frame
	var shot := _shot(def)
	view.on_used(shot)
	fx.first_person_flash_scale = view.flash_scale()
	fx.play_use(shot, view.muzzle_transform(), id, view.muzzle_transform)
	if view.ejects():
		fx.play_eject(view.eject_transform(), id, view.eject_speed(), view.eject_scale())
	view.advance(1.0 / 60.0)
	await _grab(sheet, col)
	fx.free()
	view.free()
	cam.free()


## The gun held 1.8 m ahead, muzzle to the right and its ejection port to the camera, fired as somebody else's shot.
func _third_person(def: GSWeaponDef, fit: GSWeaponFitting, sheet: Image, col: int) -> void:
	var cam := _camera(45.0)
	var held := AwWorldModel.new()
	held.sounds = false
	held.effects = true
	root.add_child(held)
	held.position = Vector3(-0.35, 1.5, -1.8)
	held.rotation_degrees = Vector3(0, -90, 0)
	held.equip(_art(def.id))
	held.set_fitting(fit)
	for _i in 10:
		await process_frame
	var kind := AwWeaponNet.KIND_SPAWN if (def.tuning as GSWeaponBallistics) == null else AwWeaponNet.KIND_SHOT
	held.on_fired(Vector2(0.0, 0.0), kind, true)
	await process_frame
	# A magenta dot where this gun's spent cases leave it, so the port can be judged by eye.
	var mark := MeshInstance3D.new()
	if _art(def.id).ejects:
		var ball := SphereMesh.new()
		ball.radius = 0.008
		ball.height = 0.016
		var paint := StandardMaterial3D.new()
		paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		paint.albedo_color = Color.MAGENTA
		paint.no_depth_test = true
		ball.material = paint
		mark.mesh = ball
		root.add_child(mark)
		mark.global_position = held.eject_transform().origin
	await _grab(sheet, col)
	held.free()
	mark.free()
	cam.free()


func _grab(sheet: Image, col: int) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.resize(W, H)
	sheet.blit_rect(img, Rect2i(0, 0, W, H), Vector2i(col * W, 0))


## A dim floor and backdrop, so a flash and a tracer show.
func _stage() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.2, 0.26, 0.34)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.65)
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	root.add_child(sun)
