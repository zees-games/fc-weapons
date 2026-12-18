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
