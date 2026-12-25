extends RefCounted

## A fitted magazine that replaces the gun's own (an attachment entry that `hides` the row's `mag_node`) is the one a reload
## carries, in first and in third person; the gun's own stays hidden throughout and is back when the part comes off.

const Dress := preload("res://addons/fc_weapons/view/aw_attachment_dress.gd")
const Person := preload("aw_selftest_world_mag.gd").Person
const GUN := &"rifle"
const NODE := "magazine"
const PART := &"selftest_box"
const SOURCE := &"selftest_fitted_mag"
const STEP := 1.0 / 60.0
const SECONDS := 2.0
## How far the carried magazine must get from its seat (metres).
const MIN_OUT := 0.06

var suite: Node


func _init(host: Node) -> void:
	suite = host


static func art_of(id: StringName) -> Dictionary:
	if id != PART:
		return {}
	return {"path": AwAttachmentPack.art_of(&"extended_mag").path, "hides": [StringName(NODE)]}


func run() -> void:
	suite._begin("a reload carries the fitted magazine, not the one it replaced")
	AwAttachmentArt.add_source(SOURCE, Callable(get_script(), &"art_of"))
	_first_person()
	_fitted_mid_reload()
	_third_person()
	AwAttachmentArt.remove_source(SOURCE)
	suite._end()


func _box() -> GSWeaponFitting:
	var fit := GSWeaponFitting.make(GUN)
	fit.fit(GSWeaponAttachment.MOUNT_MAGAZINE, PART)
	return fit


func _view() -> AwViewModel:
	var view := AwViewModel.new()
	view.show_arms = false
	suite.add_child(view)
	view.equip(suite._dressed(GUN))
	return view


## [param node]'s place in the gun, so the gun's own reload motion does not count as the magazine's.
func _place(view: AwViewModel, node: Node3D) -> Vector3:
	return view._weapon.global_transform.affine_inverse() * node.global_position


func _first_person() -> void:
	var view := _view()
	view.set_fitting(_box())
	for i in 3:
		view.advance(STEP)
	var own := view._weapon.find_child(NODE, true, false) as Node3D
	var part := view._dressed.get("magazine") as Node3D
	suite._check("the fitted magazine hides the gun's own", own != null and part != null and not own.visible)
	if own == null or part == null:
		view.free()
		return
	var seat := _place(view, part)
	var shown := 0
	var out := 0.0
	view.on_reload_begin(0, 30, 0.0, SECONDS)
	for i in ceili(SECONDS / STEP):
		view.on_reload(i * STEP / SECONDS)
		view.advance(STEP)
		shown += int(own.visible)
		out = maxf(out, _place(view, part).distance_to(seat))
	view.on_reload(0.0)
	view.advance(STEP)
	suite._check("the gun's own magazine stays hidden through a reload and after it (%d frames shown)" % shown, shown == 0 and not own.visible)
	suite._check("the fitted magazine leaves the well (%.3f m) and ends seated and shown (%.4f m off)" % [out, _place(view, part).distance_to(seat)],
			out > MIN_OUT and part.visible and _place(view, part).distance_to(seat) < 0.001)
	view.free()


## Fitted while the gun's own is out in the hand, and taken off again: neither is lost or left out of place.
func _fitted_mid_reload() -> void:
	var view := _view()
	view.advance(STEP)
	var own := view._weapon.find_child(NODE, true, false) as Node3D
	var seat := own.transform
	var shown := 0
	view.on_reload_begin(0, 30, 0.0, SECONDS)
	var steps := ceili(SECONDS / STEP)
	for i in steps:
		if i == steps / 4:
			view.set_fitting(_box())
		view.on_reload(i * STEP / SECONDS)
		view.advance(STEP)
		shown += int(i >= steps / 4 and own.visible)
	view.on_reload(0.0)
	view.advance(STEP)
	view.set_fitting(GSWeaponFitting.make(GUN))
	view.advance(STEP)
	suite._check("fitted mid-reload it takes over at once, and taken off the gun's own is back in its place (%d frames shown)" % shown,
			shown == 0 and own.visible and own.transform.is_equal_approx(seat))
	view.free()


func _third_person() -> void:
	var person := Person.new()
	suite.add_child(person)
	var held := AwWorldModel.new()
	held._own_tick = true
	person.add_child(held)
	held.equip(suite._dressed(GUN))
	held.set_ticking(false)
	held.set_process(false)
	held.set_fitting(_box())
	held.advance(STEP)
	var own := held._weapon.find_child(NODE, true, false) as Node3D
	var part := held._dressed.get("magazine") as Node3D
	var out := 0.0
	var shown := 0
	if part != null:
		var seat := held._weapon.global_transform.affine_inverse() * part.global_position
		held.on_reloading(true)
		for i in int(held._cycle_seconds() / STEP):
			held.advance(STEP)
			shown += int(own.visible)
			out = maxf(out, (held._weapon.global_transform.affine_inverse() * part.global_position).distance_to(seat))
	suite._check("others see the fitted magazine leave the well, not the gun's own (%.3f m, %d frames shown)" % [out, shown], out > MIN_OUT and shown == 0)
	person.queue_free()
