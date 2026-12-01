extends RefCounted

## The sweep behind aw_own_sight.gd as a job: the mesh sliced along its centre line, then swept from the top down, able to stop part way
## and go on in a later frame. [method step] works for a time budget and returns, [method run] goes through at once; the answer is the
## same either way, and a stepped prewarm spreads it over frames (one call was 20-125 ms for a rifle).
## No `class_name`: preloaded by path, as aw_own_sight.gd is.

const Extent := preload("aw_face_extent.gd")

## Where the gun's front part starts, as a fraction of its length: the first thing hit from behind past it is a front post.
const FRONT_FROM := 0.55
## How far past the sight's top a height must see (fraction of length) to be an aperture, not a sloped face.
const SEES_PAST := 0.15
## How far under the rear sight's top an aperture is looked for, and how deep the whole sweep goes (fractions of length).
const APERTURE_DEPTH := 0.15
const SWEEP_DEPTH := 0.35
const STEPS := 700
## Height rows the sweep's segments are binned into.
const ROWS := 64
## Work between looks at the clock: triangles sliced, and heights swept.
const SLICE_CHECK := 512
const SWEEP_CHECK := 32
const NO_LIMIT := 1 << 62

## The sweep's answer, `{kind, y, s, front_t, back_t}` in the forward/side/up frame or `{}`; filled once [method step] reports done.
var result: Dictionary = {}
## What the caller keys the answer by; the job only carries it.
var key := ""

var _faces: PackedVector3Array
var _f: Vector3
var _side: Vector3
var _centre := 0.0
var _t_min := 0.0
var _t_max := 0.0
var _y_max := 0.0
var _length := 0.0
var _dy := 0.0
var _segments := PackedVector4Array()
var _rows_index: Dictionary = {}
var _hits := PackedFloat32Array()
var _next := 0
var _sweeping := false
var _done := false


## [param faces] in the frame the sweep is read in, [param f] the gun's forward there (normalised).
func _init(faces: PackedVector3Array, f: Vector3, cache_key: String = "") -> void:
	key = cache_key
	_faces = faces
	_f = f
	_side = Vector3.UP.cross(f).normalized()
	if faces.is_empty():
		_done = true
		return
	var along := Extent.range_along(faces, f)
	var across := Extent.range_along(faces, _side)
	_t_min = along.x
	_t_max = along.y
	_y_max = Extent.range_along(faces, Vector3.UP).y
	_length = _t_max - _t_min
	if _length <= 0.0:
		_done = true
		return
	_centre = (across.x + across.y) * 0.5
	_dy = SWEEP_DEPTH * _length / STEPS


## The whole sweep now.
func run() -> Dictionary:
	var _finished := step(NO_LIMIT)
	return result


## Works for [param budget_usec] more microseconds (a little over at most); true once the answer is in [member result].
func step(budget_usec: int) -> bool:
	if _done:
		return true
	var deadline := Time.get_ticks_usec() + budget_usec if budget_usec < NO_LIMIT else NO_LIMIT
	var triangles := _faces.size() / 3
	while not _sweeping:
		var to := mini(_next + SLICE_CHECK, triangles)
		slice_into(_faces, _f, _side, _centre, _next, to, _segments)
		_next = to
		if _next >= triangles:
			_rows_index = rows_of(_segments, _y_max, SWEEP_DEPTH * _length)
			_sweeping = true
			_next = 0
		if Time.get_ticks_usec() >= deadline:
			return false
	while _next < STEPS:
		var to := mini(_next + SWEEP_CHECK, STEPS)
		for i in range(_next, to):
			_hits.append(first_hit(_segments, _rows_index, _y_max - _dy * (i + 0.5)))
		_next = to
		if _next < STEPS and Time.get_ticks_usec() >= deadline:
			return false
	result = _conclude()
	_done = true
	_faces = PackedVector3Array()
	_segments = PackedVector4Array()
	_rows_index = {}
	return true


func _conclude() -> Dictionary:
	var top := 0
	while top < STEPS and _hits[top] == INF:
		top += 1
	if top == STEPS:
		return {}
	var found := {"s": _centre, "back_t": _t_min, "front_t": _t_max}
	var t0 := _hits[top]
	var band := band_of(_hits, top, t0 + SEES_PAST * _length, APERTURE_DEPTH * _length / _dy)
	# First hit in the front with nothing seen past it below: a post, over a lower notch or rear sight.
	if t0 > _t_min + FRONT_FROM * _length and band.is_empty():
		found.merge({"kind": "post", "post": true, "y": _y_max - _dy * (top + 0.5), "front_t": t0}, true)
		return found
	# Otherwise a ring or frame: heights under its top that see well past it, closed below, looked through at the middle.
	if band.is_empty():
		return {}
	var mid := (band[0] + band[1]) * 0.5
	found.merge({"kind": "aperture", "y": _y_max - _dy * (mid + 0.5), "front_t": t0 if t0 > _t_min + FRONT_FROM * _length else _t_max}, true)
	for j in range(band[0], band[1] + 1):
		if _hits[j] != INF:
			# A post filling the ring from its top hides its own tip: no sight picture, so the written aim stands.
			if j == band[0]:
				return {}
			if absf(j - mid) <= (band[1] - band[0]) * 0.25:
				found.merge({"post": true, "y": _y_max - _dy * (j + 0.5), "front_t": _hits[j]}, true)
			break
	return found


## The first run of heights under [param top] whose hit lies past [param past], closed below within [param depth] steps: `[first, last]` or `[]`.
static func band_of(hits: PackedFloat32Array, top: int, past: float, depth: float) -> PackedInt32Array:
	var first := -1
	var i := top + 1
	while i < hits.size() and i - top <= depth:
		if hits[i] > past and first < 0:
			first = i
		elif hits[i] <= past and first >= 0:
			return PackedInt32Array([first, i - 1]) if i - 1 - first >= 2 else PackedInt32Array()
		i += 1
	return PackedInt32Array()


## Triangles [param from] to [param to] of [param faces] cut by the vertical plane at [param s] along [param side]:
## segments `(t1, y1, t2, y2)` appended to [param out].
static func slice_into(faces: PackedVector3Array, f: Vector3, side: Vector3, s: float, from: int, to: int, out: PackedVector4Array) -> void:
	var points: Array[Vector2] = []
	for t in range(from, to):
		points.clear()
		for k in 3:
			var a := faces[t * 3 + k]
			var b := faces[t * 3 + (k + 1) % 3]
			var sa := a.dot(side) - s
			var sb := b.dot(side) - s
			if sa * sb > 0.0 or sa == sb:
				continue
			var p := a.lerp(b, sa / (sa - sb))
			points.append(Vector2(p.dot(f), p.y))
		if points.size() >= 2 and points[0] != points[1]:
			out.append(Vector4(points[0].x, points[0].y, points[1].x, points[1].y))


## [param segments] binned by the height rows (a sweep of [param depth] under [param y_max], in [constant ROWS]) their heights touch,
## a row either side wider, in the segments' own order: a height is only tried on its own row's segments, the same test on every
## segment that can hold it, so the answer is the same. `{rows, y_max, rows_per_m}`.
static func rows_of(segments: PackedVector4Array, y_max: float, depth: float) -> Dictionary:
	var per_m := ROWS / maxf(depth, 0.000001)
	var rows: Array[PackedInt32Array] = []
	rows.resize(ROWS)
	for i in segments.size():
		var seg := segments[i]
		var hi := clampi(floori((y_max - minf(seg.y, seg.w)) * per_m) + 1, 0, ROWS - 1)
		var lo := clampi(floori((y_max - maxf(seg.y, seg.w)) * per_m) - 1, 0, ROWS - 1)
		if (y_max - maxf(seg.y, seg.w)) * per_m >= ROWS + 1 or (y_max - minf(seg.y, seg.w)) * per_m < -1.0:
			continue
		for r in range(lo, hi + 1):
			rows[r].append(i)
	return {"rows": rows, "y_max": y_max, "per_m": per_m}


## The nearest-to-the-back point the slice has at height [param y], or INF. [param index] is [method rows_of].
static func first_hit(segments: PackedVector4Array, index: Dictionary, y: float) -> float:
	var r := clampi(floori((float(index.y_max) - y) * float(index.per_m)), 0, ROWS - 1)
	var rows: Array[PackedInt32Array] = index.rows
	var best := INF
	for i: int in rows[r]:
		var seg := segments[i]
		if (seg.y - y) * (seg.w - y) > 0.0 or seg.y == seg.w:
			continue
		best = minf(best, lerpf(seg.x, seg.z, (y - seg.y) / (seg.w - seg.y)))
	return best
