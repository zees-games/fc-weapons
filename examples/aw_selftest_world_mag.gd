extends RefCounted

## The suite's watcher-reload section: a gun whose model has its own magazine node (the row's `mag_node`, the rifle's
## `magazine`) has that node carried out of the well to the support hand and back in by the third-person model during a
## reload. Only a magazine carved out of a welded mesh moved there, and only once the first-person view had measured it,
## so others saw the rifle reload with its magazine seated throughout (FC judge, real_match rifle D4).

class Person extends Node3D:
	var sprint_blend := 0.0
	var grip := Vector3.INF

	func swing(_which: StringName) -> void:
		pass

	func set_hold(_kind: int) -> void:
		pass

	func set_support_grip(at: Vector3) -> void:
		grip = at

## How far the magazine must be from its seat in the middle of the reload (metres): out of the well and down.
const MIN_OUT := 0.06
## Mid-reload the magazine hangs from the support hand long axis down, not level beside the barrel (rm14 smg D3).
const MAX_TILT_DEG := 25.0

const ViewCore := preload("../addons/fc_weapons/view/aw_view_model_core.gd")
const ReloadSequence := preload("../addons/fc_weapons/view/aw_reload_sequence.gd")

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._begin("a magazine reload carries the magazine drawn on the gun")
	_own_magazines()
	suite._end()
	suite._begin("a watched reload carries the rifle's own magazine node out and back")
	var person := Person.new()
	suite.add_child(person)
	var held := AwWorldModel.new()
	held._own_tick = true
	person.add_child(held)
	held.equip(suite._dressed(&"rifle"))
	held.set_ticking(false)
	held.set_process(false)
	held.advance(1.0 / 60.0)
	var mag := held._weapon.find_child("magazine", true, false) as Node3D if held._weapon != null else null
	suite._check("the rifle model has a magazine node", mag != null)
	if mag == null:
		person.queue_free()
		suite._end()
		return
	var seat := held._holder.global_transform.affine_inverse() * mag.global_position
	held.on_reloading(true)
	var period := held._cycle_seconds()
	var out := 0.0
	var tilt := -1.0
	var steps := int(period * 60.0)
	for i in steps:
		held.advance(1.0 / 60.0)
		var at := held._holder.global_transform.affine_inverse() * mag.global_position
		out = maxf(out, at.distance_to(seat))
		tilt = maxf(tilt, held.magazine_tilt())
	suite._check("mid-reload it leaves the well (%.3f m out, over %.2f)" % [out, MIN_OUT], out > MIN_OUT)
	suite._check("mid-reload it hangs upright in the hand (%.1f deg off vertical, max %.0f)" % [tilt, MAX_TILT_DEG],
			tilt >= 0.0 and tilt <= MAX_TILT_DEG)
	held.on_reloading(false)
	for i in 30:
		held.advance(1.0 / 60.0)
	var back := held._holder.global_transform.affine_inverse() * mag.global_position
	suite._check("after the reload it is seated again (%.4f m off)" % back.distance_to(seat), back.distance_to(seat) < 0.002)
	person.queue_free()
	suite._end()


## The bullpup's model had its magazine welded in and its box marked "none", so a reload swapped a built, blue box while the
## gun's own bright magazine stayed on it (FC real match 2026-12-21). Every magazine reload has the model's own to carry.
func _own_magazines() -> void:
	var bare := ""
	var guns := 0
	for id: StringName in AwWeaponArt.WEAPONS:
		var art: AwWeaponVisual = suite._dressed(id)
		if art == null or ReloadSequence.style_of(art) != &"magazine":
			continue
		guns += 1
		if art.hide_during_reload != &"":
			var scene := load(art.model_path) as PackedScene
			var root := scene.instantiate() if scene != null else null
			if root == null or root.find_child(String(art.hide_during_reload), true, false) == null:
				bare += " %s(no %s node)" % [id, art.hide_during_reload]
			if root != null:
				root.free()
		elif not art.has_magazine() and ViewCore.MAG_BOXES.get(art.model_path.get_file(), [0]).is_empty():
			bare += " %s" % id
	suite._check("every magazine reload carries the magazine drawn on the gun (%d guns; without:%s)" % [guns, bare], guns >= 5 and bare == "")
