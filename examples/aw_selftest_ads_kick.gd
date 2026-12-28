extends RefCounted

## ADS kick section: every gun with a sight line or a scope body, bare and with every optic it takes, fires a long burst
## while aimed, walking and turning; the sights (and the eyepiece) must stay in the middle of the screen, and the gun
## stays drawn. The aim's own recoil is the camera's and is not drawn here.

const SETTLE := 80
const STEP := 1.0 / 60.0
## The farthest a sight point or eyepiece centre may leave its resting direction, degrees.
const CENTRAL := 2.5
## The most an eyepiece may grow on screen.
const GROWTH := 1.15
const BURST_SECONDS := 3.0
const MAX_SHOTS := 40
## The walk and turn held during the burst: m/s and degrees a second.
const WALK := 2.0
const TURN := 40.0

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._begin("aimed fire keeps the sight on screen")
	var arts := {}
	for made: AwWeaponVisual in AwPackSource.stand_in_art(AwSpawnProvider.weapon_defs(), AwSpawnProvider):
		arts[StringName(String(made.id).trim_prefix(AwSpawnProvider.id_prefix))] = made
	AwAttachmentPack.register_art()
	var cat := AwSpawnProvider.attachment_defs()
	var camera := Camera3D.new()
	camera.fov = 75.0
	suite.add_child(camera)
	var measured := 0
	var scoped := 0
	var strayed: Array[String] = []
	var swelled: Array[String] = []
	var hidden: Array[String] = []
	var lowered: Array[String] = []
	var worst := 0.0
	var worst_growth := 1.0
	for def: GSWeaponDef in AwSpawnProvider.weapon_defs():
		var role := StringName(String(def.id).trim_prefix(AwSpawnProvider.id_prefix))
		var ballistics := def.tuning as GSWeaponBallistics
		if ballistics == null or not arts.has(role):
			continue
		var optics: Array = [&""]
		optics.append_array(cat.choices_for(def).get(GSWeaponAttachment.MOUNT_OPTIC, []))
		for optic: StringName in optics:
			var tag := String(role) if optic == &"" else "%s/%s" % [role, optic]
			var view := AwViewModel.new()
			camera.add_child(view)
			view.equip(arts[role])
			view.scope_body = true
			view.set_kick_params(def.params)
			if optic != &"":
				var fit := GSWeaponFitting.make(def.id)
				fit.fit(GSWeaponAttachment.MOUNT_OPTIC, optic)
				view.set_fitting(fit)
			view.aim(true)
			for _i in SETTLE:
				view.advance(STEP)
			var rest := _points(view)
			if not rest.is_empty():
				var radius := _radius(view)
				var got := _burst(view, def, arts[role], rest, radius)
				var off: float = got["off"]
				var grown: float = got["grown"]
				var gone: bool = got["gone"]
				var held: float = got["held"]
				measured += 1
				scoped += 1 if radius > 0.0 else 0
				worst = maxf(worst, off)
				worst_growth = maxf(worst_growth, grown)
				if off > CENTRAL:
					strayed.append("%s %.1f deg" % [tag, off])
				if grown > GROWTH:
					swelled.append("%s %.2fx" % [tag, grown])
				if gone:
					hidden.append(tag)
				# Only a bolt is worked with the head off the scope.
				if held < 1.0 and (arts[role] as AwWeaponVisual).cycle_style != &"bolt":
					lowered.append("%s %.2f" % [tag, held])
			view.free()
	camera.queue_free()
	print("  ADS burst: %d gun and optic pairs (%d with an eyepiece), worst %.2f deg, eyepiece %.2fx" % [measured, scoped, worst, worst_growth])
	suite._check("aimed, no sight leaves %.1f degrees of its rest under sustained fire (%d pairs; strayed: %s)" % [CENTRAL, measured, ", ".join(strayed)],
		measured >= 20 and strayed.is_empty())
	suite._check("aimed, no eyepiece grows past %.2fx under sustained fire (%d scopes; grew: %s)" % [GROWTH, scoped, ", ".join(swelled)],
		scoped >= 2 and swelled.is_empty())
	suite._check("aimed with the scope body, the gun and its sight stay drawn under sustained fire (hidden: %s)" % ", ".join(hidden), hidden.is_empty())
	suite._check("aimed, only a bolt gun takes the eye off its sight between shots (lowered: %s)" % ", ".join(lowered), lowered.is_empty())
	suite._end()


## One gun's burst: the farthest the sight strays (degrees), the eyepiece's growth, whether the gun hid and the lowest the aim went.
static func _burst(view: AwViewModel, def: GSWeaponDef, art: AwWeaponVisual, rest: Array[Vector3], radius: float) -> Dictionary:
	var ballistics := def.tuning as GSWeaponBallistics
	var interval := maxf(STEP, float(def.use_interval_ticks) / float(AwWeaponPack.TICK_RATE))
	var frames := maxi(1, roundi(interval / STEP))
	var got := {"off": 0.0, "grown": 1.0, "gone": false, "held": 1.0}
	var yaw := 0.0
	view._pose.fire_interval = interval
	for _shot in clampi(ceili(BURST_SECONDS / interval), 3, MAX_SHOTS):
		view.on_fired(Vector2(ballistics.recoil_pitch, ballistics.recoil_yaw))
		view.fire_interval = interval
		# A bolt takes the head off the scope by design, so its burst is measured with the eye on it.
		if art.cycle_style != &"bolt":
			view._start_cycle(interval)
		for _f in frames:
			yaw += TURN * STEP
			view.drive(Vector2(yaw, 0.0), WALK, true, false, WALK)
			view.advance(STEP)
			got["gone"] = got["gone"] or not view._animated.visible
			got["held"] = minf(got["held"], view._aim_fraction)
			var now := _points(view)
			for k in mini(now.size(), rest.size()):
				got["off"] = maxf(got["off"], rad_to_deg(now[k].angle_to(rest[k])))
			if radius > 0.0:
				got["grown"] = maxf(got["grown"], _radius(view) / radius)
	return got


## The directions from the eye (the camera, the view's parent) to the sight line's two ends and the eyepiece's centre; empty for a gun with neither.
static func _points(view: AwViewModel) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var sights := view.sight_points()
	for key: String in ["rear", "front"]:
		if sights.has(key):
			out.append((view.transform * (sights[key] as Vector3)).normalized())
	if view.scope_body_active():
		var ocular := view.scope_ocular_points()
		out.append(((view.get_parent() as Node3D).to_local(ocular["centre"] as Vector3)).normalized())
	return out


## The eyepiece's apparent radius (tangent), 0 without a scope body.
static func _radius(view: AwViewModel) -> float:
	if not view.scope_body_active():
		return 0.0
	var ocular := view.scope_ocular_points()
	var eye := (view.get_parent() as Node3D).global_position
	return (ocular["centre"] as Vector3).distance_to(ocular["edge"] as Vector3) / maxf(0.001, (ocular["centre"] as Vector3).distance_to(eye))
