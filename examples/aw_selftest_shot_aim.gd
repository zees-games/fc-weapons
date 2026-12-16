extends RefCounted

## The suite's shot-aim section: a watcher's flash and tracer for somebody else's shot fly along the carrier's aim
## ([method AwWorldModel.on_fired_at]), not along a barrel carried low. A remote SMG carried at the thigh pointed its barrel
## at the floor and drew every tracer and its flash glow there (FC judge, SMG floor glow). Reports through `_check`.

const CHECKS := 5

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._begin("a watcher's shot flies along the carrier's aim")
	var held := AwWorldModel.new()
	held.sounds = false
	held.effects = true
	suite.add_child(held)
	var art := AwWeaponVisual.make(&"rifle")
	AwArtDress.apply(art, AwWeaponArt.weapon_rows("")[&"rifle"])
	held.equip(art)
	await suite.get_tree().process_frame
	# Carried at the thigh, barrel to the floor: 1.0 m under a 1.6 m eye.
	held.global_transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0.0, 0.6, 0.0))
	var eye := Vector3(0.0, 1.6, 0.0)
	var aim := Vector3(0.0, 0.0, -1.0)
	var barrel := held.muzzle_transform()
	suite._check("no aim set: the shot is the barrel's own (%s)" % [barrel.origin],
		held.shot_transform().is_equal_approx(barrel))
	held._shot_eye = eye
	held._shot_aim = aim
	var low := held.shot_transform()
	suite._check("a gun carried at the thigh: the shot starts ahead of the eye (%s), not at the floor-pointing muzzle" % [low.origin],
		low.origin.distance_to(eye + aim * held.aim_muzzle_ahead) < 0.001)
	suite._check("and flies along the aim, not the barrel (%s)" % [-low.basis.z],
		(-low.basis.z).dot(aim) > 0.999)
	# Up at the shoulder: the muzzle 0.15 m under the aim line, 0.6 m out.
	held.global_transform = Transform3D(Basis.IDENTITY, Vector3(0.05, 1.45, -0.1))
	var up_muzzle := held.muzzle_transform().origin
	var shoulder := held.shot_transform()
	suite._check("a gun held up starts the shot at its own muzzle (%s, muzzle %s)" % [shoulder.origin, up_muzzle],
		shoulder.origin.is_equal_approx(up_muzzle) and (-shoulder.basis.z).dot(aim) > 0.999)
	held.on_fired_at(Vector2(0.5, 0.1), AwWeaponNet.KIND_SHOT, eye, aim)
	suite._check("on_fired_at draws one tracer and clears the aim after (tracers %d)" % held._shot_fx().tracer_count(),
		held._shot_fx().tracer_count() == 1 and held._shot_aim.is_zero_approx())
	held.free()
	suite._end()
