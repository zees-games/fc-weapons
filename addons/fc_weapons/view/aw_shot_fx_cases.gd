extends "aw_shot_fx_rail.gd"

## The spent cases in the air, split out of [AwShotFx] for file size. [AwShotFx] throws them; this keeps and flies them.

const PartBounds := preload("aw_hand_reach.gd")
## Marks a node of [method play_part]: its own mesh, so never kept for the next case.
const PART := &"aw_thrown_part"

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


## Cases still in a moving gun ([method AwShotFx.play_eject]'s `follow`): {shell, follow, vel (in the port's own frame), wait}.
var _waiting: Array[Dictionary] = []


## Holds [param shell], thrown from a port turned [param port], until its delay is up.
func _wait_shell(shell: Dictionary, follow: Callable, port: Basis) -> void:
	_waiting.append({"shell": shell, "follow": follow, "vel": port.inverse() * (shell["vel"] as Vector3), "wait": shell["delay"]})


## Counts the delays down and, when a case is due, asks for [method _launch_waiting] behind the skeleton's update.
func _tick_waiting(delta: float) -> void:
	var due := false
	for held: Dictionary in _waiting:
		held["wait"] = float(held["wait"]) - delta
		due = due or float(held["wait"]) <= 0.0
	if due:
		_queue_reseat()


## Lets every due case out of the port where the gun is now: a shot-time port left a bolt or pump action's case in empty
## air half a second later, and a carried gun's under the barrel the carry then raised. A gun no longer held drops none.
## True when one left.
func _launch_waiting() -> bool:
	var launched := false
	var write := 0
	for held: Dictionary in _waiting:
		if float(held["wait"]) > 0.0:
			_waiting[write] = held
			write += 1
			continue
		var shell: Dictionary = held["shell"]
		var node := _node_of(shell) as MeshInstance3D
		if not is_instance_valid(node):
			continue
		var follow: Callable = held["follow"]
		var port := Transform3D(Basis.IDENTITY, Vector3.INF)
		if follow.is_valid():
			port = follow.call()  # perf-lint: allow dynamic_call the shooter's own gun, once a case
		if not port.origin.is_finite():
			_retire_shell(node)
			continue
		var turned := port.basis.orthonormalized()
		shell["pos"] = port.origin
		shell["vel"] = turned * (held["vel"] as Vector3)
		shell["basis"] = turned
		shell["delay"] = 0.0
		_add_shell(shell)
		launched = true
	_waiting.resize(write)
	return launched


## Adds a thrown case, newest last: the dictionary [member _shells] describes.
func _add_shell(shell: Dictionary) -> void:
	if _native_shells == null and _shells.is_empty() and ClassDB.class_exists(&"GSSimShells"):
		_native_shells = ClassDB.instantiate(&"GSSimShells")
	_shells.append(shell)
	if _native_shells != null:
		_native_shells.call(&"push", shell["node"], shell["pos"], shell["vel"], shell["gravity"], shell["spin"], shell["basis"], shell["delay"], shell["drawn"], shell["life_size"])  # perf-lint: allow dynamic_call GSSimShells is made through ClassDB (optional library)


## A part thrown off a gun (an emptied clip) flies as a case does and is freed at the end of its life. [param part] is copied
## where it stands; [param port] is the gun's case port (+X out, +Y up), which [param velocity] (metres a second) and the
## turn [param spin] (radians a second) are given in; [param size_scale] is the gun's draw scale, as in [method AwShotFx.play_eject].
func play_part(part: Node3D, port: Transform3D, velocity: Vector3, spin: Vector3, size_scale: float = 1.0) -> void:
	if not visuals or not eject_shells or max_shells <= 0 or not is_inside_tree() or not is_instance_valid(part) \
			or not part.is_inside_tree() or _too_far(part.global_position, rules.light_distance):
		return
	var middle := PartBounds.bounds_in(part, part).get_center()
	var at := part.global_transform
	var holder := MeshInstance3D.new()
	holder.set_meta(PART, true)
	holder.top_level = true
	var copy := part.duplicate(0) as Node3D
	copy.transform = Transform3D(Basis.IDENTITY, -middle)
	copy.visible = true
	holder.add_child(copy)
	holder.visible = false
	add_child(holder)
	if first_person:
		_on_view_layer(holder)
	set_process(true)
	var drawn := clampf(size_scale, 0.25, 2.0)
	_add_shell({
		"node": holder, "pos": at * middle, "gravity": 9.8 * drawn, "vel": port.basis.orthonormalized() * velocity * drawn,
		"spin": spin, "age": 0.0, "delay": 0.0, "basis": at.basis.orthonormalized(), "drawn": drawn,
		"life_size": at.basis.get_scale() / drawn,
	})


## Takes the oldest case's node for the next one.
func _pop_oldest_shell() -> MeshInstance3D:
	if _native_shells != null:
		_native_shells.call(&"pop_front")  # perf-lint: allow dynamic_call GSSimShells is made through ClassDB (optional library)
	var oldest: Dictionary = _shells.pop_front()
	var node := _node_of(oldest) as MeshInstance3D
	if is_instance_valid(node) and node.has_meta(PART):
		node.queue_free()
		return _mesh(_shell_mesh_unit(), _brass_mat())
	return node


func _clear_native_shells() -> void:
	if _native_shells != null:
		_native_shells.call(&"clear")  # perf-lint: allow dynamic_call GSSimShells is made through ClassDB (optional library)


## A case whose life is over: hidden and kept for the next, or given back to the crowd's shared quads (kept here,
## 63 shooters held ten each).
func _retire_shell(node: MeshInstance3D) -> void:
	node.visible = false
	if node.has_meta(PART):
		node.queue_free()
	elif _pools_shared:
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
		# Thrown at the drawn gun's scale, landed at life size: a first-person gun is drawn 2x, and a case keeping that size on
		# the floor reads 3-4x a belt round to every other camera.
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
