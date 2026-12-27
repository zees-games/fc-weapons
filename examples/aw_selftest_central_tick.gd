extends RefCounted

## The suite's central tick section: two held guns told the same things on the same frames, one on its own `_process` and
## one on the ticker, hold the same transform every frame, stop and start through `set_ticking`, and the ticker hands its
## gun back when the switch goes off. Reports through the suite's `_begin`, `_check` and `_end`.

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


## A person whose gun may settle: a carry, a support hand and the sprint signal.
class Runner extends Holder:
	signal sprint_shown_changed(shown: bool)
	var carry := Carry.new()
	var sprint_blend := 0.0:
		set(v):
			var was := sprint_blend > 0.0
			sprint_blend = v
			if was != (v > 0.0):
				sprint_shown_changed.emit(v > 0.0)


## A game's own model: its probe has to run whatever the library offers.
class OwnProbe extends AwWorldModel:
	var probes := 0

	func _probe_wall() -> float:
		probes += 1
		return super()


func _init(host: Node) -> void:
	suite = host


func _held(own: bool, person: Holder = Holder.new(), id := &"rifle", held := AwWorldModel.new()) -> Array:
	suite.add_child(person)
	held._own_tick = own
	person.add_child(held)
	held.equip(suite._dressed(id))
	return [person, held]


func _tell(guns: Array, frame: int) -> void:
	for held: AwWorldModel in guns:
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
	suite._begin("held guns on one ticker match their own _process")
	var was := AwWorldModel.central_tick
	var was_native := AwWorldModel.native_hold
	var batched := ClassDB.class_exists(&"GSSimWorldHoldBatch")
	AwWorldModel.central_tick = true
	AwWorldModel.native_hold = true
	var own_pair := _held(true)
	var central_pair := _held(false)
	var own: AwWorldModel = own_pair[1]
	var central: AwWorldModel = central_pair[1]
	var guns := [own, central]
	var differ := -1
	var moved := 0
	var rest: Transform3D = own._holder.transform
	for frame in range(FRAMES):
		_tell(guns, frame)
		await suite.get_tree().process_frame
		if differ < 0 and own._holder.transform != central._holder.transform:
			differ = frame
		if own._holder.transform != rest:
			moved += 1
	suite._check("both guns hold the same transform on all %d frames (first differs at %d; %d frames off rest)" % [FRAMES, differ, moved],
		differ < 0 and moved > 20)
	var ticks := AwWorldModel.world_ticks()
	suite._check("the ticker holds the central gun and its own _process is off",
		ticks != null and ticks.count() == 1 and central._central and not central.is_processing())
	suite._check("the other gun still ticks itself", own.is_processing() and not own._central and own.is_ticking())
	suite._check("the ticker poses the central gun in its native batch exactly when the library is loaded (library %s, slot %d)"
		% [batched, central._batch_slot], (central._batch_slot >= 0) == batched and own._batch_slot < 0)

	for held: AwWorldModel in guns:
		held.set_ticking(false)
	var frozen: Transform3D = central._holder.transform
	for held: AwWorldModel in guns:
		held.on_fired(Vector2(0.9, 0.2))
	for _i in range(5):
		await suite.get_tree().process_frame
	suite._check("set_ticking(false) stops both, ticker or not",
		not own.is_ticking() and not central.is_ticking() and central._holder.transform == frozen and own._holder.transform == frozen)
	suite._check("a stopped gun is off the ticker's list (count %d)" % ticks.count(), ticks.count() == 0 and central._parked)
	for held: AwWorldModel in guns:
		held.set_ticking(true)
	for _i in range(5):
		await suite.get_tree().process_frame
	suite._check("set_ticking(true) starts both again, still the same",
		central._holder.transform != frozen and central._holder.transform == own._holder.transform)
	suite._check("set_ticking(true) puts it back on the list once (count %d)" % ticks.count(), ticks.count() == 1 and not central._parked)

	# The native hold keeps a gun on the ticker by itself when the batch is there; off, the switch hands it back.
	AwWorldModel.native_hold = false
	AwWorldModel.central_tick = false
	await suite.get_tree().process_frame
	await suite.get_tree().process_frame
	suite._check("the switch off hands the gun back its own _process",
		central.is_processing() and not central._central and ticks.count() == 0)
	AwWorldModel.native_hold = true
	await suite.get_tree().process_frame
	await suite.get_tree().process_frame
	suite._check("with central_tick off, the native hold takes the gun to the ticker exactly when the batch is loaded (library %s)" % batched,
		central._central == batched and ticks.count() == int(batched) and central.is_processing() != batched)
	AwWorldModel.central_tick = was
	AwWorldModel.native_hold = was_native
	await _stopped_grip()
	own_pair[0].queue_free()
	central_pair[0].queue_free()
	suite._end()
	await _run_stopped_reload()
	await _run_stopped_awake()
	await _run_settled()
	await _run_awake(&"rifle")
	await _run_awake(&"quad_launcher")
	await _run_wall()
	await _run_idle()
	await preload("aw_selftest_thinned_reload.gd").new(suite).run()
	await preload("aw_selftest_thinned_build.gd").new(suite).run()


## A stopped gun told of a reload runs its frame until it is back at the carry, and runs none before that.
func _run_stopped_reload() -> void:
	suite._begin("a stopped gun still runs its reload")
	var was := AwWorldModel.central_tick
	AwWorldModel.central_tick = true  # the ticker pass is on the ticker with or without the library
	for own: bool in [true, false]:
		var pair := _held(own)
		var gun: AwWorldModel = pair[1]
		var way := "own _process" if own else "ticker"
		for id: StringName in [&"launcher", &"quad_launcher", &"rifle"]:
			gun.set_ticking(true)
			gun.equip(suite._dressed(id))
			await _frames(5)
			gun.set_ticking(false)
			await _frames(3)
			var idle := not gun.is_ticking()
			gun.on_reloading(true)
			await _frames(5)
			suite._check("%s, %s: reloads while stopped, stopped until then (blend %.2f)" % [way, id, gun._reload_blend],
				idle and gun.is_ticking() and gun._reload_blend > 0.0)
			gun.on_reloading(false)
			var ends := Time.get_ticks_msec() + 2000
			while gun.is_ticking() and Time.get_ticks_msec() < ends:
				await suite.get_tree().process_frame
			await _frames(3)
			suite._check("%s, %s: stopped again at the carry (blend %.2f)" % [way, id, gun._reload_blend],
				not gun.is_ticking() and gun._reload_blend == 0.0 and (own or gun._parked))
		pair[0].queue_free()
	AwWorldModel.central_tick = was
	suite._end()


## The same for a launcher the library animates when it is stopped, before its reload or in the middle of it, with the
## library's own reload dip and (the older library) without it. Only CI, which has no gs-sim, may waive the library.
func _run_stopped_awake() -> void:
	suite._begin("a launcher stopped in the native loop still runs its reload")
	var library := ClassDB.class_exists(&"GSSimWorldAwake")
	var dips := library and ClassDB.class_has_method(&"GSSimWorldAwake", &"set_reload_dip")
	var was := [AwWorldModel.central_tick, AwWorldModel.native_settle, AwWorldModel.native_awake,
		AwWorldModel._awake_known, AwWorldModel._awake_dips]
	AwWorldModel.central_tick = true
	AwWorldModel.native_settle = false
	AwWorldModel.native_awake = true
	for dip: bool in [true, false]:
		for midway: bool in [false, true]:
			var pair := _held(false, Runner.new(), &"launcher")
			var gun: AwWorldModel = pair[1]
			AwWorldModel._awake_known = int(library)
			AwWorldModel._awake_dips = dip and dips
			var way := "%s, stopped %s it" % ["native dip %s" % dips if dip else "no native dip", "during" if midway else "before"]
			await _frames(5)
			gun.on_fired(Vector2(0.9, 0.2))
			await _frames(3)
			var taken := gun._awake_by != null
			if midway:
				gun.on_reloading(true)
				await _frames(3)
				taken = taken and (gun._awake_by != null) == AwWorldModel._awake_dips
			gun.set_ticking(false)
			var from := gun._reload_blend
			await _frames(3)
			if not midway:
				gun.on_reloading(true)
			await _frames(8)
			suite._check("%s: it reloads (in the loop %s, blend %.2f to %.2f)" % [way, taken, from, gun._reload_blend],
				(taken or (not library and OS.has_environment("CI"))) and gun._awake_by == null and gun._reload_blend > from)
			gun.on_reloading(false)
			var ends := Time.get_ticks_msec() + 2000
			while gun.is_ticking() and Time.get_ticks_msec() < ends:
				await suite.get_tree().process_frame
			await _frames(3)
			suite._check("%s: stopped again at the carry (blend %.2f)" % [way, gun._reload_blend],
				gun._parked and gun._reload_blend == 0.0)
			pair[0].queue_free()
	AwWorldModel.central_tick = was[0]
	AwWorldModel.native_settle = was[1]
	AwWorldModel.native_awake = was[2]
	AwWorldModel._awake_known = was[3]
	AwWorldModel._awake_dips = was[4]
	suite._end()


## A gun at rest in `GSSimWorldSettled` against one on its own `_process`: told the same things, the same holder and the
## same support hand on every frame.
func _run_settled() -> void:
	suite._begin("a held gun at rest in the native loop matches its own _process")
	var library := ClassDB.class_exists(&"GSSimWorldSettled")
	var own_pair := _held(true, Runner.new())
	var rest_pair := _held(false, Runner.new())
	var people: Array[Runner] = [own_pair[0], rest_pair[0]]
	var own: AwWorldModel = own_pair[1]
	var gun: AwWorldModel = rest_pair[1]
	var differ := -1
	var rested := 0
	var woke := {}
	for frame in range(160):
		for person in people:
			person.position = Vector3(0.01 * frame, 0.0, 0.0)
			person.sprint_blend = 0.5 if frame >= 40 and frame < 50 else 0.0
		for held: AwWorldModel in [own, gun]:
			match frame:
				60:
					held.swing()
				90:
					held.on_reloading(true)
				110:
					held.on_reloading(false)
				130:
					held.visible = false
				135:
					held.visible = true
		await suite.get_tree().process_frame
		await suite.get_tree().process_frame
		if differ < 0 and (own._holder.transform != gun._holder.transform or people[0].grip != people[1].grip):
			differ = frame
		if gun._settled_by != null:
			rested += 1
		elif frame in [42, 62, 92, 132]:
			woke[frame] = true
	suite._check("the holder and the support hand agree on all frames (first differs at %d)" % differ, differ < 0)
	suite._check("the gun rests in the native loop exactly when the library is loaded (library %s, %d frames, woke %s)" % [library, rested, woke.keys()],
		(rested > 40 and woke.size() == 4) if library else rested == 0)
	var ticks := AwWorldModel.world_ticks()
	if library:
		suite._check("it is at rest and counted (%d resting)" % ticks.resting(), ticks.resting() == 1 and ticks.count() == 1)
		gun.set_ticking(false)
		var grip := people[1].grip
		people[1].position.x += 1.0
		await suite.get_tree().process_frame
		await suite.get_tree().process_frame
		suite._check("set_ticking(false) stops a gun at rest", people[1].grip == grip and ticks.count() == 0)
		gun.set_ticking(true)
		await _run_rests_awake(gun, people[1])
		var was := AwWorldModel.native_settle
		AwWorldModel.native_settle = false
		await suite.get_tree().process_frame
		await suite.get_tree().process_frame
		suite._check("the switch off gives the gun its frame back", ticks.resting() == 0 and gun._settled_by == null and people[1].grip != grip)
		AwWorldModel.native_settle = was
	for person in people:
		person.queue_free()
	suite._end()


## A gun that has animated rests in the animating loop's slot: stopped and started there without leaving it, and a
## reload told of while it is stopped still runs. Leaves [param gun] at rest in the settled loop.
func _run_rests_awake(gun: AwWorldModel, person: Runner) -> void:
	if not ClassDB.class_exists(&"GSSimWorldAwake"):
		return
	gun.swing()
	var ends := Time.get_ticks_msec() + 5000
	while Time.get_ticks_msec() < ends and not (gun._awake_by != null and gun.action_fraction() >= 1.0 and gun._nothing_moves()):
		await suite.get_tree().process_frame
	await _frames(3)
	var slot := gun._awake_slot
	suite._check("after a swing it rests where it animated (slot %d)" % slot, gun._awake_by != null and gun._settled_by == null)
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
	suite._check("a reload told of while stopped there runs (blend %.2f)" % gun._reload_blend, gun._reload_blend > 0.0)
	gun.on_reloading(false)
	ends = Time.get_ticks_msec() + 5000
	while gun.is_ticking() and Time.get_ticks_msec() < ends:
		await suite.get_tree().process_frame
	gun.set_ticking(true)
	await _frames(5)
	suite._check("and leaves it at rest", gun._settled_by != null and gun._reload_blend == 0.0)


## Where [param held]'s carried round is drawn, or nowhere while it shows none.
func _round_at(held: AwWorldModel) -> Transform3D:
	var part := held._round
	return part.transform if part != null and is_instance_valid(part) and part.visible else Transform3D.IDENTITY


## A gun animating in `GSSimWorldAwake` against one on its own `_process`: fired, swung, reloading and sprinting, the
## same holder, support hand and carried round on every frame. A launcher reloads there from gs-sim API 36 on. Only CI,
## which has no gs-sim, may waive the library.
func _run_awake(id: StringName) -> void:
	suite._begin("a held %s animating in the native loop matches its own _process" % id)
	var library := ClassDB.class_exists(&"GSSimWorldAwake")
	var was := [AwWorldModel.central_tick, AwWorldModel.native_settle, AwWorldModel.native_awake]
	AwWorldModel.central_tick = true
	AwWorldModel.native_settle = false
	AwWorldModel.native_awake = true
	var own_pair := _held(true, Runner.new(), id)
	var awake_pair := _held(false, Runner.new(), id)
	var people: Array[Runner] = [own_pair[0], awake_pair[0]]
	var own: AwWorldModel = own_pair[1]
	var gun: AwWorldModel = awake_pair[1]
	var differ := -1
	var awake := 0
	var reloads := 0
	for frame in range(160):
		for person in people:
			person.position = Vector3(0.01 * frame, 0.0, 0.0)
			person.sprint_blend = 0.5 if frame >= 40 and frame < 50 else 0.0
		_tell([own, gun], frame)
		await suite.get_tree().process_frame
		await suite.get_tree().process_frame
		if differ < 0 and (own._holder.transform != gun._holder.transform or people[0].grip != people[1].grip
				or _round_at(own) != _round_at(gun)):
			differ = frame
		if gun._awake_by != null:
			awake += 1
			reloads += int(gun._reloading)
	suite._check("the holder, the support hand and the round agree on all frames (first differs at %d)" % differ, differ < 0)
	suite._check("the gun animates in gs-sim's loop (library %s, %d frames)" % [library, awake],
		(library and awake > 20) or (not library and OS.has_environment("CI")))
	var knows: bool = library and (not gun._carries_round() or ClassDB.class_has_method(&"GSSimWorldAwake", &"set_reload_dip"))
	suite._check("its reload runs there exactly when the library knows its dip (%s, %d frames)" % [knows, reloads],
		reloads > 20 if knows else reloads == 0)
	AwWorldModel.central_tick = was[0]
	AwWorldModel.native_settle = was[1]
	AwWorldModel.native_awake = was[2]
	for person in people:
		person.queue_free()
	suite._end()


## A gun walked into a wall and back: the library's own probe pulls the carry exactly as the script's does, and a model
## that overrides the probe keeps it.
func _run_wall() -> void:
	suite._begin("a held gun's wall probe in the library matches the script's")
	var native := ClassDB.class_has_method(&"GSSimWorldSettled", &"set_wall_probe") \
			and ClassDB.class_has_method(&"GSSimWorldAwake", &"set_wall_probe")
	var was := AwWorldModel.central_tick
	AwWorldModel.central_tick = true
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(8.0, 8.0, 0.2)
	shape.shape = box
	wall.add_child(shape)
	suite.add_child(wall)
	wall.global_position = Vector3(300.0, 0.0, -2.0)
	var scripted := OwnProbe.new()
	var pairs := [_held(false, Runner.new(), &"rifle", scripted), _held(false, Runner.new())]
	var gun: AwWorldModel = pairs[1][1]
	var differ := -1
	var pulled := 0.0
	var taken := 0
	await _frames(3)
	for frame in range(240):
		var near := clampf(minf(frame - 40, 200 - frame) / 50.0, 0.0, 1.0)
		for pair: Array in pairs:
			(pair[0] as Runner).position = Vector3(300.0, 0.0, -1.5 * near)
		await suite.get_tree().process_frame
		await suite.get_tree().process_frame
		var pulls: Array[float] = [pairs[0][0].carry.wall_pull, pairs[1][0].carry.wall_pull]
		if differ < 0 and pulls[0] != pulls[1]:
			differ = frame
		pulled = maxf(pulled, pulls[1])
		taken += int((gun._settled_by != null or gun._awake_by != null) and gun._wall_still == INF)
	suite._check("the pull is the same on all frames (first differs at %d, most %.3f m)" % [differ, pulled], differ < 0 and pulled > 0.05)
	suite._check("the library probes exactly when it can (%s, %d frames)" % [native, taken], taken > 100 if native else taken == 0)
	suite._check("a model's own probe still runs (%d times)" % scripted.probes, scripted.probes > 10)
	AwWorldModel.central_tick = was
	for pair: Array in pairs:
		pair[0].queue_free()
	wall.queue_free()
	suite._end()


## A dropped weapon (nobody's hand, no wall response) runs no frame while it lies there, yet matches one on its own
## `_process` when it is fired and reloaded, taken out of the tree and put back; the switch off hands it back.
func _run_idle() -> void:
	suite._begin("a dropped gun runs no frame until something changes")
	var was := [AwWorldModel.central_tick, AwWorldModel.native_settle]
	AwWorldModel.central_tick = true
	AwWorldModel.native_settle = true
	var guns: Array[AwWorldModel] = []
	for own: bool in [true, false]:
		var made := AwWorldModel.new()
		made._own_tick = own
		made.wall_response = false
		suite.add_child(made)
		made.equip(suite._dressed(&"rifle"))
		guns.append(made)
	var gun := guns[1]
	var differ := -1
	var idle := 0
	var moved := 0
	var rest: Transform3D = gun._holder.transform
	for frame in range(FRAMES):
		_tell(guns, frame)
		await suite.get_tree().process_frame
		if differ < 0 and guns[0]._holder.transform != gun._holder.transform:
			differ = frame
		idle += int(gun._idle_by != null)
		moved += int(gun._holder.transform != rest)
	suite._check("the dropped gun and its twin agree on all frames (first differs at %d, %d frames off rest)" % [differ, moved],
		differ < 0 and moved > 20)
	await _frames(60)
	var ticks := AwWorldModel.world_ticks()
	var stamp := gun._ticked_frame
	await _frames(5)
	suite._check("lying still it runs no frame and is counted (%d of %d frames idle, %d idle)" % [idle, FRAMES, ticks.idle()],
		idle > 0 and gun._idle_by != null and gun._ticked_frame == stamp and ticks.idle() >= 1 and not gun in ticks._models)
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
	var stopped: bool = gun._parked and gun._holder.transform == held
	gun.set_ticking(true)
	await _frames(1)
	suite._check("set_ticking stops and starts an idle gun", stopped and gun._holder.transform != held)
	await _frames(60)
	AwWorldModel.native_settle = false
	stamp = gun._ticked_frame
	await _frames(3)
	suite._check("the switch off gives it its frame back", gun._idle_by == null and gun._ticked_frame > stamp and ticks.idle() == 0)
	AwWorldModel.central_tick = was[0]
	AwWorldModel.native_settle = was[1]
	for made in guns:
		made.queue_free()
	suite._end()


func _frames(count: int) -> void:
	for _i in range(count):
		await suite.get_tree().process_frame


## A gun hidden when its frame is stopped (a far body thinned while a switch hid the gun) lets go of the support hand; shown
## again, or given another gun, it hands the foregrip over although no frame of its own runs.
func _stopped_grip() -> void:
	var pair := _held(true)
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
