extends RefCounted

## The suite's hidden-gun section: the wall-free pass ([AwViewOverlay]) is a CanvasLayer, which a hidden view model's
## visibility never reaches. A dead player's gun against a wall went on drawing over the kill view and the free camera
## (footage-1217 seg2 #12, seg3 #20). Reports through the suite's `_begin`, `_check` and `_end`.

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	if not AwViewOverlay.supported():
		print("SKIP hidden overlay: no wall-free pass on this platform")
		return
	suite._begin("a hidden gun draws no wall-free pass")
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4.0, 4.0, 0.2)
	shape.shape = box
	wall.add_child(shape)
	wall.position = Vector3(0.0, 0.0, -0.35)
	suite.add_child(wall)
	var camera := Camera3D.new()
	suite.add_child(camera)
	camera.current = true
	var lamp := OmniLight3D.new()
	wall.add_child(lamp)
	var view := AwViewModel.new()
	camera.add_child(view)
	var art := AwWeaponVisual.make(&"minigun")
	AwArtDress.apply(art, AwWeaponArt.weapon_rows("")[&"minigun"])
	view.equip(art)
	for _i in 20:
		await suite.get_tree().physics_frame
		view.advance(0.02)
	var on := view._overlay != null and view._overlay.is_active()
	suite._check("against a wall the shown gun's wall-free pass is on", on)
	# A camera skips a light on a layer outside its own cull mask: with the view lights on layer 1 this pass drew the gun
	# near black, so it flipped dark and bright whenever something came near the muzzle (footage-2327).
	var seen := 0
	var lights := 0
	for n: Node in view.find_children("*", "Light3D", true, false):
		if n.is_in_group(AwViewModel.VIEW_LIGHT_GROUP):
			lights += 1
			seen += int(on and ((n as Light3D).layers & view._overlay._camera.cull_mask) != 0)
	suite._check("the wall-free pass sees every view light (%d of %d)" % [seen, lights], lights >= 2 and seen == lights)
	suite._check("the wall-free pass sees a world lamp", on and (lamp.layers & view._overlay._camera.cull_mask) != 0)
	# A map's lights built after the view model (a match's sun is): a sun left on the gun's layer lights it in the player's
	# camera and not in the wall-free pass, so the gun darkened as it touched a wall (dm_pit: 120 to 80 of 255).
	var late_sun := DirectionalLight3D.new()
	suite.add_child(late_sun)
	var late_lamp := OmniLight3D.new()
	suite.add_child(late_lamp)
	await suite.get_tree().process_frame
	await suite.get_tree().process_frame
	var bit := 1 << (view.view_layer - 1)
	suite._check("a sun added after the view model is off the gun's layer in both passes (mask %d)" % late_sun.light_cull_mask,
		(late_sun.light_cull_mask & bit) == 0)
	suite._check("a lamp added after the view model is seen by the wall-free pass (layers %d)" % late_lamp.layers,
		on and (late_lamp.layers & view._overlay._camera.cull_mask) != 0)
	late_sun.free()
	late_lamp.free()
	view.visible = false
	var off := true
	# Still processed while hidden (a dead player's rig is): every frame must leave the pass off, not only the one it hid on.
	for _i in 20:
		await suite.get_tree().physics_frame
		view.advance(0.02)
		off = off and not view._overlay.is_active()
	suite._check("hidden against the same wall, it stays off every frame", on and off)
	view.visible = true
	view.advance(0.02)
	suite._check("shown again, it comes back", view._overlay.is_active())
	view.queue_free()
	camera.queue_free()
	wall.queue_free()
	suite._end()
	await _parked_fit()
	await _ports()
	_first_frame()


## A rig equipped under no camera (the kill view's parked spares) holds its gun where a camera's rig does: the parked one
## was fitted to the 90-degree reference lens, and a death replay drew the long guns' hands off the frame's bottom right.
func _parked_fit() -> void:
	suite._begin("a parked rig fits its hold to its own lens")
	var camera := Camera3D.new()
	camera.fov = 75.0
	suite.add_child(camera)
	var worst := 0.0
	for id: StringName in [&"bullpup", &"battle_rifle", &"machine_pistol"]:
		var rows := AwWeaponArt.weapon_rows("")
		if not rows.has(id):
			continue
		var mounted := AwViewModel.new()
		camera.add_child(mounted)
		var parked := AwViewModel.new()
		suite.add_child(parked)
		for view: AwViewModel in [mounted, parked]:
			var art := AwWeaponVisual.make(id)
			AwArtDress.apply(art, rows[id])
			view.equip(art)
		worst = maxf(worst, maxf((mounted._art.view_offset - parked._art.view_offset).length(), absf(mounted._art.view_scale - parked._art.view_scale)))
		suite._check("%s: a parked rig fits under the lens it will draw at (%s, %s)" % [id, parked.fit_lens(), mounted.fit_lens()],
			parked.fit_lens().is_equal_approx(mounted.fit_lens()))
		mounted.queue_free()
		parked.queue_free()
	suite._check("the parked rigs hold their guns where a mounted rig does (%.4f m apart at worst)" % worst, worst < 0.001)
	camera.queue_free()
	suite._end()
	_unheld_rows()


## A gun no rig of this client has held (the killer's, in a kill replay) is drawn by rules no rig handed its def row: they
## read the pack's own row, or the replay drew the Machine Pistol's and Battle Rifle's firing hand off the frame (footage-1217).
func _unheld_rows() -> void:
	suite._begin("rules no rig has fed read the pack's own ads rows")
	var rules := AwAdsRules.new()
	var row: Dictionary = AwWeaponArt.wall_row(&"battle_rifle")
	suite._check("battle_rifle: an unfed rules object takes the row's grip height (%.2f, row %s)" % [float(rules.value_for(&"battle_rifle", "hip_fit_grip_y")), row.get("hip_fit_grip_y")],
		is_equal_approx(float(rules.value_for(&"battle_rifle", "hip_fit_grip_y")), float(row.get("hip_fit_grip_y", -1.0))))
	suite._check("battle_rifle: and its muzzle slide (%.3f)" % rules.hip_fit_muzzle_x_for(&"battle_rifle"),
		is_equal_approx(rules.hip_fit_muzzle_x_for(&"battle_rifle"), float(row.get("hip_fit_muzzle_x", -1.0))))
	suite._check("a host's prefixed id reads the same row (aw_battle_rifle)",
		is_equal_approx(float(rules.value_for(&"aw_battle_rifle", "hip_fit_grip_y")), float(row.get("hip_fit_grip_y", -1.0))))
	suite._check("pistol: a row writing its grip still turns the muzzle slide off, unfed", AwAdsRules.new().hip_fit_muzzle_x_for(&"pistol") == 0.0)
	rules.set_def_row(&"battle_rifle", {"hip_fit_grip_y": 0.5})
	suite._check("a rig's def row replaces the pack's row", is_equal_approx(float(rules.value_for(&"battle_rifle", "hip_fit_grip_y")), 0.5))
	suite._end()


## The port's three memory levers: the stripped environment copy, the cap on full-size ports, and the picture-sized target.
func _ports() -> void:
	suite._begin("overlay ports: post effects stripped, count capped, sized to the picture")
	# A viewport of known size: the headless window's own can be 0 or 1 px.
	var host := SubViewport.new()
	host.size = Vector2i(320, 200)
	suite.add_child(host)
	var camera := Camera3D.new()
	var env := Environment.new()
	env.glow_enabled = true
	env.ssao_enabled = true
	env.ssr_enabled = true
	camera.environment = env
	host.add_child(camera)
	camera.current = true
	var a := AwViewOverlay.new()
	var b := AwViewOverlay.new()
	suite.add_child(a)
	suite.add_child(b)
	a.setup(suite, 2)
	b.setup(suite, 2)
	var saved_cap := AwViewOverlay.max_full_ports
	var saved_idle := AwViewOverlay.release_idle_sec
	AwViewOverlay.release_idle_sec = 0.0
	# Other rigs of the suite may still hold full-size ports: count against them.
	var base := AwViewOverlay.full_port_count()
	a.update(true, camera)
	var seen: Environment = a._camera.environment
	suite._check("the gun pass draws with a copy that has no glow, SSAO or SSR",
		seen != env and not seen.glow_enabled and not seen.ssao_enabled and not seen.ssr_enabled)
	suite._check("the camera's own environment keeps them", env.glow_enabled and env.ssao_enabled and env.ssr_enabled)
	AwViewOverlay.strip_post_fx = false
	a.update(false, null)
	a.update(true, camera)
	suite._check("strip off: the pass draws with the camera's own environment", a._camera.environment == env)
	AwViewOverlay.strip_post_fx = true
	var window := camera.get_viewport()
	var full := Vector2i(window.get_visible_rect().size)
	suite._check("a live port is the size of the window's picture (%s vs %s, %d full)" % [a._viewport.size, full, AwViewOverlay.full_port_count()], a._viewport.size == full and AwViewOverlay.full_port_count() == base + 1)
	a.update(false, null)
	AwViewOverlay.max_full_ports = base + 1
	b.update(true, camera)
	suite._check("at the cap, a new port takes the idle one's target (%d full)" % AwViewOverlay.full_port_count(),
		b._viewport.size == full and a._viewport.size.x <= 2 and AwViewOverlay.full_port_count() == base + 1)
	a.update(true, camera)
	suite._check("with the other port live, the new one stays off", not a.is_active() and a._viewport.size.x <= 2)
	AwViewOverlay.max_full_ports = 0
	a.update(true, camera)
	suite._check("cap 0 is no cap: both ports are full-size", a.is_active() and b._viewport.size == full and a._viewport.size == full)
	a.size_scale = 0.5
	a._drawn.shrink()
	a.update(true, camera)
	suite._check("a scaled port is smaller (%s of %s)" % [a._viewport.size, full], a._viewport.size == Vector2i(160, 100))
	AwViewOverlay.max_full_ports = saved_cap
	AwViewOverlay.release_idle_sec = saved_idle
	a.queue_free()
	b.queue_free()
	camera.queue_free()
	host.queue_free()
	suite._end()


## The first live frame draws its own picture, not what the memory of an undrawn target held, and the pass samples textures as the
## player's viewport does. game-fatal-contact's tools/gun_look_probe.gd (first:1) measures the same on a GPU.
func _first_frame() -> void:
	suite._begin("overlay port: drawn on its first live frame, as sharp as the screen")
	var host := SubViewport.new()
	host.size = Vector2i(320, 200)
	host.texture_mipmap_bias = 0.75
	host.anisotropic_filtering_level = Viewport.ANISOTROPY_8X
	suite.add_child(host)
	var camera := Camera3D.new()
	host.add_child(camera)
	camera.current = true
	var port := AwViewOverlay.new()
	suite.add_child(port)
	port.setup(suite, 2)
	port.update(true, camera)
	suite._check("the first live frame is drawn whether or not the last one used it", _mode(port) == SubViewport.UPDATE_ALWAYS)
	port.update(true, camera)
	suite._check("a second update before that frame is drawn keeps it so", _mode(port) == SubViewport.UPDATE_ALWAYS)
	# A headless run draws no frames, so the count of drawn frames is moved by hand.
	port._drawn.fresh_from -= 1
	port.update(true, camera)
	suite._check("once drawn, the port stops with the viewport that shows it", _mode(port) == SubViewport.UPDATE_WHEN_VISIBLE)
	port.update(false, null)
	port.update(true, camera)
	suite._check("live again, its first frame is drawn too", _mode(port) == SubViewport.UPDATE_ALWAYS)
	port._drawn.fresh_from -= 1
	port.update(true, camera)
	host.size = Vector2i(400, 250)
	port.update(true, camera)
	suite._check("a resized port is drawn at once", port._viewport.size == host.size and _mode(port) == SubViewport.UPDATE_ALWAYS)
	suite._check("it takes the screen's mip bias (%.2f)" % port._viewport.texture_mipmap_bias, is_equal_approx(port._viewport.texture_mipmap_bias, 0.75))
	suite._check("and its anisotropic filtering", port._viewport.anisotropic_filtering_level == Viewport.ANISOTROPY_8X)
	host.scaling_3d_scale = 0.5
	port.update(true, camera)
	suite._check("at half 3D scale it adds the bias the screen adds (%.2f)" % port._viewport.texture_mipmap_bias, is_equal_approx(port._viewport.texture_mipmap_bias, -0.25))
	port.queue_free()
	host.queue_free()
	suite._end()


func _mode(port: AwViewOverlay) -> SubViewport.UpdateMode:
	return port._viewport.render_target_update_mode
