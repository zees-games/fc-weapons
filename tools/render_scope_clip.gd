extends SceneTree
## Scope clips for the visual judge: a scoped gun at the hip, aimed, and zoomed through both levels, with landmarks (pillars at 8, 25 and 80 m, a fence, ground) so the lens shows what is behind it.
## One PNG per frame under <out>/<gun>/<clip>/, which tools/render_scope_clip.sh turns into <out>/<gun>/<clip>.mp4. Args: out dir under the project; gun id or comma-separated ids (default sniper); clip names (default all).
## Clips: hip_idle (lens see-through with sway), aim_in, zoom_cycle (both levels, back to the widest), lower. By name only: reload, and flash (aimed, without and with the shot's own muzzle light, the eyepiece ring measured).
const W := 960
const H := 540
const FPS := 30
var _view: AwViewModel
var _overlay: AwScopeOverlay
var _cam: Camera3D
var _frame := 0
var _dir := ""
var _failed := 0
## The least share of the frame outside the lens ring the gun must cover at full aim with the scope body on.
const GUN_SHARE_MIN := 0.02
## The most the lens may sit off the screen's centre at full aim, in pixels: the ocular is on the sight line.
const LENS_OFF_MAX := 12.0
## The most the shot's own light may brighten the eyepiece ring (a colour channel's mean, 0 to 1): image noise only.
## With the housing wound inside out the sniper measured 0.026 and the rail rifle 0.048.
const FLASH_RISE_MAX := 0.01


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var out := ProjectSettings.globalize_path("res://" + a[0])
	var guns := (a[1] if a.size() > 1 else "sniper").split(",")
	root.size = Vector2i(W, H)
	_world()
	_cam = Camera3D.new()
	_cam.fov = 90.0
	_cam.position = Vector3(0, 1.6, 0)
	root.add_child(_cam)
	_cam.current = true
	for gun in guns:
		await _gun(out, StringName(gun), a[2] if a.size() > 2 else "")
	quit(_failed)


## One gun's clips, in a view model and HUD of its own; [param only] is clip names (comma-separated), empty for all.
func _gun(out: String, id: StringName, only: String) -> void:
	_view = AwViewModel.new()
	_view.ads_rules = AwAdsRules.load_config()  # the game sets it: it sizes the hip pose and holds the zoom levels
	_view.hands_fov = 55.0
	_view.scope_body = true  # the game default: the rifle's own scope body, not a flat lens over a hidden gun
	_cam.add_child(_view)
	var art := AwWeaponVisual.make(id)
	AwArtDress.apply(art, AwWeaponArt.weapon_rows("")[id])
	_view.equip(art)
	_overlay = AwScopeOverlay.new()  # the HUD's scope: the zoomed picture in the ocular, as the game draws it
	var hud := CanvasLayer.new()
	root.add_child(hud)
	hud.add_child(_overlay)
	_overlay.bind_camera(_cam, (1 << (_view.view_layer - 1)) if _view.view_layer > 0 else 0)  # as the game HUD binds it: the lens never sees the hands
	_overlay.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_overlay.size = root.get_visible_rect().size  # the canvas's units, which a stretched project draws larger than the window
	for _i in 60:
		await _step(false)
	if only.is_empty() or only.contains("hip_idle"):
		await _clip(out, id, "hip_idle", 90, func(_f: int) -> void: _view.aim(false))
	if only.is_empty() or only.contains("aim_in"):
		await _clip(out, id, "aim_in", 75, func(_f: int) -> void: _view.aim(true))
		await _gun_check(id)
	if only.contains("reload"):  # asked for by name: an empty-magazine reload from the hip, for the receiver and magazine
		await _clip(out, id, "reload", 90, func(f: int) -> void:
			_view.aim(false)
			if f == 0:
				_view.on_reload_begin(0, 10, 0.0, 1.5)
			_view.on_reload(float(f) / 89.0))
	if only.is_empty() or only.contains("zoom_cycle"):
		await _clip(out, id, "zoom_cycle", 150, func(f: int) -> void:
			_view.aim(true)
			if f == 40 or f == 100:
				_view.cycle_zoom())
	if only.is_empty() or only.contains("lower"):
		await _clip(out, id, "lower", 60, func(_f: int) -> void: _view.aim(false))
	if only.contains("flash"):
		await _flash_check(out, id)
	print("RESULT scope clips %s zoom_levels=%s" % [id, str(_view.zoom_scales())])
	_view.queue_free()
	hud.queue_free()


## Renders [param frames] frames of one clip, calling [param drive] before each.
func _clip(out: String, id: StringName, name: String, frames: int, drive: Callable) -> void:
	_dir = "%s/%s/%s" % [out, id, name]
	DirAccess.make_dir_recursive_absolute(_dir)
	for f in frames:
		drive.call(f)
		await _step(true)
		_cam.fov = 90.0 * _view.view_fov_scale()  # as the game: a lens scope leaves the main view at the hip's
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		img.save_png("%s/%04d.png" % [_dir, f])


## At full aim through the lens with the scope body on, the gun must be drawn round the ring: the same frame with and
## without the gun differs on at least [constant GUN_SHARE_MIN] of the pixels outside the lens. A lens over a hidden or
## missing gun fails the run.
func _gun_check(id: StringName) -> void:
	if not _view.is_scoped():
		print("RESULT scope gun %s skipped: not scoped at full aim (no zoom levels)" % id)
		return
	var body := _view.scope_body_active()
	var lens := GSSimScopeLens.body_lens(_overlay)
	var to_image := float(H) / _overlay.size.y  # canvas units to the saved frame's pixels
	var centre: Vector2 = lens["centre"] * to_image if not lens.is_empty() else Vector2(W, H) * 0.5
	var radius: float = lens["radius"] * to_image if not lens.is_empty() else float(H) * float(_view.scope_style().get("lens_circle", 0.46)) * 0.5
	await RenderingServer.frame_post_draw
	var with_gun := root.get_texture().get_image()
	_view.set_process(false)
	var was := _view._animated.visible
	_view._animated.visible = false
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var without := root.get_texture().get_image()
	_view._animated.visible = was
	_view.set_process(true)
	var outside := 0
	var differ := 0
	var ring := radius * 1.05
	for y in range(0, H, 2):
		for x in range(0, W, 2):
			if Vector2(x, y).distance_to(centre) <= ring:
				continue
			outside += 1
			var a := with_gun.get_pixel(x, y)
			var b := without.get_pixel(x, y)
			if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.06:
				differ += 1
	var share := float(differ) / float(maxi(outside, 1))
	var off := centre.distance_to(Vector2(W, H) * 0.5)
	print("RESULT scope lens %s centre=%s radius=%.1f overlay=%s visible=%s fov=%.1f" % [id, centre, radius, _overlay.size, root.get_visible_rect().size, _cam.fov])
	var ok := body and was and share >= GUN_SHARE_MIN and off <= LENS_OFF_MAX
	print("RESULT scope gun %s %s body=%s drawn=%s gun_share_outside_lens=%.3f (min %.2f)" % [id, "ok" if ok else "FAIL", body, was, share, GUN_SHARE_MIN])
	if not ok:
		_failed = 1


const FlashProbe := preload("res://examples/aw_flash_probe.gd")


## The eyepiece ring faces the eye and the flash is in front of the muzzle, so the shot's light must not brighten it:
## a ring that turns orange on every shot has its faces lit from behind.
func _flash_check(out: String, id: StringName) -> void:
	_dir = "%s/%s/flash" % [out, id]
	DirAccess.make_dir_recursive_absolute(_dir)
	_view.aim(true)
	for _i in 75:
		await _step(false)
	_view.set_process(false)
	var before := await _ring_colour("dark")
	var fx := AwShotFx.new()
	fx.first_person = true
	fx.first_person_layer = _view.view_layer
	root.add_child(fx)
	GSFxLightBudget.reset()
	FlashProbe.fire(fx, _view.muzzle_transform(), 1.0, AwWeaponSound.class_for(id, GSWeaponOutcome.KIND_SHOT), id)
	if fx._shot_crowd != null:
		fx._shot_crowd.set_process(false)  # the light stays at its peak
	var lights := fx.count_of(&"flashlight")
	var lit := await _ring_colour("lit")
	var rise := maxf(lit.r - before.r, maxf(lit.g - before.g, lit.b - before.b))
	var ok := lights > 0 and rise <= FLASH_RISE_MAX
	print("RESULT scope flash %s %s lights=%d ring dark=%s lit=%s rise=%.3f (max %.2f)" % [id, "ok" if ok else "FAIL", lights, before, lit, rise, FLASH_RISE_MAX])
	if not ok:
		_failed = 1
	fx.queue_free()
	_view.set_process(true)


## Saves the frame as [param name] and returns the mean colour of the eyepiece's back face, just outside the lens.
func _ring_colour(name: String) -> Color:
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.save_png("%s/%s.png" % [_dir, name])
	var lens := GSSimScopeLens.body_lens(_overlay)
	var to_image := float(H) / _overlay.size.y
	var centre: Vector2 = lens["centre"] * to_image if not lens.is_empty() else Vector2(W, H) * 0.5
	var radius: float = lens["radius"] * to_image if not lens.is_empty() else float(H) * 0.25
	var sum := Color(0, 0, 0)
	var count := 0
	for i in 360:
		for share: float in [1.10, 1.12, 1.14]:
			var at := Vector2i(centre + Vector2.from_angle(TAU * float(i) / 360.0) * radius * share)
			if at.x >= 0 and at.y >= 0 and at.x < W and at.y < H:
				sum += img.get_pixelv(at)
				count += 1
	return sum / float(maxi(count, 1))


func _step(_save: bool) -> void:
	_view.advance(1.0 / float(FPS))
	_overlay.follow(_view)
	await process_frame


func _world() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.68, 0.82)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.65)
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	root.add_child(sun)
	var ground := MeshInstance3D.new()
	ground.mesh = PlaneMesh.new()
	(ground.mesh as PlaneMesh).size = Vector2(600, 600)
	ground.material_override = _paint(Color(0.35, 0.42, 0.28))
	root.add_child(ground)
	# Pillars in the line of sight and to its sides; the far ones read only through magnification.
	for spec in [[8.0, 0.0, Color(0.9, 0.15, 0.1)], [25.0, -2.0, Color(0.1, 0.7, 0.2)], [80.0, 1.0, Color(0.15, 0.3, 0.95)],
			[80.0, -6.0, Color(0.95, 0.85, 0.1)], [25.0, 5.0, Color(0.9, 0.5, 0.1)]]:
		var pillar := MeshInstance3D.new()
		pillar.mesh = BoxMesh.new()
		(pillar.mesh as BoxMesh).size = Vector3(0.6, 3.0, 0.6) * maxf(1.0, float(spec[0]) / 25.0)
		pillar.position = Vector3(float(spec[1]), 1.5, -float(spec[0]))
		pillar.material_override = _paint(spec[2])
		root.add_child(pillar)
	for i in 40:
		var post := MeshInstance3D.new()
		post.mesh = BoxMesh.new()
		(post.mesh as BoxMesh).size = Vector3(0.2, 1.2, 0.2)
		post.position = Vector3(-14.0 + float(i) * 0.7, 0.6, -50.0)
		post.material_override = _paint(Color(0.8, 0.8, 0.8) if i % 2 == 0 else Color(0.2, 0.2, 0.2))
		root.add_child(post)


func _paint(colour: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = colour
	return m
