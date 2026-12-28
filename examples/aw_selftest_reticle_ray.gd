extends RefCounted

## Reticle to shot: every gun and optic that is looked through, aimed, firing, walking and turning. The ray the view hands the game
## must be the one through the reticle or sight drawn, and the angles gs-sim makes of it must point back along it.

const SETTLE := 80
const STEP := 1.0 / 60.0
const SHOTS := 12
## The most the shot's direction may differ from the reticle's ray, degrees.
const AGREE := 0.05

var suite: Node

var _pose: Object = ClassDB.instantiate(&"GSSimWeaponPose")
var _camera: Camera3D
var _overlay: AwScopeOverlay
var _measured := 0
var _missing: Array[String] = []
var _apart: Array[String] = []
var _hip: Array[String] = []
var _worst := 0.0
var _farthest := 0.0


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	if not ClassDB.class_exists(&"GSSimReticle"):
		return
	suite._begin("the shot goes where the reticle points")
	var arts := {}
	for made: AwWeaponVisual in AwPackSource.stand_in_art(AwSpawnProvider.weapon_defs(), AwSpawnProvider):
		arts[StringName(String(made.id).trim_prefix(AwSpawnProvider.id_prefix))] = made
	AwAttachmentPack.register_art()
	_camera = Camera3D.new()
	_camera.fov = 75.0
	suite.add_child(_camera)
	_overlay = AwScopeOverlay.new()
	suite.add_child(_overlay)
	_overlay.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_overlay.size = Vector2(1280, 720)
	_overlay.bind_camera(_camera)
	_every_optic(arts)
	_overlay.free()
	_camera.queue_free()
	print("  reticle: %d gun and optic pairs, worst disagreement %.3f deg, farthest from the camera axis %.2f deg" % [
		_measured, _worst, _farthest])
	suite._check("aimed through a scope or optic, the view hands out a reticle ray (%d pairs; none: %s)" % [_measured, ", ".join(_missing)],
		_measured >= 20 and _missing.is_empty())
	suite._check("the reticle ray and the shot's angles stay within %.2f deg (%s)" % [AGREE, ", ".join(_apart)], _apart.is_empty())
	suite._check("at the hip there is no reticle ray (%s)" % ", ".join(_hip), _hip.is_empty())
	suite._end()


func _every_optic(arts: Dictionary) -> void:
	var cat := AwSpawnProvider.attachment_defs()
	for def: GSWeaponDef in AwSpawnProvider.weapon_defs():
		var role := StringName(String(def.id).trim_prefix(AwSpawnProvider.id_prefix))
		if not (def.tuning is GSWeaponBallistics) or not arts.has(role):
			continue
		var optics: Array = [&""]
		optics.append_array(cat.choices_for(def).get(GSWeaponAttachment.MOUNT_OPTIC, []))
		for optic: StringName in optics:
			_one(def, arts[role], optic, String(role) if optic == &"" else "%s/%s" % [role, optic])


func _one(def: GSWeaponDef, art: AwWeaponVisual, optic: StringName, tag: String) -> void:
	var view := AwViewModel.new()
	_camera.add_child(view)
	view.equip(art)
	view.scope_body = true
	view.set_kick_params(def.params)
	if optic != &"":
		var fit := GSWeaponFitting.make(def.id)
		fit.fit(GSWeaponAttachment.MOUNT_OPTIC, optic)
		view.set_fitting(fit)
	_frame(view)
	if view.reticle_ray != Vector3.ZERO:
		_hip.append(tag)
	view.aim(true)
	for _i in SETTLE:
		view.advance(STEP)
	_frame(view)
	# Iron sights have neither a scope nor a fitted sight line: they shoot along the camera.
	if view.has_scope() or view.reticle_ray != Vector3.ZERO:
		_fire(view, def.tuning as GSWeaponBallistics, tag)
	view.free()


func _frame(view: AwViewModel) -> void:
	view.advance(STEP)
	_overlay.follow(view)
	_overlay.ray_solver.call(&"aim")


func _fire(view: AwViewModel, ballistics: GSWeaponBallistics, tag: String) -> void:
	var yaw := 0.0
	var lost := false
	var off := 0.0
	view._pose.fire_interval = 0.2
	for _shot in SHOTS:
		view.on_fired(Vector2(ballistics.recoil_pitch, ballistics.recoil_yaw))
		for _f in 4:
			yaw += 40.0 * STEP
			view.drive(Vector2(yaw, 0.0), 2.0, true, false, 2.0)
			_frame(view)
			var ray := view.reticle_ray
			if ray == Vector3.ZERO:
				# A bolt takes the head off the scope.
				lost = lost or view._aim_fraction >= 0.9
				continue
			off = maxf(off, _disagreement(view, ray))
	_measured += 1
	_worst = maxf(_worst, off)
	if lost:
		_missing.append(tag)
	if off > AGREE:
		_apart.append("%s %.2f deg" % [tag, off])


## The ray against what is drawn, and against the angles the game's command carries back.
func _disagreement(view: AwViewModel, ray: Vector3) -> float:
	var from_axis := rad_to_deg(ray.angle_to(Vector3.FORWARD))
	_farthest = maxf(_farthest, from_axis)
	var off := 0.0
	var drawn := _drawn(view, _camera)
	if drawn != Vector3.ZERO:
		off = rad_to_deg(ray.angle_to(drawn))
	if from_axis < 3.0:
		var turn: Vector2 = _pose.call(&"reticle_offset", ray, Vector2.ZERO, 0.0)
		var shot := Basis.from_euler(Vector3(deg_to_rad(turn.x), deg_to_rad(turn.y), 0.0)) * Vector3.FORWARD
		off = maxf(off, rad_to_deg(ray.angle_to(shot)))
	return off


## The direction of what is drawn under the reticle, apart from the overlay's own sum: the eyepiece's centre of a scope body,
## the front sight of a fitted optic. Zero for a flat lens.
static func _drawn(view: AwViewModel, camera: Camera3D) -> Vector3:
	if view.scope_body_active():
		return camera.to_local(view.scope_ocular_points()["centre"] as Vector3).normalized()
	if view.has_scope():
		return Vector3.ZERO
	return (view.transform * (view.sight_points()["front"] as Vector3)).normalized()
