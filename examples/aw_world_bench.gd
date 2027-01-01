extends Node

## Where a held gun's frame goes: [constant GUNS] world models on stand-in people (carry, sprint blend, support grip),
## stepped [constant FRAMES] fixed frames with shots, swings, reloads and sprints, as one ticker frame and gun by gun.
## Prints one line for each (microseconds per gun per frame) and quits. A profiling tool, not a check.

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
		person.add_child(held)
		held.equip(_dressed(IDS[i % IDS.size()]))
		held.set_process(false)
		_guns.append(held)
		_people.append(person)
	await get_tree().process_frame
	await get_tree().physics_frame
	print("aw_world_bench: guns=%d frames=%d carry=%s native=%s" % [GUNS, FRAMES, carry, ClassDB.class_exists(&"GSSimWorldAwake")])
	var ticks: Node = WorldTicks.new()
	add_child(ticks)
	ticks.set_process(false)
	var parts := {
		"ticker_frame": func() -> void: ticks.advance_all(_guns, STEP),
		"advance_each": func() -> void:
			for held in _guns:
				held.advance(STEP),
	}
	for part: String in parts:
		print("aw_world_bench: %-14s %7.2f us/gun/frame" % [part, float(_run(parts[part])) / float(GUNS * FRAMES)])
	for held in _guns:
		held.free()
	_guns.clear()
	ticks.free()
	await _run_dropped()
	get_tree().quit(0)


## The ticker's own frame over [constant GUNS] dropped guns (nobody's hand, no wall response).
func _run_dropped() -> void:
	for i in GUNS:
		var gun := AwWorldModel.new()
		gun.wall_response = false
		add_child(gun)
		gun.equip(_dressed(IDS[i % IDS.size()]))
		_guns.append(gun)
	for _frame in 60:
		await get_tree().process_frame
	var ticks := AwWorldModel.world_ticks()
	ticks.set_process(false)
	var spent := 0
	for _frame in FRAMES:
		await get_tree().process_frame
		var t := Time.get_ticks_usec()
		ticks.notification(Node.NOTIFICATION_PROCESS)
		spent += Time.get_ticks_usec() - t
	ticks.set_process(true)
	print("aw_world_bench: dropped        %7.2f us/gun/frame (%d of %d idle)" % [float(spent) / float(GUNS * FRAMES), ticks.idle(), GUNS])


## Steps every gun [constant FRAMES] frames through the same events; the microseconds spent in [param frame_of] alone.
func _run(frame_of: Callable) -> int:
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
		frame_of.call()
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
