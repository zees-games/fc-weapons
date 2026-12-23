extends Node

## Where a held gun's frame goes: [constant GUNS] world models on stand-in people (carry, sprint blend, support grip),
## stepped [constant FRAMES] fixed frames with shots, swings, reloads and sprints, [method AwWorldModel.advance] and each
## part timed. Prints one line per part (microseconds per gun per frame) and quits. A profiling tool, not a check.

const GUNS := 32
const FRAMES := 600
const STEP := 1.0 / 60.0
const IDS: Array[StringName] = [&"rifle", &"pistol", &"launcher", &"knife"]
const WorldTicks := preload("res://addons/fc_weapons/view/aw_world_ticks.gd")


class Carry extends RefCounted:
	var reloading := false
	var switching := false
	var raised := false

	func fired(_kick: Variant = null) -> void:
		pass

	func set_class(_value: Variant) -> void:
		pass


class Person extends Node3D:
	var sprint_blend := 0.0
	var carry: Variant = Carry.new()
	var grip := Vector3.INF

	func swing(_which: StringName) -> void:
		pass

	func set_hold(_kind: int) -> void:
		pass

	func set_support_grip(at: Vector3) -> void:
		grip = at


var _guns: Array[AwWorldModel] = []
var _people: Array[Person] = []


func _ready() -> void:
	var carry := "--no-carry" not in OS.get_cmdline_user_args()
	for i in GUNS:
		var person := Person.new()
		if not carry:
			person.carry = null
		person.position = Vector3(float(i % 8) * 2.0, 0.0, float(i / 8) * 2.0)
		add_child(person)
		var held := AwWorldModel.new()
		held._own_tick = true
		person.add_child(held)
		held.equip(_dressed(IDS[i % IDS.size()]))
		held.set_process(false)
		_guns.append(held)
		_people.append(person)
	await get_tree().process_frame
	await get_tree().physics_frame
	# "advance_batch" is the ticker's frame with GameSpice Sim's batch: every gun's row, then one native step.
	var ticks: Node = WorldTicks.new()
	var batch_one := func(g: AwWorldModel) -> void:
		g._batch_via = ticks if ticks.batch != null else null
		g.advance(STEP)
		g._batch_via = null
	var parts := {
		"advance_batch": batch_one,
		"batch_rows": batch_one,
		"advance": func(g: AwWorldModel) -> void: g.advance(STEP),
		"advance_script": func(g: AwWorldModel) -> void: g.advance(STEP),
		"follow_person": func(g: AwWorldModel) -> void: g._follow_person(),
		"follow_batch": func(g: AwWorldModel) -> void: g._follow_person(true),
		"tell_carry": func(g: AwWorldModel) -> void: g._tell_carry(),
		"person": func(g: AwWorldModel) -> void: g._person(),
		"advance_wall": func(g: AwWorldModel) -> void: g._advance_wall(STEP),
		"inspect_turn": func(g: AwWorldModel) -> void: g._inspect_turn(STEP, false),
		"rest": func(g: AwWorldModel) -> void: g._rest(),
		"sprint_carry": func(g: AwWorldModel) -> void: g._sprint_carry(),
		"move_magazine": func(g: AwWorldModel) -> void: g._move_magazine(),
		"empty_call": func(_g: AwWorldModel) -> void: pass,
	}
	print("aw_world_bench: guns=%d frames=%d carry=%s native_hold=%s batch=%s" % [GUNS, FRAMES, carry, ClassDB.class_exists(&"GSSimWorldHold"), ticks.batch != null])
	var was := AwWorldModel.native_hold
	for part: String in parts:
		# "advance" runs with the native hold where the library has it, "advance_script" with the switch off.
		AwWorldModel.native_hold = part != "advance_script"
		var after := Callable()
		if part == "advance_batch":
			after = Callable(ticks, &"_flush")
		elif part == "batch_rows":
			# The rows alone: dropped without the native step, so advance_batch minus this is the step and the finish.
			after = func() -> void:
				ticks._rows.clear()
				ticks._posed.clear()
		var usec := _run(parts[part], after)
		print("aw_world_bench: %-14s %7.2f us/gun/frame" % [part, float(usec) / float(GUNS * FRAMES)])
	AwWorldModel.native_hold = was
	ticks.free()
	await _run_dropped()
	get_tree().quit(0)


## The ticker's own frame over [constant GUNS] dropped guns (nobody's hand, no wall response), idle and with the switch off.
func _run_dropped() -> void:
	for held in _guns:
		held.free()
	_guns.clear()
	var was := [AwWorldModel.central_tick, AwWorldModel.native_settle]
	AwWorldModel.central_tick = true
	for i in GUNS:
		var gun := AwWorldModel.new()
		gun.wall_response = false
		add_child(gun)
		gun.equip(_dressed(IDS[i % IDS.size()]))
		_guns.append(gun)
	for idle: bool in [false, true]:
		AwWorldModel.native_settle = idle
		for _frame in 60:
			await get_tree().process_frame
		var ticks := AwWorldModel.world_ticks()
		ticks.set_process(false)
		var spent := 0
		for _frame in FRAMES:
			await get_tree().process_frame
			var t := Time.get_ticks_usec()
			ticks._process(STEP)
			spent += Time.get_ticks_usec() - t
		ticks.set_process(true)
		print("aw_world_bench: dropped, idle=%-5s %7.2f us/gun/frame (%d of %d idle)" % [idle, float(spent) / float(GUNS * FRAMES), ticks.idle(), GUNS])
	AwWorldModel.central_tick = was[0]
	AwWorldModel.native_settle = was[1]


## Steps every gun [constant FRAMES] frames through the same script of events and returns the
## microseconds spent in [param part] alone, with [param after] (if valid) once after all guns.
func _run(part: Callable, after: Callable = Callable()) -> int:
	var spent := 0
	for frame in FRAMES:
		for i in GUNS:
			var held := _guns[i]
			var person := _people[i]
			var phase := (frame + i * 17) % 240
			person.sprint_blend = clampf(float(phase - 120) / 20.0, 0.0, 1.0) if phase < 200 else 0.0
			if phase % 9 == 0 and phase < 100:
				held.on_fired(Vector2(0.9, 0.2), AwWeaponNet.KIND_SWING if i % 4 == 3 else AwWeaponNet.KIND_SHOT, false)
			if phase == 30:
				held.on_reloading(true)
			elif phase == 110:
				held.on_reloading(false)
		var t := Time.get_ticks_usec()
		for held in _guns:
			part.call(held)
		if after.is_valid():
			after.call()
		spent += Time.get_ticks_usec() - t
	return spent


func _dressed(id: StringName) -> AwWeaponVisual:
	var art: AwWeaponVisual
	match id:
		&"knife":
			art = AwWeaponArtTable.knife()
		&"pistol":
			art = AwWeaponArtTable.pistol()
		&"launcher":
			art = AwWeaponArtTable.launcher()
		_:
			art = AwWeaponArtTable.rifle()
	art.id = id
	AwArtDress.apply(art, AwWeaponArt.weapon_rows("").get(id, {}))
	return art
