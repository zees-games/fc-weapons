extends Node3D
## The held gun as the player sees it: hip, aiming, three moments of the reload and a look at its left side, one sheet
## per gun. Run through tools/fp_shot.sh on a GPU box.

const SIZE := Vector2i(640, 360)


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[args.find("--out") + 1]
	DirAccess.make_dir_recursive_absolute(out)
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
	sun.rotation_degrees = Vector3(-42.0, 30.0, 0.0)
	add_child(sun)
	var camera := Camera3D.new()
	camera.fov = 70.0
	camera.near = 0.01
	add_child(camera)
	camera.make_current()
	for id in args[args.find("--ids") + 1].split(",", false):
		var view := AwViewModel.new()
		camera.add_child(view)
		var art := AwWeaponVisual.make(StringName(id))
		AwArtDress.apply(art, AwWeaponArt.row_of(StringName(id)))
		view.equip(art)
		var sheet := Image.create(SIZE.x * 3, SIZE.y * 2, false, Image.FORMAT_RGBA8)
		for shot in 6:
			match shot:
				1:
					view.aim(true)
				2:
					view.aim(false)
					view.on_reload_begin(0, 30)
					view.on_reload(0.25)
				3:
					view.on_reload(0.5)
				4:
					view.on_reload(0.75)
				5:
					view.on_reload(0.0)
					view.rotation_degrees.y = -70.0
					view.position = Vector3(-0.45, 0.0, -0.2)
			for frame in 40:
				view.advance(1.0 / 60.0)
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var image := get_viewport().get_texture().get_image()
			image.convert(Image.FORMAT_RGBA8)
			image.resize(SIZE.x, SIZE.y)
			sheet.blit_rect(image, Rect2i(Vector2i.ZERO, SIZE), Vector2i(shot % 3, shot / 3) * SIZE)
		sheet.save_png(out.path_join(id + ".png"))
		print("FPSHOT ", id)
		view.queue_free()
	get_tree().quit()
