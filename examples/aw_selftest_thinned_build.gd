extends RefCounted

## Thinned-build section: a gun whose model was left for a later frame ([member AwWorldModel.equip_budget_usec]) still
## gets it while a game has it stopped with `set_ticking(false)`, then stops again; else a far body has empty hands.

const Person := preload("aw_selftest_world_mag.gd").Person
## Longest wait for a build; it takes one frame.
const WAIT_MSEC := 2000

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._begin("a thinned body's deferred gun is built")
	var was := AwWorldModel.central_tick
	var budget := AwWorldModel.equip_budget_usec
	var spares := AwModelSpares.enabled
	AwModelSpares.clear()
	AwModelSpares.enabled = false  # a waiting spare would skip the budget
	AwWorldModel.equip_budget_usec = 1
	AwWorldModel.central_tick = false
	await _builds(true, "on its own _process")
	AwWorldModel.central_tick = true
	await _builds(false, "on the ticker")
	AwWorldModel.central_tick = was
	AwWorldModel.equip_budget_usec = budget
	AwModelSpares.enabled = spares
	suite._end()


func _builds(own: bool, how: String) -> void:
	var person := Person.new()
	suite.add_child(person)
	var held := AwWorldModel.new()
	held._own_tick = own
	person.add_child(held)

	_defer(held, &"rifle")
	held.set_ticking(false)
	await _wait(held)
	suite._check("%s, stopped with its build waiting, it builds and stops again" % how, _done(held))

	await _frames(3)
	_defer(held, &"shotgun")
	await _wait(held)
	suite._check("%s, equipped while stopped past the budget, it builds and stops again" % how, _done(held))

	await _frames(3)
	person.visible = false
	_defer(held, &"rifle")
	await _frames(3)
	var waited := held._weapon == null and not held.is_ticking()
	person.visible = true
	await _wait(held)
	suite._check("%s, equipped hidden it waits (%s) and builds once shown" % [how, waited], waited and _done(held))

	await _frames(3)
	person.remove_child(held)
	_defer(held, &"shotgun")
	person.add_child(held)
	await _wait(held)
	suite._check("%s, equipped outside the tree, it builds once back in" % how, _done(held))
	person.queue_free()
	await suite.get_tree().process_frame


## Equips [param id] with this frame's budget already spent, so the model is left for a later one.
func _defer(held: AwWorldModel, id: StringName) -> void:
	AwWorldModel._budget_frame = Engine.get_process_frames()
	AwWorldModel._budget_spent = 10
	held.equip(suite._dressed(id))


func _done(held: AwWorldModel) -> bool:
	return held._weapon != null and not held._deferred and not held.is_ticking()


func _wait(held: AwWorldModel) -> void:
	var until := Time.get_ticks_msec() + WAIT_MSEC
	while (held._weapon == null or held.is_ticking()) and Time.get_ticks_msec() < until:
		await suite.get_tree().process_frame


func _frames(count: int) -> void:
	for _i in count:
		await suite.get_tree().process_frame
