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
	return GSSimRigHooks.aw_open_sequence(self)


## A belt gun's cover and the optic on it: split off the gun here, swung by the library.
func _hand_over_cover(core: RefCounted) -> void:
	var row: Dictionary = _art.reload
	if not row.has("cover"):
		return
	SequenceCover.lift(_weapon, row.cover)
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
	GSSimRigHooks.aw_close_sequence(self)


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
