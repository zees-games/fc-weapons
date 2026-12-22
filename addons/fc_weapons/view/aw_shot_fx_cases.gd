extends "aw_shot_fx_rail.gd"

## The spent cases in the air, split out of [AwShotFx] for file size. [AwShotFx] throws them; this keeps and flies them.

## True when [member _lights] and [member _meshes] are the [AwFxPool]'s, shared by every other shooter.
var _pools_shared := false

## Spent cases in the air: {node, pos, vel, spin, basis, age, delay}. Finished nodes wait,
## hidden, in [member _shell_pool] and are never freed until the carrier is (a remote shooter on the [AwFxPool]'s shared
## quads gives them back to it instead).
var _shells: Array[Dictionary] = []
var _shell_pool: Array[MeshInstance3D] = []
## GSSimShells when gs-sim is installed: it flies [member _shells], row for row, and the dictionaries keep the script's
## starting values. Null flies them here.
var _native_shells: RefCounted


## Adds a thrown case, newest last: the dictionary [member _shells] describes.
func _add_shell(shell: Dictionary) -> void:
	if _native_shells == null and _shells.is_empty() and ClassDB.class_exists(&"GSSimShells"):
		_native_shells = ClassDB.instantiate(&"GSSimShells")
	_shells.append(shell)
	if _native_shells != null:
		_native_shells.call(&"push", shell["node"], shell["pos"], shell["vel"], shell["gravity"], shell["spin"], shell["basis"], shell["delay"], shell["drawn"], shell["life_size"])  # perf-lint: allow dynamic_call GSSimShells is made through ClassDB (optional library)


## Takes the oldest case's node for the next one.
func _pop_oldest_shell() -> MeshInstance3D:
	if _native_shells != null:
		_native_shells.call(&"pop_front")  # perf-lint: allow dynamic_call GSSimShells is made through ClassDB (optional library)
	var oldest: Dictionary = _shells.pop_front()
	return _node_of(oldest) as MeshInstance3D


func _clear_native_shells() -> void:
	if _native_shells != null:
		_native_shells.call(&"clear")  # perf-lint: allow dynamic_call GSSimShells is made through ClassDB (optional library)


## A case whose life is over: hidden and kept for the next, or given back to the crowd's shared quads (kept here,
## 63 shooters held ten each).
func _retire_shell(node: MeshInstance3D) -> void:
	node.visible = false
	if _pools_shared:
		_dispose(node)
	else:
		_shell_pool.append(node)


func _fly_shells_native(delta: float, life: float, shrink_from: float, shrink_to: float) -> void:
	var ended: PackedInt32Array = _native_shells.call(&"advance", delta, life, shrink_from, shrink_to)  # perf-lint: allow dynamic_call GSSimShells is made through ClassDB (optional library)
	for gone: int in ended.size():
		var at := ended[gone] - gone
		var node := _node_of(_shells[at]) as MeshInstance3D
		_shells.remove_at(at)
		if is_instance_valid(node):
			_retire_shell(node)


## Ages, throws and draws every case by [param delta]; one past [param life] seconds is retired.
func _fly_shells(delta: float, life: float, shrink_from: float, shrink_to: float) -> void:
	if _native_shells != null:
		_fly_shells_native(delta, life, shrink_from, shrink_to)
		return
	# Compacted in place, in order: no new array each frame.
	var write := 0
	for read in _shells.size():
		var shell: Dictionary = _shells[read]
		var node := _node_of(shell) as MeshInstance3D
		if not is_instance_valid(node):
			continue
		var wait: float = shell["delay"]
		if wait > 0.0:
			shell["delay"] = wait - delta
			_shells[write] = shell
			write += 1
			continue
		shell["age"] = float(shell["age"]) + delta
		if float(shell["age"]) >= life:
			_retire_shell(node)
			continue
		var vel: Vector3 = shell["vel"]
		vel.y -= float(shell.get("gravity", 9.8)) * delta
		shell["vel"] = vel
		shell["pos"] = (shell["pos"] as Vector3) + vel * delta
		var spun: Basis = (shell["basis"] as Basis) * Basis.from_euler((shell["spin"] as Vector3) * delta)
		shell["basis"] = spun.orthonormalized()
		# Thrown at the drawn gun's scale, landed at life size: a first-person gun is drawn 2x, and its case kept
		# that size on the floor read 3-4x a belt round to every other camera (judge 2026-12-16, lmg and rifle).
		var length_scale := node.scale
		if shell.has("life_size"):
			# Only ever shrinks: the lmg drawn at 0.5 grew its case to twice its belt's rounds in the air (rm12 lmg D2).
			var shrink := lerpf(float(shell["drawn"]), minf(float(shell["drawn"]), 1.0), smoothstep(shrink_from, shrink_to, float(shell["age"])))
			length_scale = (shell["life_size"] as Vector3) * shrink
			node.scale = length_scale
		node.global_transform = Transform3D((shell["basis"] as Basis).scaled_local(length_scale), shell["pos"])
		node.visible = true
		_shells[write] = shell
		write += 1
	_shells.resize(write)
