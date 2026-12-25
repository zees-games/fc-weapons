extends Node3D

## What a reload sequence (aw_reload_sequence.gd) has in sight this frame: one part per track, built in code on first
## use and placed in the holder's space. Preloaded by path (no class_name), as the sequence is.

const ReloadParts := preload("aw_reload_parts.gd")
const HandReach := preload("aw_hand_reach.gd")
const ReloadNative := preload("aw_reload_native.gd")

## Called on every part built, so it draws as the view model does (no shadow, sorted over the world).
var on_top: Callable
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


## Places every track of [param seq] at [param f]; [param to_holder] takes Aim space to this node's, [param size] scales the parts.
func show_at(seq: RefCounted, f: float, to_holder: Transform3D, size: float) -> void:
	var reload := seq as ReloadNative
	var placed: Array = reload.placed(f, to_holder, size, _own != null, _own_seat) if reload != null else []  # perf-lint: allow untyped_array a Transform3D or null a part
	var own_moving := _show_script(seq, f, to_holder, size) if placed.is_empty() else _show_placed(reload, placed)
	if _own != null and not own_moving:
		# In its well until the hand pulls it, out of sight while the hand fetches the next, in its well again.
		_own.transform = _own_local
		_own.visible = not bool(seq.call(&"own_magazine_out", f))


## Stands the parts where the native side placed them; true when the gun's own magazine is one of them.
# native-twin: GSSimReloadSequence.place
func _show_placed(seq: ReloadNative, placed: Array) -> bool:  # perf-lint: allow untyped_array a Transform3D or null a part
	var own_moving := false
	for k in placed.size():
		var prop: Dictionary = seq.props[k]  # perf-lint: allow untyped_array the prop row a weapon was written with
		var is_own: bool = _own != null and prop.get("own", false)
		if placed[k] == null:
			var gone: Node3D = null if is_own else _nodes.get(k)
			if gone != null:
				gone.visible = false
			continue
		var at: Transform3D = placed[k]
		if is_own:
			own_moving = _move_own(at) or own_moving
			continue
		var node := _part(k, prop.part)
		if node != null:
			node.transform = at
			node.visible = at.origin.is_finite()
	return own_moving


## [method _show_placed] for a reload that runs in script.
# native-twin: GSSimReloadSequence.place
func _show_script(seq: RefCounted, f: float, to_holder: Transform3D, size: float) -> bool:
	var own_moving := false
	for e: Dictionary in seq.call(&"props_at", f):  # perf-lint: allow dynamic_call a game may bring its own sequence
		var is_own: bool = _own != null and e.get("own", false)
		if not e.shown:
			var gone: Node3D = null if is_own else _nodes.get(e.index)
			if gone != null:
				gone.visible = false
			continue
		var turn: Vector3 = e.turn
		var at: Vector3 = to_holder * (e.at as Vector3)
		var turned := Basis.from_euler(turn * (PI / 180.0))
		if is_own:
			own_moving = _move_own(Transform3D(turned, at) * _own_seat) or own_moving
			continue
		var node := _part(e.index, e.part)
		if node != null:
			node.transform = Transform3D(turned.scaled(Vector3.ONE * size * float(e.get("size", 1.0))), at)
			node.visible = at.is_finite()
	return own_moving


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
