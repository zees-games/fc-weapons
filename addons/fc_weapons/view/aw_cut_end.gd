extends RefCounted
## Closes a gun cut off for the aim with the outline the cut really has, as a machined end: the outline filled at the cut, and proud of it
## a bevelled panel, a socket ring and two screws. A hull of the cut wrapped the carbine's side knob, so its whole plate leaned to that side.
## Built once per gun and cut, then cached with the split mesh. Works in millimetres: the polygon calls drop triangles as small as a gun's in metres.

const Finish := preload("res://addons/fc_weapons/view/aw_weapon_finish.gd")
const MM := 1000.0
## Two ends of the outline this near (mm) are the same corner; a loop smaller than AREA_LEAST (mm2) is a sliver.
const JOIN := 0.5
const AREA_LEAST := 6.0
## The panel, shares of the end's clearance: parts thinner than twice OPENED (a side knob) stay out of it, INSET is the step round it.
const OPENED := 0.6
const INSET := 0.1
const PANEL_POINTS := 48
## The bevels: [inward mm, height mm, how far the normal leans outward (degrees)], in shares of the clearance for the first.
const PANEL_BEVEL: Array[Array] = [[0.0, 0.0, 65.0], [0.12, 1.6, 50.0], [0.42, 2.6, 22.0]]
const BASE_TONE := Color(0.17, 0.17, 0.178)
const BEVEL_TONE := Color(0.25, 0.25, 0.258)
const PANEL_TONE := Color(0.205, 0.205, 0.213)
const RING_TONE := Color(0.26, 0.26, 0.265)
const WELL_TONE := Color(0.16, 0.16, 0.167)
## Under this clearance (mm) an end is only filled: there is no room for a panel.
const PANEL_LEAST := 6.0
const ROUND := 24

var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _colours := PackedColorArray()
var _index := PackedInt32Array()


## Adds the closed end for [param cuts] (pairs of points, metres: one edge of the outline each) to [param front] as its last surface.
## What lies under [param least_y] is left open: the gun goes on there.
static func add(front: ArrayMesh, cuts: PackedVector2Array, z: float, least_y: float) -> void:
	var end := new()
	for outline in outlines(cuts, least_y):
		end._close(outline, z * MM)
	if end._index.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = end._points
	arrays[Mesh.ARRAY_NORMAL] = end._normals
	arrays[Mesh.ARRAY_COLOR] = end._colours
	arrays[Mesh.ARRAY_INDEX] = end._index
	front.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	front.surface_set_material(front.get_surface_count() - 1, _steel())


## Worn gunmetal: the vertex tones under the same grain and scratches as the gun's own steel.
static func _steel() -> StandardMaterial3D:
	var steel := StandardMaterial3D.new()
	steel.vertex_color_use_as_albedo = true
	steel.vertex_color_is_srgb = true
	steel.roughness = 0.62
	steel.metallic = 0.15
	steel.metallic_specular = 0.4
	steel.cull_mode = BaseMaterial3D.CULL_DISABLED
	# The finish goes by name; the view finds the cap by the name it is left with.
	steel.resource_name = "metal"
	Finish.grain(steel, 0.35, 18.0)
	Finish.detail(steel, 0.35, 9.0)
	steel.resource_name = "ads_cap"
	return steel


## The closed outlines (mm, counter-clockwise) the cut edges [param cuts] make, overlapping and nested ones merged into one.
static func outlines(cuts: PackedVector2Array, least_y: float) -> Array[PackedVector2Array]:
	var found: Array[PackedVector2Array] = []
	for loop in _loops(cuts):
		var kept: Array[PackedVector2Array] = [loop]
		if least_y > -1.0:
			var far := 10000.0
			kept = Geometry2D.intersect_polygons(loop, PackedVector2Array([Vector2(-far, least_y * MM), Vector2(far, least_y * MM), Vector2(far, far), Vector2(-far, far)]))
		for part in kept:
			if _area(part) < AREA_LEAST:
				continue
			if Geometry2D.is_polygon_clockwise(part):
				part.reverse()
			_merge(found, part)
	return found


static func _merge(into: Array[PackedVector2Array], part: PackedVector2Array) -> void:
	var at := 0
	while at < into.size():
		var outer: Array[PackedVector2Array] = []
		for piece in Geometry2D.merge_polygons(into[at], part):
			if not Geometry2D.is_polygon_clockwise(piece):
				outer.append(piece)
		if outer.size() == 1:
			part = outer[0]
			into.remove_at(at)
			at = 0
		else:
			at += 1
	into.append(part)


## Chains the edges end to end into closed loops, millimetres. An open chain (a sheet with no thickness) closes nothing.
static func _loops(cuts: PackedVector2Array) -> Array[PackedVector2Array]:
	var at: Dictionary[Vector2i, PackedInt32Array] = {}
	var points := PackedVector2Array()
	for k in range(0, cuts.size() - 1, 2):
		var a := cuts[k] * MM
		var b := cuts[k + 1] * MM
		if a.distance_squared_to(b) < 1e-8:
			continue
		for p: Vector2 in [a, b]:
			var key := _key(p)
			var here: PackedInt32Array = at.get(key, PackedInt32Array())
			here.append(points.size())
			at[key] = here
			points.append(p)
	var used := PackedByteArray()
	used.resize(points.size() / 2)
	var loops: Array[PackedVector2Array] = []
	for first in used.size():
		if used[first] == 1:
			continue
		used[first] = 1
		var loop := PackedVector2Array([points[first * 2]])
		var tip := points[first * 2 + 1]
		while loop[0].distance_to(tip) > 0.01:
			loop.append(tip)
			var next := _next(tip, at, points, used)
			if next < 0:
				break
			used[next / 2] = 1
			tip = points[next ^ 1]
		if loop.size() > 2 and loop[0].distance_to(tip) <= JOIN:
			loops.append(loop)
	return loops


static func _key(p: Vector2) -> Vector2i:
	return Vector2i((p * 100.0).round())


## The unused edge end at [param tip] (or the nearest within [constant JOIN]), -1 without one.
static func _next(tip: Vector2, at: Dictionary[Vector2i, PackedInt32Array], points: PackedVector2Array, used: PackedByteArray) -> int:
	for k: int in at.get(_key(tip), PackedInt32Array()):
		if used[k / 2] == 0:
			return k
	var best := -1
	var near := JOIN
	for k in points.size():
		if used[k / 2] == 0 and points[k].distance_to(tip) < near:
			near = points[k].distance_to(tip)
			best = k
	return best


static func _area(loop: PackedVector2Array) -> float:
	var sum := 0.0
	for k in loop.size():
		sum += loop[k].cross(loop[(k + 1) % loop.size()])
	return absf(sum) * 0.5


## Where [param outline] has the most room on the gun's own middle plane: (y, clearance), clearance 0 when the plane misses it.
static func room(outline: PackedVector2Array) -> Vector2:
	var low := INF
	var high := -INF
	for p in outline:
		low = minf(low, p.y)
		high = maxf(high, p.y)
	var best := Vector2.ZERO
	for k in range(1, 40):
		var p := Vector2(0.0, lerpf(low, high, k / 40.0))
		if not Geometry2D.is_point_in_polygon(p, outline):
			continue
		var clear := INF
		for e in outline.size():
			clear = minf(clear, p.distance_to(Geometry2D.get_closest_point_to_segment(p, outline[e], outline[(e + 1) % outline.size()])))
		# A long even body has the same room all the way: the last place wins by a hair only, so the ring stays high, under the sights.
		if clear > best.y - 0.2:
			best = Vector2(p.y, maxf(clear, best.y))
	return best


func _close(outline: PackedVector2Array, z: float) -> void:
	_face(outline, z, BASE_TONE)
	var spot := room(outline)
	if spot.y < PANEL_LEAST:
		return
	var middle := Vector2(0.0, spot.x)
	for shrunk in Geometry2D.offset_polygon(outline, -OPENED * spot.y, Geometry2D.JOIN_ROUND):
		for panel in Geometry2D.offset_polygon(shrunk, (OPENED - INSET) * spot.y, Geometry2D.JOIN_ROUND):
			if not Geometry2D.is_polygon_clockwise(panel):
				_panel(_evened(panel), z, middle, spot.y)


func _panel(panel: PackedVector2Array, z: float, middle: Vector2, clear: float) -> void:
	if panel.size() < 3:
		return
	var top := z + 2.6
	var even := _bevel(_resampled(panel), z, clear, PANEL_BEVEL, BEVEL_TONE)
	_face(even, top, PANEL_TONE)
	if Geometry2D.is_point_in_polygon(middle, even):
		_details(even, middle, clear, top)


## [param panel] cut down to what it shares with its own mirror image: a body that bulges to one side still ends in a straight panel.
static func _evened(panel: PackedVector2Array) -> PackedVector2Array:
	var mirrored := PackedVector2Array()
	for p in panel:
		mirrored.append(Vector2(-p.x, p.y))
	mirrored.reverse()
	var best := PackedVector2Array()
	for part in Geometry2D.intersect_polygons(panel, mirrored):
		if not Geometry2D.is_polygon_clockwise(part) and _area(part) > _area(best):
			best = part
	return best


## The stock's socket ring with its well, and a screw over and under it where the panel has the room.
func _details(panel: PackedVector2Array, middle: Vector2, clear: float, z: float) -> void:
	var r := clear * 0.52
	var rim := _bevel(_round(middle, r), z, r, [[0.0, 0.0, 60.0], [0.16, 1.4, 30.0]], RING_TONE)
	rim = _bevel(rim, z + 1.4, r, [[0.0, 0.0, 0.0], [0.2, 0.0, 0.0]], RING_TONE)
	rim = _bevel(rim, z + 1.4, r, [[0.0, 0.0, -55.0], [0.1, -1.2, -55.0]], WELL_TONE)
	_face(rim, z + 0.2, WELL_TONE)
	var screw := clear * 0.16
	for side: float in [-1.0, 1.0]:
		var at := middle + Vector2(0.0, side * (r + screw * 2.4))
		var fits := true
		for p in _round(at, screw * 1.6):
			fits = fits and Geometry2D.is_point_in_polygon(p, panel)
		if fits:
			var head := _bevel(_round(at, screw), z, screw, [[0.0, 0.0, 60.0], [0.3, 0.8, 30.0]], RING_TONE)
			_face(head, z + 0.8, BEVEL_TONE)


static func _round(middle: Vector2, r: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for k in ROUND:
		out.append(middle + Vector2.from_angle(TAU * k / ROUND) * r)
	return out


## [param loop] as [constant PANEL_POINTS] points an even way apart, so a bevel can move each one inward.
static func _resampled(loop: PackedVector2Array) -> PackedVector2Array:
	var length := 0.0
	for k in loop.size():
		length += loop[k].distance_to(loop[(k + 1) % loop.size()])
	var step := length / PANEL_POINTS
	var out := PackedVector2Array()
	var due := 0.0
	for k in loop.size():
		var a := loop[k]
		var b := loop[(k + 1) % loop.size()]
		var side := a.distance_to(b)
		while due < side and out.size() < PANEL_POINTS:
			out.append(a.lerp(b, due / side))
			due += step
		due -= side
	return out


## Walls from [param loop] through [param steps] ([inward share of [param unit], height mm, normal's outward lean]); returns the last loop.
func _bevel(loop: PackedVector2Array, z: float, unit: float, steps: Array, tone: Color) -> PackedVector2Array:
	var count := loop.size()
	var last := loop
	for s in steps.size():
		var step: Array = steps[s]
		var lean := deg_to_rad(float(step[2]))
		var moved := PackedVector2Array()
		for k in count:
			var along := (loop[(k + 1) % count] - loop[(k + count - 1) % count]).normalized()
			var out := Vector2(along.y, -along.x)
			moved.append(loop[k] - out * float(step[0]) * unit)
			_point(moved[k], z + float(step[1]), Vector3(out.x * sin(lean), out.y * sin(lean), cos(lean)), tone)
		if s > 0:
			var base := _points.size() - count * 2
			for k in count:
				var a := base + k
				var b := base + (k + 1) % count
				_index.append_array(PackedInt32Array([a, a + count, b, b, a + count, b + count]))
		last = moved
	return last


func _face(loop: PackedVector2Array, z: float, tone: Color) -> void:
	var base := _points.size()
	for p in loop:
		_point(p, z, Vector3.BACK, tone)
	var tris := Geometry2D.triangulate_polygon(loop)
	for t in range(0, tris.size() - 2, 3):
		var turn := (loop[tris[t + 1]] - loop[tris[t]]).cross(loop[tris[t + 2]] - loop[tris[t]])
		_index.append_array(PackedInt32Array([base + tris[t], base + tris[t + (2 if turn > 0.0 else 1)], base + tris[t + (1 if turn > 0.0 else 2)]]))


func _point(p: Vector2, z: float, normal: Vector3, tone: Color) -> void:
	_points.append(Vector3(p.x, p.y, z) / MM)
	_normals.append(normal)
	_colours.append(tone)
