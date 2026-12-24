extends RefCounted

## The suite's watcher-gun section (FC judge rm14): the flash and the tracer of somebody else's shot start at the drawn muzzle
## (an LMG at the hip, 1.9 m from a far eye, had them sent ahead of the head), a launcher reloaded in a watcher's view shows its
## rocket at the support hand, and a rifle pressed to a wall is pulled back off it.

const CHECKS := 21
const NEAR := 0.03
## The guns that leave no case behind: cylinders and break barrels keep theirs, launchers and energy guns have none.
const NO_CASE: Array[StringName] = [&"revolver", &"derringer", &"launcher", &"quad_launcher", &"grenade_launcher", &"beamer", &"charge_rifle"]

class Carry extends RefCounted:
	var reloading := false
	var switching := false

	func set_class(_kind: Variant) -> void:
		pass

	func fired() -> void:
		pass


class Person extends Node3D:
	var sprint_blend := 0.0
	var carry: Variant = null

	func swing(_which: StringName) -> void:
		pass

	func set_hold(_kind: int) -> void:
		pass

	func set_support_grip(_at: Vector3) -> void:
		pass

## Stands in for the skeleton update: after every other _process, it queues the move that poses the gun.
class LatePose extends Node:
	var person: Node3D = null

	func _init() -> void:
		process_priority = 200

	func _process(_delta: float) -> void:
		person.set_deferred("global_position", person.global_position + Vector3(0.0, 0.15, -0.1))
		set_process(false)


var suite: Node


func _init(host: Node) -> void:
	suite = host


func _model(id: StringName) -> Array:
	var person := Person.new()
	suite.add_child(person)
	var held := AwWorldModel.new()
	held._own_tick = true
	held.sounds = false
	person.add_child(held)
	held.equip(suite._dressed(id))
	held.set_ticking(false)
	held.set_process(false)
	held.advance(1.0 / 60.0)
	return [person, held]


func run() -> void:
	suite._begin("a watcher's flash starts at the drawn muzzle, a launcher reload shows its rocket, a rifle backs off a wall")
	for id in [&"lmg", &"launcher"]:
		var made := _model(id)
		var person: Node3D = made[0]
		var held: AwWorldModel = made[1]
		# Carried at the hip, 0.6 m under and 1.3 m ahead of the eye: the muzzle is far from the eye, the grip is not.
		person.global_position = Vector3(0.2, 1.0, 0.0)
		held.advance(1.0 / 60.0)
		var eye := Vector3(0.0, 1.6, 1.3)
		held._shot_eye = eye
		held._shot_aim = Vector3(0.0, 0.0, -1.0)
		var muzzle := held.muzzle_transform().origin
		var shot := held.shot_transform().origin
		suite._check("%s: the shot (flash, tracer) starts at the drawn muzzle though it is %.1f m from the eye (off %.3f m)" % [id, muzzle.distance_to(eye), shot.distance_to(muzzle)],
			shot.distance_to(muzzle) < NEAR and muzzle.distance_to(eye) > held.aim_muzzle_reach)
		person.free()
	var made := _model(&"launcher")
	var person: Node3D = made[0]
	var held: AwWorldModel = made[1]
	held.on_reloading(true)
	var period := held._cycle_seconds()
	var early := false
	var shown := false
	var late := false
	var worst := 0.0
	var steps := int(period * 60.0)
	for i in steps:
		held.advance(1.0 / 60.0)
		var f := held.reload_fraction()
		var vis: bool = held._round != null and held._round.visible
		if f >= 0.0 and f < 0.22 and vis:
			early = true
		if f >= 0.72 and vis:
			late = true
		if f >= 0.3 and f < 0.65:
			shown = shown or vis
			if vis:
				# The hand the reload asks for: _support_world is the magazine's path, which a launcher's round does not follow.
				var middle := held._round.global_transform * Vector3(0.0, held.ROUND_HELD_ROCKET, 0.0)
				worst = maxf(worst, middle.distance_to(held._round_hand(f)))
	suite._check("the launcher's rocket is in the support hand mid-reload (within %.2f m of it) and a part of the cycle shows it" % worst, shown and worst < 0.02)
	suite._check("and it is not there before a quarter or after 0.7 of the reload", not early and not late)
	held.on_reloading(false)
	for i in 30:
		held.advance(1.0 / 60.0)
	suite._check("and it is gone once the reload ends", held._round == null or not held._round.visible)
	person.free()
	_carried_reload()
	_every_weapon()
	await _posed_after_process()
	await _cases_leave_the_port()
	# A rifle with a wall 0.35 m in front of the grip.
	made = _model(&"rifle")
	person = made[0]
	held = made[1]
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4.0, 4.0, 0.1)
	shape.shape = box
	wall.add_child(shape)
	wall.position = Vector3(0.0, 0.0, -0.35)
	person.add_child(wall)
	var before := held.muzzle_transform().origin.z
	for i in 40:
		await suite.get_tree().physics_frame
		held.advance(1.0 / 30.0)
	var face := wall.global_position.z + 0.05
	var muzzle_z := held.muzzle_transform().origin.z
	suite._check("a rifle with a wall 0.3 m ahead is pulled back (pull %.2f m, muzzle z %.2f -> %.2f)" % [held.wall_amount(), before, muzzle_z], held.wall_amount() > 0.05)
	suite._check("and its muzzle stays out of the wall (muzzle z %.3f, wall face z %.3f)" % [muzzle_z, face], muzzle_z >= face - 0.02)
	var rifle_eye := Vector3(0.0, 0.3, 0.3)
	held._shot_eye = rifle_eye
	held._shot_aim = Vector3(0.0, 0.0, -1.0)
	var origin := held.shot_transform().origin
	suite._check("a wall-pulled rifle's tracer and flash start at its drawn muzzle (off %.3f m)" % origin.distance_to(held.muzzle_transform().origin),
		origin.distance_to(held.muzzle_transform().origin) < NEAR)
	person.free()
	suite._end()


## Every weapon seen firing: the flash stays on the muzzle while the gun moves under it, only the guns that should throw a
## case do, and each reloading gun has a reload set of its class.
func _every_weapon() -> void:
	var adrift := PackedStringArray()
	var cases := PackedStringArray()
	var generic := PackedStringArray()
	for id: StringName in AwWeaponPack.SOUND_CLASSES:
		var sound_class: StringName = AwWeaponPack.SOUND_CLASSES[id]
		# The minigun never reloads; a shotgun loads shells.
		if id != &"minigun" and sound_class != &"shotgun" and not GSWeaponSound.RELOAD_CLASS.has(sound_class):
			generic.append(id)
		var made := _model(id)
		var person: Node3D = made[0]
		var held: AwWorldModel = made[1]
		held.effects = true
		var fx := held._shot_fx()
		fx.binbun_flash = false
		held.on_fired(Vector2(0.5, 0.1))
		if fx.shell_count() != (0 if NO_CASE.has(id) else 1):
			cases.append("%s %d" % [id, fx.shell_count()])
		# The carry raising the gun after the shot.
		person.global_position += Vector3(0.0, 0.15, -0.1)
		fx.advance(0.01)
		var flashes := 0
		var muzzle := held.muzzle_transform().origin
		for row: Dictionary in fx._live:
			if row["kind"] == &"flash":
				flashes += 1
				var off := (row["node"] as Node3D).global_position.distance_to(muzzle)
				if off > NEAR:
					adrift.append("%s %.2f m" % [id, off])
		if flashes == 0:
			adrift.append("%s no flash" % id)
		person.free()
	suite._check("every weapon's watched flash rides its muzzle as the gun rises (off: %s)" % ", ".join(adrift), adrift.is_empty())
	suite._check("only guns that eject throw a case, one a shot (wrong: %s)" % ", ".join(cases), cases.is_empty())
	suite._check("every reloading gun has its class's reload set, not the generic one (generic: %s)" % ", ".join(generic), generic.is_empty())


## A skeleton poses and kicks the carried gun in a deferred call, after every _process: the flash is drawn on the muzzle that
## call leaves, not the one the effects' own _process saw.
func _posed_after_process() -> void:
	var made := _model(&"rifle")
	var person: Node3D = made[0]
	var held: AwWorldModel = made[1]
	held.effects = true
	var fx := held._shot_fx()
	fx.binbun_flash = false
	# Two frames, so the sections before do not age the flash out with one long delta.
	await suite.get_tree().process_frame
	await suite.get_tree().process_frame
	held.on_fired(Vector2(0.5, 0.1))
	var pose := LatePose.new()
	pose.person = person
	person.add_child(pose)
	# A timer fires after the frame's deferred calls, before it is drawn.
	await suite.get_tree().create_timer(0.0).timeout
	var muzzle := held.muzzle_transform().origin
	var off := INF
	for row: Dictionary in fx._live:
		if row["kind"] == &"flash":
			off = (row["node"] as Node3D).global_position.distance_to(muzzle)
	suite._check("a flash is drawn on the muzzle a deferred skeleton update leaves (off %.3f m)" % off, off < NEAR)
	person.free()


## A spent case leaves the port where the gun is when it leaves: after the carry and the skeleton have moved it, and after a
## bolt or pump action's wait. A gun put away meanwhile drops none.
func _cases_leave_the_port() -> void:
	for id: StringName in [&"rifle", &"sniper"]:
		var made := _model(id)
		var person: Node3D = made[0]
		var held: AwWorldModel = made[1]
		held.effects = true
		var fx := held._shot_fx()
		await suite.get_tree().process_frame
		await suite.get_tree().process_frame
		var fired_at := held.eject_transform().origin
		held.on_fired(Vector2(0.5, 0.1))
		var pose := LatePose.new()
		pose.person = person
		person.add_child(pose)
		if id == &"sniper":
			# The shooter runs on before the bolt is worked.
			person.global_position += Vector3(2.0, 0.0, 0.0)
		var off := INF
		for i in 120:
			await suite.get_tree().create_timer(0.0).timeout
			if not fx._shells.is_empty():
				off = (fx._shells[0]["node"] as Node3D).global_position.distance_to(held.eject_transform().origin)
				break
			OS.delay_msec(10)
		suite._check("%s: its case leaves the port as the gun is now, %.2f m from where the shot was (off %.3f m)" % [id, fired_at.distance_to(held.eject_transform().origin), off], off < NEAR)
		person.free()
	var made := _model(&"sniper")
	var person: Node3D = made[0]
	var held: AwWorldModel = made[1]
	held.effects = true
	var fx := held._shot_fx()
	held.on_fired(Vector2(0.5, 0.1))
	held.equip(suite._dressed(&"pistol"))
	for i in 3:
		fx.advance(0.3)
		await suite.get_tree().process_frame
	suite._check("a sniper put away before its bolt is worked drops no case (%d)" % fx.shell_count(), fx.shell_count() == 0)
	person.free()


## A carried launcher's reload keeps its rear end off the head: it is never higher than at rest, and moves little a frame.
func _carried_reload() -> void:
	var made := _model(&"launcher")
	var person: Node3D = made[0]
	var held: AwWorldModel = made[1]
	person.carry = Carry.new()
	held.advance(1.0 / 60.0)
	held.advance(1.0 / 60.0)
	var rear_rest := held._holder.global_transform * Vector3(0.0, 0.0, 0.9)
	held.on_reloading(true)
	var rise := -1.0
	var step := 0.0
	var last := rear_rest
	for i in int(held._cycle_seconds() * 60.0):
		held.advance(1.0 / 60.0)
		var rear := held._holder.global_transform * Vector3(0.0, 0.0, 0.9)
		rise = maxf(rise, rear.y - rear_rest.y)
		step = maxf(step, rear.distance_to(last))
		last = rear
	suite._check("the carried launcher is dipped, not just posed (carry %s)" % [held._carry != null], held._carry != null)
	suite._check("its rear end never rises over its rest height through the reload (max rise %.3f m; rm14 launcher D3, the bell onto the head)" % rise, rise <= 0.005)
	suite._check("and the pose moves at most 0.02 m a frame (%.4f m)" % step, step <= 0.02)
	person.free()
