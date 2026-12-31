extends Node3D

## What a reload sequence (aw_reload_sequence.gd) has in sight this frame: one part per track, built in code on first
## use and placed in the holder's space. Preloaded by path (no class_name), as the sequence is.

const ReloadParts := preload("aw_reload_parts.gd")
const HandReach := preload("aw_hand_reach.gd")

static var _frame: Object = GSNativeHooks.make(&"GSSimShotFrame", "reload parts are not shown")

## Called on every part built, so it draws as the view model does (no shadow, sorted over the world).
var on_top: Callable
## The tracks of the sequence these parts are of ([member AwReloadSequence.props]).
var tracks: Array[Variant] = []
var _nodes: Dictionary = {}
var _own: Node3D = null
var _own_local := Transform3D.IDENTITY
var _own_centre := Vector3.ZERO
## The own magazine's rest about its middle.
var _own_seat := Transform3D.IDENTITY


## Carries the gun's own magazine [param node] (at [param rest] in the holder) for the magazine tracks: the node itself, which
## is a part of the weapon, pulled out of it and put back, not a copy beside it. Null: there is none to carry.
# hot-script: once per reload or fitting change
func use_own(node: Node3D, rest: Transform3D) -> void:
	_own = node
	if node == null:
		return
	_own_local = node.transform
	# Centred on its middle so the hand carries it by its body.
	_own_centre = HandReach.bounds_in(node, node).get_center()
	_own_seat = Transform3D(rest.basis, rest.basis * -_own_centre)


## Puts the gun's own magazine back in its well, as the model has it.
func restore_own() -> void:
	if _own != null and is_instance_valid(_own):
		_own.transform = _own_local
		_own.visible = true


## Places every track of [param seq], a sequence with its own samplers, at [param f]; [param to_holder] takes Aim space to this
## node's, [param size] scales the parts. The pack's own sequences are stood by [code]GSSimReloadSequence.show[/code].
func show_at(seq: RefCounted, f: float, to_holder: Transform3D, size: float) -> void:
	var own_moving: bool = _frame.props(self, seq.call(&"props_at", f), to_holder, size)  # perf-lint: allow dynamic_call a game may bring its own sequence
	if _own != null and not own_moving:
		# In its well until the hand pulls it, out of sight while the hand fetches the next, in its well again.
		_own.transform = _own_local
		_own.visible = not bool(seq.call(&"own_magazine_out", f))


## The part of track [param index], for the native side the first time it is in sight.
# hot-script: builds a part once
func _build(index: int) -> Node3D:
	return GSSimRigHooks.reload_track(self, index, false)


## Moves the gun's own magazine to [param at] of this node; false when that is nowhere.
# hot-script: moves the one node
func _move_own(at: Transform3D) -> bool:
	if not at.origin.is_finite():
		return false
	_own.global_transform = global_transform * at
	_own.visible = true
	return true


## The part of track [param index], built on first use; null when nothing is named [param part].
# hot-script: builds a part once, then a lookup
func _part(index: int, part: StringName) -> Node3D:
	var node: Node3D = _nodes.get(index)
	if node == null:
		node = ReloadParts.build(part)
		if node == null:
			return null
		add_child(node)
		if on_top.is_valid():
			on_top.call(node)  # perf-lint: allow dynamic_call Callable.call, not a call by name
		_nodes[index] = node
	return node


## How many parts named [param part] are drawn now; every part when empty.
func shown(part: StringName = &"") -> int:
	var n := 1 if _own != null and is_instance_valid(_own) and _own.visible and part in [&"", &"own_magazine"] else 0
	for k: Variant in _nodes:
		var node: Node3D = _nodes[k]
		if node.visible and (part == &"" or node.get_meta(&"part", &"") == part):
			n += 1
	return n


## Magazines in sight now: the gun's own, if it is, and every built magazine, cell or box part.
func magazines_visible() -> int:
	var n := 1 if _own != null and is_instance_valid(_own) and _own.is_visible_in_tree() else 0
	for k: Variant in _nodes:
		var node: Node3D = _nodes[k]
		if node.visible and node.get_meta(&"part", &"") in [&"box_magazine", &"cell", &"ammo_box"]:
			n += 1
	return n
