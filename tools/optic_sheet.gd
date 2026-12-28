extends SceneTree
## Sheet of every optic and lit element, fitted through the game's own dress, one row each. Columns: bright sun, the same with
## the eye off the axis (the dot must stay on the far post), dim, night, and a three-quarter view. No focus is taken.
## godot --path . --resolution 400x300 --script tools/optic_sheet.gd -- <out.png, absolute> [rows...]

## The dress has no class name; by path, so it loads after the classes it uses.
const DRESS := "res://addons/fc_weapons/view/aw_attachment_dress.gd"
## The gun's render layer, which the scope's own camera leaves out, as in first person.
const VIEW_LAYER := 2
const W := 400
const H := 300
## [name, gun, mount, attachment]; an empty mount is the gun's own sights, "dot" the built-in red dot.
const ROWS := [["red_dot", "rifle", "optic", "red_dot"], ["holo", "rifle", "optic", "holo"], ["holo_mag", "rifle", "optic", "holo_mag"],
	["prism_4x", "rifle", "optic", "prism_4x"], ["lpvo", "rifle", "optic", "lpvo_1_10"], ["scope_6x", "rifle", "optic", "scope_6x"],
	["builtin_dot", "", "dot", ""], ["iron_beads", "rifle", "", ""], ["laser", "rifle", "side", "laser"], ["flashlight", "rifle", "side", "flashlight"]]
const LIGHTS := {"bright": [1.6, 1.0, 0.0], "dim": [0.2, 0.22, 0.0], "night": [0.0, 0.015, 0.04]}
const COLUMNS := [["bright", "eye"], ["bright", "off"], ["dim", "eye"], ["night", "eye"], ["bright", "side"]]

var sun: DirectionalLight3D
var moon: OmniLight3D
var env: Environment
var sky: ProceduralSkyMaterial


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var out: String = a[0]
	var only: Array = a.slice(1)
	DirAccess.make_dir_recursive_absolute(out.get_base_dir())
	root.unfocusable = true
	root.size = Vector2i(W, H)
	root.msaa_3d = Viewport.MSAA_4X
	# The attachment models are a pack: without this a fitting draws nothing.
	(load("res://addons/fc_weapons/content/aw_attachment_pack.gd") as Script).call("register_art")
	_world()
	# The root is in the tree from the first frame: global transforms need it.
	await process_frame
	var cam := Camera3D.new()
	cam.fov = 38.0
	cam.near = 0.01
	root.add_child(cam)
	cam.current = true
	var rows := ROWS.filter(func(r: Array) -> bool: return only.is_empty() or only.has(r[0]))
	var sheet := Image.create(W * COLUMNS.size(), H * rows.size(), false, Image.FORMAT_RGB8)
	for row in rows.size():
		var spec: Array = rows[row]
		var subject := Node3D.new()
		root.add_child(subject)
		var view := _build(spec, subject)
		for col in COLUMNS.size():
			_light(LIGHTS[COLUMNS[col][0]])
			var from: Vector3 = view.eye
			var to: Vector3 = view.look
			if COLUMNS[col][1] == "off":
				from += Vector3(0.006, 0.004, 0.0)
				to += Vector3(0.006, 0.004, 0.0)
			elif COLUMNS[col][1] == "side":
				from = view.side
				to = view.middle
			cam.look_at_from_position(from, to)
			for frame in 6:
				if view.glass != null:
					view.scope.update(view.glass, cam, 0.35, true, 1.0)
				if view.dot != null:
					view.fit.track(view.dot, cam.global_position)
				await process_frame
			await RenderingServer.frame_post_draw
			var img := root.get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			sheet.blit_rect(img, Rect2i(0, 0, W, H), Vector2i(col * W, row * H))
		print("ROW %d %s" % [row, spec[0]])
		subject.free()
	sheet.save_png(out)
	print("RESULT %s %d rows, renderer %s" % [out, rows.size(), RenderingServer.get_current_rendering_method()])
	quit()


func _build(spec: Array, subject: Node3D) -> Dictionary:
	var made := {"glass": null, "dot": null, "scope": null, "fit": null}
	if spec[2] == "dot":
		var fit: Script = load("res://addons/fc_weapons/view/aw_sight_fit.gd")
		var rules: AwAdsRules = AwAdsRules.new()
		var dot: Node3D = fit.call("_red_dot", {"axis": Vector3.FORWARD, "eye": Vector3.ZERO, "tan": 0.085}, 0.2, rules.red_dot_for(&"rifle"))
		subject.add_child(dot)
		made.merge({"dot": dot, "fit": fit, "eye": Vector3.ZERO, "look": Vector3(0, 0, -0.2), "side": Vector3(-0.1, 0.06, -0.08),
			"middle": Vector3(0, 0, -0.2)}, true)
		return made
	var visual: AwWeaponVisual = AwWeaponVisual.make(StringName(spec[1]))
	AwArtDress.apply(visual, AwWeaponArt.weapon_rows("")[StringName(spec[1])])
	var art := AwModelCache.instantiate(visual.model_path)
	art.basis = visual.orientation()
	subject.add_child(art)
	var out := {}
	if spec[2] != "":
		var fitting := GSWeaponFitting.new()
		fitting.weapon_id = StringName("aw_" + String(spec[1]))
		fitting.fit(StringName(spec[2]), StringName(spec[3]))
		out = (load(DRESS) as Script).call("apply", art, fitting, visual.model_forward, {})
	var parts: Array = out.get("parts", [])
	if spec[2] != "" and parts.is_empty():
		push_error("optic_sheet: nothing fitted for %s" % spec[0])
	var target: Node3D = parts[0] if not parts.is_empty() else art
	var box := _box(target)
	var middle := box.get_center()
	var line: Dictionary = out.get("line", {})
	var eye := Vector3(middle.x, box.end.y, box.end.z + 0.2)
	var look := Vector3(middle.x, box.end.y, box.position.z)
	if not line.is_empty():
		var rear: Vector3 = art.global_transform * (line.rear as Vector3)
		var front: Vector3 = art.global_transform * (line.front as Vector3)
		var along := (front - rear).normalized()
		eye = rear - along * (0.07 if out.get("scoped", false) else 0.14)
		look = front
	if spec[2] == "side":
		# A lamp is seen from in front of it.
		# From ahead and outboard of the rail it sits on, so the gun is not in the way.
		var outward := signf(middle.x - _box(art).get_center().x)
		eye = middle + Vector3(0.07 * (outward if outward != 0.0 else -1.0), 0.03, -0.14)
		look = middle
	elif spec[2] == "":
		# The gun's own sights: the rear notch's height is found by eye height over the whole gun.
		eye = Vector3(middle.x, box.end.y - 0.004, box.end.z + 0.16)
		look = Vector3(middle.x, box.end.y - 0.004, box.position.z)
	made.eye = eye
	made.look = look
	made.middle = middle
	made.side = middle + Vector3(-0.7, 0.45, 0.55).normalized() * maxf(box.size.length() * 1.5, 0.12)
	if out.get("scoped", false) and not (out.get("ocular", []) as Array).is_empty():
		var scope: Script = load("res://addons/fc_weapons/view/aw_scope_glass.gd")
		var glass: Node3D = scope.call("build", {"ocular": out.ocular}, VIEW_LAYER)
		if glass != null:
			for mi: VisualInstance3D in art.find_children("*", "VisualInstance3D", true, false):
				mi.layers = 1 << (VIEW_LAYER - 1)
			art.add_child(glass)
			scope.call("hide_baked", art, glass)
			made.glass = glass
			made.scope = scope
	return made


func _box(node: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or not mi.is_visible_in_tree() or mi.name == &"Beam" or mi.name == &"Dot":
			continue
		var local := mi.global_transform * mi.get_aabb()
		box = local if first else box.merge(local)
		first = false
	return box


func _world() -> void:
	var holder := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	sky = ProceduralSkyMaterial.new()
	sky.sky_top_color = Color(0.25, 0.45, 0.8)
	sky.sky_horizon_color = Color(0.72, 0.78, 0.86)
	sky.ground_horizon_color = Color(0.45, 0.42, 0.36)
	env.sky = Sky.new()
	env.sky.sky_material = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	holder.environment = env
	root.add_child(holder)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 30, 0)
	root.add_child(sun)
	moon = OmniLight3D.new()
	moon.position = Vector3(-0.4, 0.5, 0.3)
	moon.omni_range = 4.0
	moon.light_color = Color(0.6, 0.7, 1.0)
	root.add_child(moon)
	# A far wall of blocks and a ground, so see-through shows.
	for i in 40:
		var block := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.7, 0.5 + float(i % 4) * 0.45, 0.5)
		var material := StandardMaterial3D.new()
		material.albedo_color = Color.from_hsv(float(i % 7) / 7.0, 0.35, 0.35 + 0.4 * float(i % 2))
		mesh.material = material
		block.mesh = mesh
		block.position = Vector3(float(i - 20) * 0.75, mesh.size.y * 0.5 - 1.2, -9.0)
		root.add_child(block)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 60)
	var soil := StandardMaterial3D.new()
	soil.albedo_color = Color(0.4, 0.37, 0.3)
	plane.material = soil
	ground.mesh = plane
	ground.position.y = -1.2
	root.add_child(ground)


func _light(set_to: Array) -> void:
	sun.light_energy = set_to[0]
	sun.visible = set_to[0] > 0.0
	env.background_energy_multiplier = set_to[1]
	moon.light_energy = set_to[2]
	moon.visible = set_to[2] > 0.0
