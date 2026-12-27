extends RefCounted

## ADS kick section: every gun with a sight line or a scope body fires a long burst while aimed; the sights (and the
## eyepiece) must stay in the middle of the screen. The aim's own recoil is the camera's and is not drawn here.

const SETTLE := 80
const STEP := 1.0 / 60.0
## The farthest a sight point or eyepiece centre may leave its resting direction, degrees.
const CENTRAL := 2.0
## The most an eyepiece may grow on screen.
const GROWTH := 1.15
const BURST_SECONDS := 3.0
const MAX_SHOTS := 40

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._begin("aimed fire keeps the sight on screen")
	var arts := {}
	for made: AwWeaponVisual in AwPackSource.stand_in_art(AwSpawnProvider.weapon_defs(), AwSpawnProvider):
		arts[StringName(String(made.id).trim_prefix(AwSpawnProvider.id_prefix))] = made
	var camera := Camera3D.new()
	camera.fov = 75.0
	suite.add_child(camera)
	var measured := 0
	var scoped := 0
	var strayed: Array[String] = []
	var swelled: Array[String] = []
	var worst := 0.0
	var worst_growth := 1.0
	for def: GSWeaponDef in AwSpawnProvider.weapon_defs():
		var role := StringName(String(def.id).trim_prefix(AwSpawnProvider.id_prefix))
		var ballistics := def.tuning as GSWeaponBallistics
		if ballistics == null or not arts.has(role):
			continue
		var view := AwViewModel.new()
		camera.add_child(view)
		view.equip(arts[role])
		view.scope_body = true
		view.set_kick_params(def.params)
		view.aim(true)
		for _i in SETTLE:
			view.advance(STEP)
		var rest := _points(view)
		if not rest.is_empty():
			var radius := _radius(view)
			var interval := maxf(STEP, float(def.use_interval_ticks) / float(AwWeaponPack.TICK_RATE))
			var shots := clampi(ceili(BURST_SECONDS / interval), 3, MAX_SHOTS)
			var frames := maxi(1, roundi(interval / STEP))
			var off := 0.0
			var grown := 1.0
			view._pose.fire_interval = interval
			for _shot in shots:
				view.on_fired(Vector2(ballistics.recoil_pitch, ballistics.recoil_yaw))
				for _f in frames:
					view.advance(STEP)
					var now := _points(view)
					for k in mini(now.size(), rest.size()):
						off = maxf(off, rad_to_deg(now[k].angle_to(rest[k])))
					if radius > 0.0:
						grown = maxf(grown, _radius(view) / radius)
			measured += 1
			scoped += 1 if radius > 0.0 else 0
			worst = maxf(worst, off)
			worst_growth = maxf(worst_growth, grown)
			if off > CENTRAL:
				strayed.append("%s %.1f deg" % [role, off])
			if grown > GROWTH:
				swelled.append("%s %.2fx" % [role, grown])
		view.free()
	camera.queue_free()
	print("  ADS burst: %d guns (%d with an eyepiece), worst %.2f deg, eyepiece %.2fx" % [measured, scoped, worst, worst_growth])
	suite._check("aimed, no sight leaves %.0f degrees of its rest under sustained fire (%d guns; strayed: %s)" % [CENTRAL, measured, ", ".join(strayed)],
		measured >= 20 and strayed.is_empty())
	suite._check("aimed, no eyepiece grows past %.2fx under sustained fire (%d scopes; grew: %s)" % [GROWTH, scoped, ", ".join(swelled)],
		scoped >= 2 and swelled.is_empty())
	suite._end()


## The directions from the eye to the sight line's two ends and the eyepiece's centre; empty for a gun with neither.
static func _points(view: AwViewModel) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var sights := view.sight_points()
	for key: String in ["rear", "front"]:
		if sights.has(key):
			out.append((sights[key] as Vector3).normalized())
	if view.scope_body_active():
		var ocular := view.scope_ocular_points()
		out.append((view.global_transform.affine_inverse() * (ocular["centre"] as Vector3)).normalized())
	return out


## The eyepiece's apparent radius (tangent), 0 without a scope body.
static func _radius(view: AwViewModel) -> float:
	if not view.scope_body_active():
		return 0.0
	var ocular := view.scope_ocular_points()
	var eye := view.global_transform.origin
	return (ocular["centre"] as Vector3).distance_to(ocular["edge"] as Vector3) / maxf(0.001, (ocular["centre"] as Vector3).distance_to(eye))
