extends RefCounted

## The launchers' section: a shot moves the drawn gun and the camera enough to see, and a watched reload has one round that
## the support hand takes from the belt to the mouth the gun loads by, with the grip staying where the carry holds it.

const LAUNCHERS: Array[StringName] = [&"launcher", &"quad_launcher", &"grenade_launcher"]
## One shot's drawn climb (degrees), push back (metres) and camera turn (degrees), at least.
const CLIMB_MIN := 8.0
const BACK_MIN := 0.05
const CAMERA_MIN := 2.0
## How far the drawn muzzle moves in the first quarter second of a shot in the whole view model (metres), at least.
const MUZZLE_MIN := 0.04
## The round's middle is in the hand to this, and reaches the mouth to this (metres).
const IN_HAND := 0.005
const AT_MOUTH := 0.02
## The most a carried launcher sinks off its carry in a reload (metres): the trigger hand does not follow it.
const SINK_MAX := 0.02

class Carry extends RefCounted:
	var reloading := false
	var switching := false
	var raised := false

	func set_class(_kind: Variant) -> void:
		pass

	func fired() -> void:
		pass


class Person extends Node3D:
	var sprint_blend := 0.0
	var grip := Vector3.INF
	var carry: Variant = null

	func swing(_which: StringName) -> void:
		pass

	func set_hold(_kind: int) -> void:
		pass

	func set_support_grip(at: Vector3) -> void:
		grip = at


var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._begin("a launcher's shot is seen, and its watched reload carries a round to the mouth")
	for id in LAUNCHERS:
		_kick(id)
		_reload(id)
	suite._end()
	load("res://examples/aw_selftest_launcher_loads.gd").new(suite).run()
	load("res://examples/aw_selftest_launcher_hud.gd").new(suite).run()


func _kick(id: StringName) -> void:
	var def := AwWeaponPack.weapons({}, "", false).filter(func(d: GSWeaponDef) -> bool: return d.id == id)[0] as GSWeaponDef
	var b := def.tuning as GSWeaponBallistics
	var interval := float(def.use_interval_ticks) / float(AwWeaponPack.TICK_RATE)
	var recoil := Vector2(b.recoil_pitch, b.recoil_yaw)
	var trace: Array[float] = suite._kick_trace(def.params, recoil, interval)
	var camera := Camera3D.new()
	suite.add_child(camera)
	var view := AwViewModel.new()
	view.show_arms = false
	camera.add_child(view)
	view.set_kick_params(def.params)
	view.fire_interval = interval
	view.equip(suite._dressed(id))
	for _i in 80:
		view._process(0.02)
	var rest := view.muzzle_transform().origin
	var outcome := GSWeaponOutcome.new()
	outcome.used = true
	outcome.kind = GSWeaponOutcome.KIND_SPAWN
	outcome.recoil = recoil
	view.on_used(outcome)
	var moved := 0.0
	for _i in 15:
		view._process(1.0 / 60.0)
		moved = maxf(moved, view.muzzle_transform().origin.distance_to(rest))
	camera.free()
	print("  %s kick: gun %.2f deg, back %.3f m, camera %.2f deg, drawn muzzle %.3f m" % [id, trace[1], trace[2], trace[0], moved])
	suite._check("a %s shot climbs %.0f+ degrees, shoves back %.2f+ m and turns the camera %.0f+ degrees" % [id, CLIMB_MIN, BACK_MIN, CAMERA_MIN],
		trace[1] >= CLIMB_MIN and trace[2] >= BACK_MIN and trace[0] >= CAMERA_MIN)
	suite._check("the %s's drawn muzzle moves %.3f m (%.2f+) as it fires" % [id, moved, MUZZLE_MIN], moved >= MUZZLE_MIN)


func _reload(id: StringName) -> void:
	var person := Person.new()
	person.carry = Carry.new()
	suite.add_child(person)
	var held := AwWorldModel.new()
	held._own_tick = true
	person.add_child(held)
	held.equip(suite._dressed(id))
	held.set_ticking(false)
	held.set_process(false)
	for _i in 30:
		held.advance(1.0 / 60.0)
	var rest := held._holder.position
	if id == &"launcher":
		_seated(held)
	held.on_reloading(true)
	var frames := 0
	var loose := 0.0
	var nearest := INF
	var was := Vector3.INF
	var sink := 0.0
	for _i in int(held._cycle_seconds() * 60.0) - 1:
		held.advance(1.0 / 60.0)
		sink = maxf(sink, held._holder.position.distance_to(rest))
		if held._round == null or not held._round.visible:
			was = Vector3.INF
			continue
		frames += 1
		var middle := held._round.global_transform * Vector3(0.0, held.ROUND_HELD_ROCKET if AwMissileArt.is_rocket(held._round_part) else held.ROUND_HELD_GRENADE, 0.0)
		# The palm slides from the middle to the tail as it pushes, so it is on the round's body, not at one point of it.
		loose = maxf(loose, Geometry3D.get_closest_point_to_segment(person.grip, held._round.global_position, middle).distance_to(person.grip))
		# Along its way since the last frame: a push covers more than AT_MOUTH in one.
		var mouth: Vector3 = held.round_mouth()
		nearest = minf(nearest, Geometry3D.get_closest_point_to_segment(mouth, was if was.is_finite() else middle, middle).distance_to(mouth))
		was = middle
	suite._check("the %s's round is in the support hand on every frame it shows (%d frames, %.3f m off)" % [id, frames, loose], frames > 10 and loose <= IN_HAND)
	suite._check("the %s's round reaches its mouth (%.3f m)" % [id, nearest], nearest <= AT_MOUTH)
	suite._check("the %s stays in the trigger hand while it reloads (%.3f m)" % [id, sink], sink > 0.0 and sink <= SINK_MAX)
	held.on_reloading(false)
	for _i in 30:
		held.advance(1.0 / 60.0)
	if id == &"launcher":
		suite._check("a watched launcher shows its new rocket once the reload pushed it in", held._seated != null and held._seated.visible)
	suite._check("the %s's round is gone after the reload" % id, held._round == null or not held._round.visible)
	person.queue_free()


## A watched launcher has the warhead out of its muzzle until it fires; the rest of the rocket is not drawn, because its fins are
## wider than the tube.
func _seated(held: AwWorldModel) -> void:
	var round_in: Node3D = held._seated
	if round_in == null:
		suite._check("a watched launcher is drawn with its rocket in", false)
		suite._check("a shot empties a watched launcher", false)
		return
	var forward: Vector3 = held.muzzle_direction()
	var mouth: Vector3 = held.muzzle_transform().origin  # round_mouth() has no style before the first reload
	var out := 0.0
	var side := 0.0
	var behind := 0.0
	var clear := true
	var to_gun: float = held._weapon.global_basis.get_scale().x
	for node in round_in.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		for surface in part.mesh.get_surface_count():
			var material := part.get_active_material(surface) as BaseMaterial3D
			clear = clear and material != null and material.metallic <= 0.301 and material.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED
			for point: Vector3 in part.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
				var off := (part.global_transform * point - mouth) / to_gun
				var along := off.dot(forward)
				out = maxf(out, along)
				behind = maxf(behind, -along)
				if along < -0.002:
					side = maxf(side, (off - forward * along).length())
	suite._check("a watched launcher shows a matte warhead %.3f m out of its muzzle, and what is in the tube (%.3f m back) stays inside it (%.3f m from the bore)" % [out, behind, side],
		round_in.visible and clear and out > 0.15 and out < 0.25 and behind < 0.05 and side < 0.031)
	held.on_fired(Vector2(0.5, 0.1), AwWeaponNet.KIND_SHOT, false)
	suite._check("a shot empties a watched launcher", not round_in.visible)
