class_name AwModelSpares
extends RefCounted

## Built weapon models waiting outside the tree, so an equip on another player's hand takes one instead of instantiating inside a frame
## (pistol first equip 57-72 ms, smg 33 ms, arena-equip-hitch-1). Fresh copies of [method AwModelCache.instantiate], never used ones:
## a model a hand has dressed, carved or fitted is freed, not returned, so nothing carries one hand's state to the next.
## Filled under the loading cover by [method stock]; a path taken from is topped up again by [method pump], one build a frame,
## only on frames the equip budget has not been spent.

## False builds at equip as before (the fallback for a suspect spare).
static var enabled := true
## Spares kept per path once taken from; [method stock] may hold more.
static var depth := 1
## Most spares over every path; the prewarm stops at it (0 = unlimited).
static var max_total := 0

static var _spares: Dictionary = {}  # perf-lint: allow untyped_array path -> Array of Node3D
static var _wanted: Dictionary = {}  # perf-lint: allow untyped_array paths taken from since the last top-up
static var _pumped_frame := -1
static var _hooked := false
static var _built := 0


## How many spares wait for [param path].
static func count(path: String) -> int:
	var list: Array = _spares.get(path, [])
	return list.size()


static func has(path: String) -> bool:
	return enabled and count(path) > 0


static func total() -> int:
	var all := 0
	for path: String in _spares:
		all += (_spares[path] as Array).size()
	return all


## A spare model for [param path] now owned by the caller (no parent), or null when none waits or spares are off.
static func take(path: String) -> Node3D:
	if not enabled:
		return null
	_wanted[path] = true
	var list: Array = _spares.get(path, [])
	while not list.is_empty():
		var spare: Node3D = list.pop_back()
		if is_instance_valid(spare):
			return spare
	return null


## Builds one spare of [param path] when fewer than [param want] wait. True when it built one.
static func stock(path: String, want: int = 1) -> bool:
	if not enabled or path.is_empty() or count(path) >= want:
		return false
	if max_total > 0 and total() >= max_total:
		return false
	var made := AwModelCache.instantiate(path)
	if made == null:
		return false
	_hook_exit()
	var list: Array = _spares.get(path, [])
	list.append(made)
	_spares[path] = list
	_built += 1
	return true


## Tops up one path taken from, at most one build a call and one a frame. Call once a frame from anything that ticks.
static func pump() -> bool:
	if not enabled or _wanted.is_empty():
		return false
	var frame := Engine.get_process_frames()
	if frame == _pumped_frame:
		return false
	_pumped_frame = frame
	for path: String in _wanted.keys():
		_wanted.erase(path)
		if stock(path, depth):
			return true
	return false


## Frees every spare.
static func clear() -> void:
	for path: String in _spares:
		for spare: Node in _spares[path]:
			if is_instance_valid(spare):
				spare.free()
	_spares.clear()
	_wanted.clear()


static func describe() -> Dictionary:
	return {"enabled": enabled, "paths": _spares.size(), "spares": total(), "built": _built}


## Spares sit outside the tree: free them when the root leaves at quit, or they leak.
static func _hook_exit() -> void:
	if _hooked:
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return
	_hooked = true
	tree.root.tree_exiting.connect(clear, CONNECT_ONE_SHOT)
