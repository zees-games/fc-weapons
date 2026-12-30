extends RefCounted

## The suite's central tick section: held guns on the one ticker animate, rest, stop and start through `set_ticking`, and
## finish a reload they are told of while stopped. Reports through the suite's `_begin`, `_check` and `_end`.

const FRAMES := 90

var suite: Node


class Holder extends Node3D:
	func swing(_which: StringName) -> void:
		pass

	func set_hold(_kind: int) -> void:
		pass

	var grip := Vector3.INF

	func set_support_grip(at: Vector3) -> void:
		grip = at


class Carry extends RefCounted:
	var reloading := false
	var switching := false
	var wall_pull := 0.0

	func fired(_kick: Variant = null) -> void:
		pass

	func set_class(_value: Variant) -> void:
		pass


## A person with a carry, a support hand and the sprint signal.
class Runner extends Holder:
	signal sprint_shown_changed(shown: bool)
	var carry := Carry.new()
	var sprint_blend := 0.0:
		set(v):
			var was := sprint_blend > 0.0
			sprint_blend = v
			if was != (v > 0.0):
				sprint_shown_changed.emit(v > 0.0)


func _init(host: Node) -> void:
	suite = host


func _held(person: Holder = Holder.new(), id := &"rifle", held := AwWorldModel.new()) -> Array:
	suite.add_child(person)
	person.add_child(held)
	held.equip(suite._dressed(id))
	return [person, held]


func _tell(held: AwWorldModel, frame: int) -> void:
	match frame:
		5, 75:
			held.on_fired(Vector2(0.9, 0.2))
		20:
			held.on_reloading(true)
		50:
			held.on_reloading(false)
		60:
			held.swing()


func run() -> void:
	suite._begin("a held gun runs on the one ticker")
	var pair := _held()
	var gun: AwWorldModel = pair[1]
	var moved := 0
	var rest: Transform3D = gun._holder.transform
	for frame in range(FRAMES):
		_tell(gun, frame)
		await suite.get_tree().process_frame
		moved += int(gun._holder.transform != rest)
	suite._check("shots, a reload and a swing move it (%d of %d frames off rest)" % [moved, FRAMES], moved > 20)
	var ticks := AwWorldModel.world_ticks()
	suite._check("the ticker holds the gun and its own _process is off",
		ticks != null and ticks.count() == 1 and gun._central and not gun.is_processing())

	gun.set_ticking(false)
	var frozen: Transform3D = gun._holder.transform
	gun.on_fired(Vector2(0.9, 0.2))
	await _frames(5)
	suite._check("set_ticking(false) stops it", not gun.is_ticking() and gun._holder.transform == frozen)
	gun.set_ticking(true)
	await _frames(5)
	suite._check("set_ticking(true) starts it again", gun.is_ticking() and gun._holder.transform != frozen)
	suite._check("and it is on the list once (count %d)" % ticks.count(), ticks.count() == 1)
	await _stopped_grip()
	pair[0].queue_free()
	suite._end()
	await _run_stopped_reload()
	await _run_stopped_awake()
	await _run_rests_awake()
	await _run_wall()
	await _run_idle()
	await preload("aw_selftest_thinned_reload.gd").new(suite).run()
	await preload("aw_selftest_thinned_build.gd").new(suite).run()

## A stopped gun told of a reload runs its frame until it is back at the carry, and runs none before that.
func _run_stopped_reload() -> void:
	suite._begin("a stopped gun still runs its reload")
	var pair := _held()
	var gun: AwWorldModel = pair[1]
	for id: StringName in [&"launcher", &"quad_launcher", &"rifle"]:
		gun.set_ticking(true)
		gun.equip(suite._dressed(id))
		await _frames(5)
		gun.set_ticking(false)
		await _frames(3)
		var idle := not gun.is_ticking()
		gun.on_reloading(true)
		await _frames(5)
		gun._pull_awake()
		suite._check("%s: reloads while stopped, stopped until then (blend %.2f)" % [id, gun._reload_blend],
			idle and gun.is_ticking() and gun._reload_blend > 0.0)
		gun.on_reloading(false)
		await _stops(gun)
		gun._pull_awake()
		suite._check("%s: stopped again at the carry (blend %.2f)" % [id, gun._reload_blend],
			not gun.is_ticking() and gun._reload_blend == 0.0)
	pair[0].queue_free()
	suite._end()


## Waits for a stopped gun to finish what it was still running.
func _stops(gun: AwWorldModel) -> void:
	var ends := Time.get_ticks_msec() + 5000
	while gun.is_ticking() and Time.get_ticks_msec() < ends:
		await suite.get_tree().process_frame
	await _frames(3)

## The same for a launcher whose person has a carry, stopped before its reload or in the middle of it.
func _run_stopped_awake() -> void:
	suite._begin("a launcher stopped around its reload still runs it")
	for midway: bool in [false, true]:
		var pair := _held(Runner.new(), &"launcher")
		var gun: AwWorldModel = pair[1]
		var way := "stopped %s it" % ("during" if midway else "before")
		await _frames(5)
		gun.on_fired(Vector2(0.9, 0.2))
		await _frames(3)
		if midway:
			gun.on_reloading(true)
			await _frames(3)
		gun.set_ticking(false)
		var from := gun._reload_blend
		await _frames(3)
		if not midway:
			gun.on_reloading(true)
		await _frames(8)
		gun._pull_awake()
		suite._check("%s: it reloads (blend %.2f to %.2f)" % [way, from, gun._reload_blend], gun._reload_blend > from)
		gun.on_reloading(false)
		await _stops(gun)
		gun._pull_awake()
		suite._check("%s: stopped again at the carry (blend %.2f)" % [way, gun._reload_blend],
			not gun.is_ticking() and gun._reload_blend == 0.0)
		pair[0].queue_free()
	suite._end()

## A gun that has animated rests in its slot: stopped and started there without leaving it, and a reload told of while it is
## stopped still runs.
func _run_rests_awake() -> void:
	suite._begin("a gun at rest keeps its slot")
	var pair := _held(Runner.new())
	var person: Runner = pair[0]
	var gun: AwWorldModel = pair[1]
	await _frames(3)
	gun.swing()
	var ends := Time.get_ticks_msec() + 5000
	while Time.get_ticks_msec() < ends and not (gun.action_fraction() >= 1.0 and gun._nothing_moves()):
		await suite.get_tree().process_frame
	await _frames(3)
	var slot := gun._awake_slot
	suite._check("after a swing it rests where it animated (slot %d)" % slot, gun._awake_by != null and slot >= 0)
	gun.set_ticking(false)
	var grip := person.grip
	person.position.x += 1.0
	await _frames(3)
	suite._check("stopped there it keeps its slot and sends nothing", gun._awake_slot == slot and person.grip == grip)
	gun.set_ticking(true)
	await _frames(3)
	suite._check("started again it follows the hand", gun._awake_slot == slot and person.grip != grip)
	gun.set_ticking(false)
	gun.on_reloading(true)
	await _frames(5)
	gun._pull_awake()
	suite._check("a reload told of while stopped there runs (blend %.2f)" % gun._reload_blend, gun._reload_blend > 0.0)
	gun.on_reloading(false)
	await _stops(gun)
	gun.set_ticking(true)
	await _frames(5)
	gun._pull_awake()
	suite._check("and leaves it at rest", gun._awake_by != null and gun._reload_blend == 0.0)
	person.queue_free()
	suite._end()

## A person walked up to a wall and away: the gun is pulled in near it and let out again.
func _run_wall() -> void:
	suite._begin("a held gun is pulled in at a wall")
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(8.0, 8.0, 0.2)
	shape.shape = box
	wall.add_child(shape)
	suite.add_child(wall)
	wall.global_position = Vector3(300.0, 0.0, -2.0)
	var person: Runner = _held(Runner.new())[0]
	person.position = Vector3(300.0, 0.0, 0.0)
	await _frames(3)
	var pulled := 0.0
	for frame in range(240):
		var near := clampf(minf(frame - 40, 200 - frame) / 50.0, 0.0, 1.0)
		person.position = Vector3(300.0, 0.0, -1.5 * near)
		await _frames(2)
		pulled = maxf(pulled, person.carry.wall_pull)
	suite._check("near the wall it is pulled in (%.3f m)" % pulled, pulled > 0.05)
	person.position = Vector3(300.0, 0.0, 50.0)
	var ends := Time.get_ticks_msec() + 3000
	while person.carry.wall_pull > 0.001 and Time.get_ticks_msec() < ends:
		await suite.get_tree().process_frame
	suite._check("away from it, let out again (%.3f m)" % person.carry.wall_pull, person.carry.wall_pull <= 0.001)
	person.queue_free()
	wall.queue_free()
	suite._end()

## A dropped weapon (nobody's hand, no wall response) runs no frame while it lies there, yet moves when it is fired and
## reloaded, taken out of the tree and put back.
func _run_idle() -> void:
	suite._begin("a dropped gun runs no frame until something changes")
	var gun := AwWorldModel.new()
	gun.wall_response = false
	suite.add_child(gun)
	gun.equip(suite._dressed(&"rifle"))
	var moved := 0
	var rest: Transform3D = gun._holder.transform
	for frame in range(FRAMES):
		_tell(gun, frame)
		await suite.get_tree().process_frame
		moved += int(gun._holder.transform != rest)
	suite._check("shots, a reload and a swing move it (%d of %d frames off rest)" % [moved, FRAMES], moved > 20)
	var ends := Time.get_ticks_msec() + 5000
	while gun._idle_by == null and Time.get_ticks_msec() < ends:
		await suite.get_tree().process_frame
	var ticks := AwWorldModel.world_ticks()
	var stamp := gun._ticked_frame
	await _frames(5)
	suite._check("lying still it runs no frame and is counted (%d idle)" % ticks.idle(),
		gun._idle_by != null and gun._ticked_frame == stamp and ticks.idle() >= 1 and not gun in ticks._models)
	suite.remove_child(gun)
	await _frames(3)
	var pooled: bool = gun._idle_by != null and not gun in ticks._models
	suite.add_child(gun)
	await _frames(3)
	suite._check("pooled outside the tree it is off the list, and back in it ran a frame", pooled and gun._ticked_frame > stamp)
	gun.set_ticking(false)
	gun.on_fired(Vector2(0.9, 0.2))
	var held: Transform3D = gun._holder.transform
	await _frames(3)
	var stopped: bool = not gun.is_ticking() and gun._holder.transform == held
	gun.set_ticking(true)
	await _frames(2)
	suite._check("set_ticking stops and starts an idle gun", stopped and gun._holder.transform != held)
	gun.queue_free()
	suite._end()

func _frames(count: int) -> void:
	for _i in range(count):
		await suite.get_tree().process_frame


## A gun hidden when its frame is stopped (a far body thinned while a switch hid the gun) lets go of the support hand; shown
## again, or given another gun, it hands the foregrip over although no frame of its own runs.
func _stopped_grip() -> void:
	var pair := _held()
	var person: Holder = pair[0]
	var held: AwWorldModel = pair[1]
	held.visible = false
	await suite.get_tree().process_frame
	await suite.get_tree().process_frame
	var hidden := person.grip
	held.set_ticking(false)
	held.visible = true
	suite._check("a stopped gun shown again hands its foregrip over (hidden %s, shown %s)" % [hidden, person.grip],
		not hidden.is_finite() and person.grip.is_finite())
	person.grip = Vector3.INF
	held.equip(suite._dressed(&"quad_launcher"))
	suite._check("a stopped gun hands over the foregrip of the next gun put in the hand (%s)" % person.grip, person.grip.is_finite())
	person.queue_free()
