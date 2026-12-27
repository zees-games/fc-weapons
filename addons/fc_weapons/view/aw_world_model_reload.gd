@tool
extends "aw_world_model_round.gd"

## AwWorldModel's reload as the reloading player does it, split out for file size: the weapon's own first-person
## sequence (aw_reload_sequence.gd: magazine, belt and cover, shell by shell, break, launcher, bolt) composed once in the
## holder's space and handed to gs-sim's [code]GSSimWorldReload[/code], which plays it. Without the library the watcher
## keeps the one magazine reload of [AwWorldModel].

const ReloadSequence := preload("aw_reload_sequence.gd")
const SequenceParts := preload("aw_reload_parts.gd")
const SequenceCover := preload("aw_feed_cover.gd")
const Driver := preload("aw_world_reload.gd")

var _seq_driver: Node = null
var _seq_parts: Array[Node3D] = []
var _seq_covered := false


## The sequence of the gun in hand for one reload, composed in the holder's space; null for a gun that keeps the plain
## reload. Only the reload flag is replicated, so a watcher is shown the reload from empty (bolt, slide and cover
## worked), and one round of a reload by the round.
func _compose_reload(def: GSWeaponDef) -> ReloadSequence:
	if _art == null or _weapon == null or not _support_local.is_finite() or _carries_round() \
			or ReloadSequence.style_of(_art) == &"generic":
		return null
	var muzzle := _weapon.transform * _muzzle_local()
	var rows: Dictionary = _art.reload.get("anchors", {})
	var well: Variant = null
	if _mag != null and not rows.has("well"):
		well = _in_holder_space(_mag) * HandReach.bounds_in(_mag, _mag).get_center()
	var anchors := ReloadSequence.anchors_for(Vector3.ZERO, _support_local, muzzle, well, rows, Transform3D.IDENTITY)
	anchors[&"to_aim"] = _weapon.transform
	anchors[&"model_scale"] = _weapon.transform.basis.get_scale().x
	var seq := ReloadSequence.new()
	seq.drop_always = true
	var magazine := maxi(def.magazine, 1)
	var left := magazine - 1 if def.reload_per_round else 0
	seq.compose(_art, anchors, magazine, left)
	return seq if not seq.phases.is_empty() else null


## Starts the sequenced reload as the flag comes on; false leaves the plain one.
func _open_sequence() -> bool:
	_close_sequence()
	var def: GSWeaponDef = AwWeaponCatalogue.shared().get_def(_id) if _id != &"" else null
	if def == null or def.reload_ticks <= 0 or not is_inside_tree():
		return false
	var driver := Driver.shared(get_tree())
	if driver == null:
		return false
	var seq := _compose_reload(def)
	var twin: RefCounted = seq.native_sequence() if seq != null else null
	if twin == null:
		return false
	var parts: Array = []
	for prop: Dictionary in seq.props:
		var node: Node3D = null
		if not (_mag != null and prop.get("own", false)):
			node = SequenceParts.build(prop.part)
		if node != null:
			node.visible = false
			_holder.add_child(node)
			_seq_parts.append(node)
		parts.append(node)
	var rate := float(def.authored_tick_rate) if def.authored_tick_rate > 0 else float(AwWeaponCatalogue.TICK_RATE)
	var period := maxf(float(def.reload_ticks) / rate, 0.4)
	var person := _person()
	var core: RefCounted = driver.core
	_seq_driver = driver
	_seq_slot = int(core.call(&"open", self, _holder, person if _person_grips else null, twin, parts, seq.prop_scale,
		period, def.reload_per_round))
	if _mag != null:
		var seated := _in_holder_space(_mag)
		var centre := HandReach.bounds_in(_mag, _mag).get_center()
		core.call(&"set_own", _seq_slot, _mag, _mag_local, Transform3D(seated.basis, seated.basis * -centre))
	if person != null and _person_grips and _arm_reach(person) > 0.0:
		core.call(&"set_arm", _seq_slot, _arm_skeleton, _arm_bones[0], _arm_rest)
	_hand_over_cover(core)
	if _art.reload.has("drum"):
		var drum := _weapon.find_child(String(_art.reload.drum.node), true, false) as Node3D
		# As `AwReloadTubes.turn`: about `axis` [x, y] along the bore, or for break-open barrels `hinge` [y, z] across the gun.
		var breaks: bool = _art.reload.drum.has("hinge")
		var line: Array = _art.reload.drum.hinge if breaks else _art.reload.drum.axis
		var first := float(line[0])
		var second := float(line[1])
		if drum != null:
			core.call(&"set_drum", _seq_slot, drum, drum.transform,
				Vector3(0.0, first, second) if breaks else Vector3(first, second, 0.0),
				Vector3.RIGHT if breaks else Vector3.BACK)
	if _awake_by != null:
		_awake_by.awake.call(&"set_reload_hand", _awake_slot, true)
	return true


## A belt gun's cover and the optic on it: split off the gun here, swung by the library.
func _hand_over_cover(core: RefCounted) -> void:
	var row: Dictionary = _art.reload
	if not row.has("cover"):
		return
	SequenceCover.swing(_weapon, row, 0.0001)
	var lid := _weapon.find_child(SequenceCover.NODE_NAME, true, false) as Node3D
	if lid == null:
		return
	_seq_covered = true
	var at: Array = row.cover.get("hinge", [0.0, 0.0, 0.0])
	core.call(&"set_cover", _seq_slot, lid, Vector3(float(at[0]), float(at[1]), float(at[2])),
		float(row.cover.get("open", 0.0)))
	var mount := _weapon.find_child(SequenceCover.OPTIC, true, false) as Node3D
	if mount == null or not mount.has_meta(SequenceCover.OPTIC_REST):
		return
	var body := Transform3D.IDENTITY
	var up := lid.get_parent()
	while up != null and up != _weapon:
		if up is Node3D:
			body = (up as Node3D).transform * body
		up = up.get_parent()
	core.call(&"set_optic", _seq_slot, mount, mount.get_meta(SequenceCover.OPTIC_REST), body)


## The reload is over or the gun is going: parts freed, magazine seated, cover shut, the hand let go.
func _close_sequence() -> void:
	if _seq_slot < 0:
		return
	if is_instance_valid(_seq_driver):
		_seq_driver.core.call(&"close", _seq_slot)
	_seq_slot = -1
	for node in _seq_parts:
		if is_instance_valid(node):
			node.queue_free()
	_seq_parts.clear()
	if _seq_covered and is_instance_valid(_weapon):
		SequenceCover.swing(_weapon, _art.reload, 0.0)
	_seq_covered = false
	if _awake_by != null:
		_awake_by.awake.call(&"set_reload_hand", _awake_slot, false)


func _in_holder_space(node: Node3D) -> Transform3D:
	var at := Transform3D.IDENTITY
	var walk: Node = node
	while walk != null and walk != _holder:
		if walk is Node3D:
			at = (walk as Node3D).transform * at
		walk = walk.get_parent()
	return at


## How far through its sequence the watched reload stands, 0 to 1; -1 when none plays (a tool or a suite asks).
func sequence_share() -> float:
	if _seq_slot < 0 or not is_instance_valid(_seq_driver):
		return -1.0
	return float(_seq_driver.core.call(&"share", _seq_slot))


## A gun that starts to animate in the middle of a reload leaves the hand to it.
func _open_awake(native: Object) -> int:
	var slot := super(native)
	if _seq_slot >= 0:
		native.call(&"set_reload_hand", slot, true)
	return slot
