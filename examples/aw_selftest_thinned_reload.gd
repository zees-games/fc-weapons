extends RefCounted

## Thinned-reload section: a game stops a far body's gun with `set_ticking(false)`; one stopped with a reload under way
## still plays it out and seats its magazine before stopping, on its own `_process` and on the ticker. Frames are real.

const Person := preload("aw_selftest_world_mag.gd").Person
const MIN_OUT := preload("aw_selftest_world_mag.gd").MIN_OUT
## Longest wait for a state, past the longest reload.
const WAIT_MSEC := 8000

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._begin("a thinned body's gun finishes its reload")
	var was := AwWorldModel.central_tick
	AwWorldModel.central_tick = false
	await _reload(true, "on its own _process")
	AwWorldModel.central_tick = true
	await _reload(false, "on the ticker")
	AwWorldModel.central_tick = was
	suite._end()


func _reload(own: bool, how: String) -> void:
	var person := Person.new()
	suite.add_child(person)
	var held := AwWorldModel.new()
	held._own_tick = own
	person.add_child(held)
	held.equip(suite._dressed(&"rifle"))
	for _i in 5:
		await suite.get_tree().process_frame
	var mag := held._weapon.find_child("magazine", true, false) as Node3D
	var seat := _at(held, mag)
	held.set_ticking(false)
	held.on_reloading(true)
	var until := Time.get_ticks_msec() + WAIT_MSEC
	while _at(held, mag).distance_to(seat) <= MIN_OUT and Time.get_ticks_msec() < until:
		await suite.get_tree().process_frame
	var out := _at(held, mag).distance_to(seat)
	suite._check("%s, stopped as the reload starts, its magazine still leaves the well (%.3f m)" % [how, out], out > MIN_OUT)
	held.set_ticking(false)
	held.on_reloading(false)
	until = Time.get_ticks_msec() + WAIT_MSEC
	while (held._mag != null or held.is_ticking()) and Time.get_ticks_msec() < until:
		await suite.get_tree().process_frame
	var off := _at(held, mag).distance_to(seat)
	suite._check("%s, the magazine is seated (%.4f m off) and the gun stopped again (ticking %s)" % [how, off, held.is_ticking()],
		held._mag == null and off < 0.002 and not held.is_ticking())
	if not own:
		held.on_reloading(true)
		held.visible = false
		var hidden := held.is_ticking()
		held.visible = true
		suite._check("a stopped gun runs its reload only while shown (hidden %s, shown %s)" % [hidden, held.is_ticking()],
			not hidden and held.is_ticking())
	person.queue_free()
	await suite.get_tree().process_frame


## The magazine's place in the holder's frame.
func _at(held: AwWorldModel, mag: Node3D) -> Vector3:
	return held._holder.global_transform.affine_inverse() * mag.global_position
