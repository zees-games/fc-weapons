extends Node3D
## One sheet per id in `--out` of another player as a watcher sees them (a real humanoid figure holding the world
## model): top row from the front left (the support hand's side), bottom row from the right side; columns are ready, aiming, and the
## reload at 20, 40, 60 and 80 percent. Run on a GPU box: tools/tp_reload_shot.tscn -- --out DIR --ids lmg,m249

const SpawnProvider := preload("res://addons/fc_weapons/spawn_provider.gd")
const SIZE := Vector2i(400, 450)
const STATES: Array[float] = [-1.0, -2.0, 0.2, 0.4, 0.6, 0.8]
const STEP := 1.0 / 60.0

var _camera: Camera3D


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[args.find("--out") + 1]
	DirAccess.make_dir_recursive_absolute(out)
	get_window().size = SIZE
	AwAttachmentPack.register_art()
	AwPackSource.register(&"tp_reload_shot", SpawnProvider, Callable(AwSpawnProvider, &"weapon_defs"))
	AwWeaponPose.breathing = false
	_stage()
	for id in args[args.find("--ids") + 1].split(",", false):
		await _shoot(StringName(id), out)
		print("TPSHOT ", id)
	get_tree().quit()


func _stage() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.42, 0.47, 0.52)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.77, 0.8)
	env.ambient_light_energy = 0.6
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, 150.0, 0.0)
	add_child(sun)
	_camera = Camera3D.new()
	_camera.fov = 40.0
	add_child(_camera)
	_camera.make_current()


func _shoot(id: StringName, out: String) -> void:
	var sheet := Image.create(SIZE.x * STATES.size(), SIZE.y * 2, false, Image.FORMAT_RGBA8)
	for column in STATES.size():
		var state := STATES[column]
		var art := AwWeaponArtTable.get_art(id)
		var fig := GSHumanoidFigure.new()
		add_child(fig)
		fig.build(GSHumanoidLook.stock(1), 1.8)
		fig.set_hold(GSHumanoidFigure.Hold.GUN)
		var held := AwWorldModel.new()
		held.attach_to(fig)
		held.equip(art)
		for _i in 40:
			fig.animate(0.0, STEP)
			await get_tree().process_frame
		if state == -2.0:
			held.on_aiming(true)
		elif state >= 0.0:
			held.on_reloading(true)
			for _i in 1200:
				if held.reload_fraction() >= state or held.sequence_share() >= state:
					break
				fig.animate(0.0, STEP)
				await get_tree().process_frame
		for _i in 40 if state < 0.0 else 1:
			fig.animate(0.0, STEP)
			await get_tree().process_frame
		for row in 2:
			_camera.position = Vector3(-1.5, 1.6, -2.1) if row == 0 else Vector3(2.6, 1.35, -0.3)
			_camera.look_at(Vector3(0.0, 1.1, -0.2))
			await RenderingServer.frame_post_draw
			var image := get_viewport().get_texture().get_image()
			image.convert(Image.FORMAT_RGBA8)
			# The middle of the viewport at the cell's shape, whatever size the window came out: resizing the whole frame squashed it.
			var wide := mini(image.get_width(), image.get_height() * SIZE.x / SIZE.y)
			image = image.get_region(Rect2i((image.get_width() - wide) / 2, 0, wide, image.get_height()))
			image.resize(SIZE.x, SIZE.y)
			sheet.blit_rect(image, Rect2i(Vector2i.ZERO, SIZE), Vector2i(column * SIZE.x, row * SIZE.y))
		fig.free()
	sheet.save_png(out.path_join(String(id) + "_tpr.png"))
