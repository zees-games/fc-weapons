extends RefCounted

## The shooter's rail beam starts at the muzzle the rig reports (the world model's once the view is hidden), not by the eye,
## so other cameras see it leave the gun; the ribbon is never under 4 px at any screen height (thinner reads as dotted).
## Reports through the suite's `_check`, inside the section that calls it.

const ShotCrowd := preload("res://addons/fc_weapons/view/aw_shot_crowd.gd")

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	_tethered()
	_floor_px()
	_held_beam()
	_older_arsenal()


func _tethered() -> void:
	var gun := Node3D.new()
	suite.add_child(gun)
	gun.global_position = Vector3(0.0, 1.5, 0.0)
	var fx := AwShotFx.new()
	suite.add_child(fx)
	var outcome := GSWeaponOutcome.new()
	outcome.used = true
	outcome.kind = AwWeaponNet.kind_name(AwWeaponNet.KIND_SHOT)
	var shot := GSShot.new()
	shot.origin = Vector3(0.0, 1.6, 0.0)
	shot.direction = Vector3.FORWARD
	shot.max_range = 40.0
	outcome.shots.append(shot)
	fx.rail_charge = 1.0
	fx.play_use(outcome, gun.global_transform, &"charge_rifle", gun.get_global_transform)
	var parts := fx.shown_nodes(AwShotFx._rail_mat())
	var ribbon: MeshInstance3D = parts.back() if not parts.is_empty() else null
	# The view is hidden and the camera now sees the world model's muzzle, 40 cm lower and to the right.
	var moved := Vector3(0.3, 1.1, 0.1)
	gun.global_position = moved
	fx.advance(0.01)
	var start := ribbon.global_transform * Vector3(0.0, 0.5, 0.0) if is_instance_valid(ribbon) else Vector3.INF
	var end := ribbon.global_transform * Vector3(0.0, -0.5, 0.0) if is_instance_valid(ribbon) else Vector3.INF
	suite._check("the shooter's rail beam starts at the muzzle it is tethered to after the muzzle moves (%.3f m off; end %.3f m off the line)"
			% [start.distance_to(moved), absf(end.x)],
		ribbon != null and start.distance_to(moved) < 0.01 and absf(end.x) < 0.01)
	fx.free()
	gun.free()


func _floor_px() -> void:
	var mat := preload("res://addons/fc_weapons/view/aw_shot_fx_materials.gd")._rail_mat() as ShaderMaterial
	# Read from the code: the headless renderer answers no uniform defaults.
	var code := mat.shader.code
	var found := RegEx.create_from_string("uniform float min_px[^=;]*=\\s*([0-9.]+)").search(code)
	var low: Variant = float(found.get_string(1)) if found != null else null
	var floored := code.contains("max(min_px * lines, min_px)")
	suite._check("the rail ribbon is never under 4 px, at any screen height (min_px %s, absolute floor %s)" % [low, floored],
		low is float and float(low) >= 4.0 and floored)


## The held beam was one flat box with nothing at either end (vj judge: "flat cyan beam, no emitter glow or impact").
func _held_beam() -> void:
	var gun := Node3D.new()
	suite.add_child(gun)
	gun.global_position = Vector3(0.0, 1.5, 0.0)
	var fx := AwShotFx.new()
	suite.add_child(fx)
	var landed := Vector3(0.0, 1.5, -8.0)
	fx.body_trace = func(_eye: Vector3, _dir: Vector3, _reach: float) -> Dictionary:
		return {"position": landed, "normal": Vector3.BACK, "collider": null, "shape": -1}
	var crowd := fx._make_shot_crowd() as ShotCrowd
	if crowd != null:
		crowd.fire(fx, gun.global_transform, PackedVector3Array([gun.global_position, Vector3.FORWARD]), ShotCrowd.BEAM, 40.0, 0.0,
				0.0, AwWeaponSound.RIFLE, &"rifle", true, gun.get_global_transform)
	var moved := Vector3(0.3, 1.1, 0.1)
	gun.global_position = moved
	fx.advance(0.01)
	var ribbons := 0
	var at_gun := false
	var at_hit := false
	for node: MeshInstance3D in _beam_parts(fx):
		if node.material_override is ShaderMaterial:
			var start := node.global_transform * Vector3(0.0, 0.5, 0.0)
			ribbons += 1 if start.distance_to(moved) < 0.01 else 0
		else:
			at_gun = at_gun or node.global_position.distance_to(moved) < 0.01
			# Drawn nearer the eye than it stands, or the surface it is centred on cuts the disc in half.
			var glow := node.material_override as BaseMaterial3D
			at_hit = at_hit or (node.global_position.distance_to(landed) < 0.1 and glow != null and glow.use_z_clip_scale and glow.z_clip_scale < 0.97)
	suite._check("the held beam is a ribbon tethered to the gun, glowing at its emitter and where it lands (ribbons %d, emitter %s, hit %s)"
			% [ribbons, at_gun, at_hit], ribbons == 1 and at_gun and at_hit)
	fx.free()
	gun.free()


## The ribbon and glows of the held beam [param fx] shows.
func _beam_parts(fx: AwShotFx) -> Array[Node3D]:
	var out := fx.shown_nodes(AwShotFx._beam_mat())
	out.append_array(fx.shown_nodes(AwShotFx._beam_glow_mat()))
	out.append_array(fx.shown_nodes(AwShotFx._beam_hit_mat()))
	return out


## A gs-weapon at the pack's floor (GS_WEAPON_MIN) has no charge clock of its own: a direct call to one passes every
## compile and fails on each tick in a game.
func _older_arsenal() -> void:
	var source := FileAccess.get_file_as_string((AwWeaponRig as Script).resource_path)
	var direct := source.contains("arsenal.charging_since(") or source.contains("arsenal.max_hold_ticks(")
	suite._check("the rig asks a gs-weapon's API 93 charge clock by name only", not source.is_empty() and not direct)
