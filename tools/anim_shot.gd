extends Node3D
## Every animation of one gun, two sheets per id in `--out`: `<id>_fp.png` (idle, sway, ADS, fire, three reload moments,
## draw, inspect, sprint) and `<id>_tp.png` (the world model others see: idle, aim, fire, three reload moments, left and
## front). Run on a GPU box: tools/anim_shot.tscn -- --out DIR --ids lmg,m249
## The arms and gloves here are the pack's own stand-ins (no game is mounted): a game with its own arms draws those instead
## (FC: team camo sleeves and fingered gloves), so judge hands in a real match (game-fatal-contact tools/real_match.sh).

const SIZE := Vector2i(640, 360)
const FP_STATES: Array[StringName] = [&"idle", &"sway", &"ads", &"fire", &"reload25", &"reload50", &"reload75", &"draw", &"inspect", &"sprint"]
const TP_STATES: Array[StringName] = [&"idle", &"aim", &"fire", &"reload25", &"reload50", &"reload75", &"side", &"front"]
const STEP := 1.0 / 60.0
const HandReach := preload("res://addons/fc_weapons/view/aw_hand_reach.gd")
## With `--reload`: the empty reload at four moments and at the bolt/handle step, then a partial one.
const RELOAD_STATES: Array[StringName] = [&"reload15", &"reload35", &"reload55", &"reload68", &"chamber25", &"chamber75", &"partial50", &"partial80"]

## With `--bolt`: the gun at rest, then the bolt part way back, furthest back and home again after one shot. `--left` shows the feed side.
const BOLT_STATES: Array[StringName] = [&"idle", &"bolt50", &"bolt95", &"home"]

## With `--ads`: the settled aim alone, one full frame per gun.
const ADS_STATES: Array[StringName] = [&"ads"]

var _camera: Camera3D
var _side: Camera3D


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[args.find("--out") + 1]
	DirAccess.make_dir_recursive_absolute(out)
	_stage()
	for id in args[args.find("--ids") + 1].split(",", false):
		await _first_person(id, out)
		if not ("--reload" in args or "--bolt" in args or "--ads" in args):
			await _third_person(id, out)
		print("ANIMSHOT ", id)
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
	sun.rotation_degrees = Vector3(-42.0, 30.0, 0.0)
	add_child(sun)
	_camera = Camera3D.new()
	_camera.fov = 70.0
	_camera.near = 0.01
	add_child(_camera)
	_side = Camera3D.new()
	_side.fov = 34.0
	_side.near = 0.01
	_side.position = Vector3(1.0, 0.0, -0.45)
	_side.rotation = Vector3(0.0, PI / 2.0, 0.0)
	add_child(_side)
	_camera.make_current()


func _art(id: String) -> AwWeaponVisual:
	var art := AwWeaponVisual.make(StringName(id))
	AwArtDress.apply(art, AwWeaponArt.row_of(StringName(id)))
	return art


func _first_person(id: String, out: String) -> void:
	var reload := "--reload" in OS.get_cmdline_user_args()
	var bolt := "--bolt" in OS.get_cmdline_user_args()
	var ads := "--ads" in OS.get_cmdline_user_args()
	var states := ADS_STATES if ads else BOLT_STATES if bolt else RELOAD_STATES if reload else FP_STATES
	var columns := 1 if ads else 4 if reload or bolt else 5
	var sheet := Image.create(SIZE.x * columns, SIZE.y * ceili(float(states.size()) / columns), false, Image.FORMAT_RGBA8)
	for index in states.size():
		var state := states[index]
		# A fresh view per state, so one animation never leaks into the next shot.
		var view := AwViewModel.new()
		_camera.add_child(view)
		view.equip(_art(id))
		await _run(view, 0 if state == &"draw" else 45)
		var frames := 30
		match state:
			&"sway":
				for frame in 20:
					_camera.rotation.y += 0.03
					view.advance(STEP)
					await get_tree().process_frame
				frames = 0
			&"ads":
				view.aim(true)
			&"fire":
				view.on_fired()
				frames = 2
			&"reload15", &"reload25", &"reload35", &"reload50", &"reload55", &"reload68", &"reload75":
				view.on_reload_begin(0, 100)
				view.on_reload(float(String(state).right(2)) / 100.0)
			&"partial50", &"partial80":
				view.on_reload_begin(12, 30)
				view.on_reload(float(String(state).right(2)) / 100.0)
			&"chamber25", &"chamber75":
				view.on_reload_begin(0, 100)
				view.on_reload(0.01)
				view.on_reload(_chamber_at(view, float(String(state).right(2)) / 100.0))
			&"bolt50", &"bolt95", &"home":
				_shoot(view, 2.0 if state == &"home" else float(String(state).right(2)) / 100.0)
				frames = 0
			&"draw":
				frames = 8
			&"inspect":
				view.inspect()
				frames = 70
			&"sprint":
				view.set_sprinting(true)
				frames = 50
		await _run(view, frames)
		if bolt:
			_look_from_side(view)
		await _cell(sheet, index, columns)
		_camera.rotation = Vector3.ZERO
		view.queue_free()
		await get_tree().process_frame
	sheet.save_png(out.path_join(id + "_fp.png"))


## One shot, stopped once the part it throws is [param back] (0..1) of its way back, or after half a second.
func _shoot(view: AwViewModel, back: float) -> void:
	var shot := GSWeaponOutcome.of(GSWeaponOutcome.KIND_SHOT)
	shot.used = true
	view.on_used(shot)
	for _i in 120:
		view.advance(1.0 / 240.0)
		if view._cycle_back >= back:
			return


## [param share] of the way through whatever runs the bolt home: the release press, else the handle or slide pull.
func _chamber_at(view: Node, share: float) -> float:
	var seq: Object = view.get(&"_seq")
	for phase: StringName in [&"release", &"charge_back", &"slide_back"]:
		var span: Vector2 = seq.call(&"_span", phase)
		if span.x >= 0.0:
			return lerpf(span.x, span.y, share)
	return 0.9


func _third_person(id: String, out: String) -> void:
	var sheet := Image.create(SIZE.x * 4, SIZE.y * 2, false, Image.FORMAT_RGBA8)
	# Narrow lens so the whole gun fills the cell at this distance.
	_camera.fov = 34.0
	for index in TP_STATES.size():
		var state := TP_STATES[index]
		var gun := AwWorldModel.new()
		add_child(gun)
		gun.equip(_art(id))
		# Seen from the gun's right, 1.3 m off, the muzzle to the right of the frame.
		_camera.position = Vector3(1.3, 0.05, -0.15)
		_camera.rotation = Vector3(0.0, PI / 2.0, 0.0)
		if state == &"side":
			_camera.position.x = -1.3
			_camera.rotation.y = -PI / 2.0
		elif state == &"front":
			_camera.position = Vector3(0.7, 0.25, -1.2)
			_camera.look_at(Vector3(0.0, 0.0, -0.15))
		await _run(gun, 20)
		var frames := 4
		match state:
			&"aim":
				gun.on_aiming(true)
			&"fire":
				gun.on_fired()
				frames = 2
			&"reload25", &"reload50", &"reload75":
				gun.on_reloading(true)
				# The watcher's reload runs on its own clock: advance to the fraction.
				var want := float(String(state).right(2)) / 100.0
				for frame in 1200:
					if gun.reload_fraction() >= want:
						break
					gun.advance(STEP)
				frames = 1
		await _run(gun, frames)
		await _cell(sheet, index, 4)
		gun.queue_free()
		await get_tree().process_frame
	_camera.fov = 70.0
	_camera.position = Vector3.ZERO
	_camera.rotation = Vector3.ZERO
	sheet.save_png(out.path_join(id + "_tp.png"))


func _run(model: Node3D, frames: int) -> void:
	for frame in frames:
		model.call(&"advance", STEP)
		await get_tree().process_frame


## Puts the side camera level with the gun in [param view], whole gun in frame: its right side, or with `--left` the feed side.
func _look_from_side(view: AwViewModel) -> void:
	var gun := view.weapon_node()
	var box := HandReach.bounds_in(gun, gun)
	var side := -1.0 if "--left" in OS.get_cmdline_user_args() else 1.0
	var reach := (gun.global_transform.basis * box.size).length()
	_side.global_position = gun.global_transform * box.get_center() + Vector3(side * maxf(reach, 0.2), 0.0, 0.0)
	_side.rotation = Vector3(0.0, side * PI / 2.0, 0.0)


func _cell(sheet: Image, index: int, columns: int) -> void:
	if "--bolt" in OS.get_cmdline_user_args():
		# The port is on the gun's right: look at that side, not over the stock.
		_side.make_current()
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	_camera.make_current()
	image.convert(Image.FORMAT_RGBA8)
	image.resize(SIZE.x, SIZE.y)
	sheet.blit_rect(image, Rect2i(Vector2i.ZERO, SIZE), Vector2i(index % columns, index / columns) * SIZE)
