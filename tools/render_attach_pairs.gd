extends SceneTree
## Every gun x attachment, one cell each: rows are guns, columns the bare gun and then every attachment it takes, fitted alone.
## `side` draws the carried model (AwWorldModel) square on; `fp` and `ads` draw the first person at the hip and aimed; `sight` is the
## middle of the aimed frame at 1080p, pixel for pixel, to judge the reticle and the glass.
## `reload` draws one row per attachment, six moments of a reload from an empty magazine: a part must stay on the gun in all of them.
## tools/render_attach_pairs.sh <out_dir under the project> [gun...] [bg=RRGGBB] [only=<attachment>]   (BARE=1: the bare gun only, aimed)
## `bg=` paints the backdrop (a reticle is judged against white and black); `only=` draws just the bare gun and that attachment,
## for the `sight` view alone, and keeps guns that take nothing (their built-in sight).

const COLS := 6
const CELL := Vector2i(400, 225)
const STEP := 1.0 / 60.0
const RELOAD_SECONDS := 3.0
## The moments of the `reload` sheet, as shares of the reload.
const RELOAD_AT: Array[float] = [0.1, 0.25, 0.4, 0.55, 0.7, 0.85]


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var out := ProjectSettings.globalize_path("res://" + a[0])
	DirAccess.make_dir_recursive_absolute(out)
	var opts := {"bg": "8cadd1", "only": ""}
	var wanted: Array = []
	for arg in a.slice(1):
		var kv := arg.split("=")
		if kv.size() == 2 and opts.has(kv[0]):
			opts[kv[0]] = kv[1]
		else:
			wanted.append(arg)
	var only := StringName(String(opts.only))
	await process_frame
	root.size = CELL * 2
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color.html(opts.bg)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.75, 0.8)
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 60, 0)
	root.add_child(sun)
	AwAttachmentPack.register_art()
	var cat := AwSpawnProvider.attachment_defs()
	var rows := AwWeaponArt.weapon_rows("")
	for def in AwWeaponPack.weapons({}, "", false):
		if not rows.has(def.id) or (not wanted.is_empty() and not wanted.has(String(def.id))):
			continue
		var picks: Array = [[&"", &""]]
		var choices := cat.choices_for(def)
		for mount: StringName in choices:
			for id: StringName in choices[mount]:
				if only == &"" or id == only:
					picks.append([mount, id])
		# With BARE set to 1 only the bare gun is drawn, aimed (the whole frame and its middle), for judging iron sights.
		var bare := OS.get_environment("BARE") == "1"
		if bare:
			picks.resize(1)
		elif picks.size() == 1 and only == &"" and not wanted.has(String(def.id)):
			continue
		var lines := ceili(float(picks.size()) / COLS)
		for mode in (["sight"] if only != &"" else (["ads", "sight"] if bare else ["side", "fp", "ads", "sight"])):
			var sheet := Image.create(CELL.x * COLS, CELL.y * lines, false, Image.FORMAT_RGB8)
			for i in picks.size():
				var fit := GSWeaponFitting.make(def.id)
				if picks[i][1] != &"":
					fit.fit(picks[i][0], picks[i][1])
				var img: Image = await _shot(def.id, rows[def.id], fit, mode)
				sheet.blit_rect(img, Rect2i(Vector2i.ZERO, CELL), Vector2i(i % COLS, i / COLS) * CELL)
			sheet.save_png("%s/%s-%s.png" % [out, def.id, mode])
		await _reload_sheet(def.id, rows[def.id], picks, out)
		print("RESULT %s: %s" % [def.id, ", ".join(picks.map(func(p: Array) -> String: return String(p[1]) if p[1] != &"" else "bare"))])
	quit()


func _reload_sheet(id: StringName, row: Dictionary, picks: Array, out: String) -> void:
	if picks.size() == 1:
		return
	var sheet := Image.create(CELL.x * COLS, CELL.y * (picks.size() - 1), false, Image.FORMAT_RGB8)
	for i in range(1, picks.size()):
		var fit := GSWeaponFitting.make(id)
		fit.fit(picks[i][0], picks[i][1])
		for k in RELOAD_AT.size():
			var img: Image = await _shot(id, row, fit, "reload", RELOAD_AT[k])
			sheet.blit_rect(img, Rect2i(Vector2i.ZERO, CELL), Vector2i(k, i - 1) * CELL)
	sheet.save_png("%s/%s-reload.png" % [out, id])


func _shot(id: StringName, row: Dictionary, fit: GSWeaponFitting, mode: String, reload_at: float = 0.0) -> Image:
	root.size = Vector2i(1920, 1080) if mode == "sight" else CELL * 2
	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.6, 0)
	root.add_child(cam)
	cam.current = true
	var art := AwWeaponVisual.make(id)
	AwArtDress.apply(art, row)
	var subject: Node3D
	if mode == "side":
		var held := AwWorldModel.new()
		held.sounds = false
		held.effects = false
		root.add_child(held)
		held.equip(art)
		held.set_fitting(fit)
		held.set_ticking(false)
		subject = held
		# Square on from the gun's right, framed on the gun's own bounds.
		held.position = Vector3(0, 1.6, -2.0)
		held.rotation_degrees = Vector3(0, -90, 0)
		await process_frame
		var box := AABB()
		var first := true
		for mesh: MeshInstance3D in held.find_children("*", "MeshInstance3D", true, false):
			if mesh.mesh == null or not mesh.is_visible_in_tree():
				continue
			var b := mesh.global_transform * mesh.get_aabb()
			box = b if first else box.merge(b)
			first = false
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = maxf(box.size.y * 1.25, box.size.x * 1.1 * CELL.y / CELL.x)
		cam.position = Vector3(box.get_center().x, box.get_center().y, 0.0)
	else:
		cam.fov = 80.0
		var view := AwViewModel.new()
		view.hands_fov = 55.0
		view.process_mode = Node.PROCESS_MODE_DISABLED
		cam.add_child(view)
		view.equip(art)
		view.set_fitting(fit)
		view.aim(mode != "fp" and mode != "reload")
		for i in 90:
			view.advance(STEP)
		if mode == "reload":
			view.on_reload_begin(0, 30, 0.0, RELOAD_SECONDS)
			for i in ceili(reload_at * RELOAD_SECONDS / STEP):
				view.on_reload(i * STEP / RELOAD_SECONDS)
				view.advance(STEP)
		cam.fov = 80.0 * view.aim_fov_scale()
		subject = view
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	if mode == "sight":
		img = img.get_region(Rect2i((img.get_size() - CELL) / 2, CELL))
	else:
		img.resize(CELL.x, CELL.y)
	subject.queue_free()
	cam.queue_free()
	await process_frame
	return img
