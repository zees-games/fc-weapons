class_name AwSharedMeshPool
extends GSFxMeshPool
## The quads every remote shooter's flash, tracer and impact is drawn on, in one pool for the whole crowd. A pool per shooter held a dozen hidden quads each however little that shooter fired;
## with sixty-three remote players that was most of a thousand scene nodes.
## This one is as big as the most effects ever in the air at once and no bigger, builds on demand, and ignores [member GSFxMeshPool.max_idle] (a game's per-shooter trim, which would free and rebuild quads every burst here). [member idle_limit] trims it; 0 never does.

## Most idle quads kept after a burst; 0 keeps every one built.
var idle_limit := 0


## Returns a quad for reuse, hidden; frees it instead when more than [member idle_limit] already wait.
func release(m: MeshInstance3D) -> void:
	if not is_instance_valid(m) or _free.has(m):
		return
	m.visible = false
	if idle_limit > 0 and _free.size() >= idle_limit:
		_all.erase(m)
		m.queue_free()
		return
	_free.append(m)


## Seconds between trims: each one frees the idle quads past the most that were in use at once since the last, so a crowd's one
## wild burst does not hold its quads (and the buffers they drew into) for the rest of the match. 0 never trims.
var trim_secs := 0.0
## Quads a trim never goes below (the ones built ahead).
var floor_count := 0

var _peak_used := 0
var _window := 0.0


## A quad for [param mesh], reused when one is idle; tracks the most in use at once for [method trim].
func acquire(mesh: Mesh, xform: Transform3D, material: Material = null) -> MeshInstance3D:
	var m := super.acquire(mesh, xform, material)
	var used := _all.size() - _free.size()
	if used > _peak_used:
		_peak_used = used
	return m


func _process(delta: float) -> void:
	if trim_secs <= 0.0:
		return
	_window += delta
	if _window >= trim_secs:
		_window = 0.0
		trim()


## Frees idle quads past the busiest moment since the last trim (and [member floor_count]). Returns how many it freed.
func trim() -> int:
	var keep := maxi(_peak_used, floor_count)
	var freed := 0
	while _all.size() > keep and not _free.is_empty():
		var m: MeshInstance3D = _free.pop_back()
		_all.erase(m)
		m.queue_free()
		freed += 1
	_peak_used = _all.size() - _free.size()
	return freed
