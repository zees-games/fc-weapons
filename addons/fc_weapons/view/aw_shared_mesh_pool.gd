class_name AwSharedMeshPool
extends GSFxMeshPool
## The quads every remote shooter's flash, tracer and impact is drawn on, in one pool for the whole crowd. A pool per shooter held a dozen hidden quads each however little that shooter fired;
## with sixty-three remote players that was most of a thousand scene nodes.
## This one is as big as the most effects ever in the air at once and no bigger, builds on demand, and ignores [member GSFxMeshPool.max_idle] (a game's per-shooter trim, which would free and rebuild quads every burst here). [member idle_limit] trims it; 0 never does.

## Most idle quads kept after a burst; 0 keeps every one built.
var idle_limit := 0


## Seconds between trims: each one frees the idle quads past the most that were in use at once since the last, so a crowd's one
## wild burst does not hold its quads (and the buffers they drew into) for the rest of the match. 0 never trims.
var trim_secs := 0.0:
	set(value):
		trim_secs = value
		_arm()
## Quads a trim never goes below (the ones built ahead).
var floor_count := 0:
	set(value):
		floor_count = value
		if _n != null:
			_n.set(&"floor_count", value)

var _clock: Timer = null


func _ready() -> void:
	_arm()


func _arm() -> void:
	if not is_inside_tree():
		return
	if _clock == null:
		_clock = Timer.new()
		_clock.timeout.connect(trim)
		add_child(_clock)
	if trim_secs > 0.0:
		_clock.start(trim_secs)
	else:
		_clock.stop()


## Returns a quad for reuse, hidden; frees it instead when more than [member idle_limit] already wait.
# native-twin: GSSimFxMeshPool.release
func release(m: MeshInstance3D) -> void:
	if _n != null:
		_n.call(&"release", m, idle_limit if idle_limit > 0 else -1)  # perf-lint: allow dynamic_call the pool is native


## Frees idle quads past the busiest moment since the last trim (and [member floor_count]). Returns how many it freed.
# native-twin: GSSimFxMeshPool.trim
func trim() -> int:
	return _n.call(&"trim") if _n != null else 0  # perf-lint: allow dynamic_call the pool is native
