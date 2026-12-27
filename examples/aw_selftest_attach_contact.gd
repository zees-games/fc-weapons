extends RefCounted

## Every gun x mount of AwAttachmentSockets against the gun's own surface: the socket is where the part touches, so a socket
## off the surface hangs its part in the air or buries it, though the part's bounds still overlap some other piece of the gun
## (a foregrip on the magazine's tip, a laser beside the slide). Used by aw_selftest_attach_visible.gd. Gun space: muzzle -Z.

## Spacing of the surface samples (metres).
const STEP := 0.004
## The slice of a footprint along the barrel; the median of the slices' tops or bottoms ignores a stud or a sight.
const SLICE := 0.005


## One line per socket of [param model_path]'s gun that is off its surface.
static func off_surface(model_path: String) -> PackedStringArray:
	var out := PackedStringArray()
	var gun := AwModelCache.instantiate(model_path)
	if gun == null:
		out.append("%s: no model" % model_path)
		return out
	var row: Dictionary = AwAttachmentSockets.SOCKETS.get(AwAttachmentSockets.model_key(model_path), {})
	var skip: Array = row.get("replaces", [])
	var mag_name := str(row.get("mag", ""))
	var body := PackedVector3Array()
	var mag := PackedVector3Array()
	for mesh: MeshInstance3D in gun.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null or skip.has(String(mesh.name)):
			continue
		_sample(mesh, gun, mag if _under(mesh, gun, mag_name) else body)
	gun.free()
	for mount: StringName in AwAttachmentSockets.mounts_of(model_path):
		if not row.has(String(mount)):
			continue  # A bare mount: its parts only change numbers.
		var at: Vector3 = row[String(mount)]
		var why := ""
		match mount:
			&"optic":
				why = _band("over the gun's top", at.y - _edge(body, at, 0.03, 1.0), -0.012, 0.008)
			&"underbarrel":
				why = _band("over the gun's underside", _edge(body, at, 0.02, -1.0) - at.y, -0.010, 0.008)
			&"side":
				why = _band("out from the gun's side", at.x - _side(body, at), -0.010, 0.008)
			&"muzzle":
				why = _muzzle(body, at)
			&"magazine":
				why = _floorplate(mag, at, deg_to_rad(float(row.get("magazine_tilt", 0.0))), float(row.get("mag_loop", 0.0)))
		if why != "":
			out.append("%s/%s: %s" % [AwAttachmentSockets.model_key(model_path), mount, why])
	return out


static func _band(what: String, gap: float, low: float, high: float) -> String:
	return "" if gap >= low and gap <= high else "socket %.3f m %s" % [gap, what]


## The median over the slices within [param half] of [param at] of the gun's furthest point up ([param up] 1) or down (-1)
## in the column over it; INF when the column is empty.
static func _edge(points: PackedVector3Array, at: Vector3, half: float, up: float) -> float:
	var slices: Dictionary[int, float] = {}
	for p in points:
		if absf(p.x - at.x) < 0.012 and absf(p.z - at.z) < half:
			var k := floori((p.z - at.z) / SLICE)
			slices[k] = maxf(slices.get(k, -INF), p.y * up)
	if slices.is_empty():
		return INF
	var tops: Array[float] = slices.values()
	tops.sort()
	return tops[tops.size() >> 1] * up


static func _side(points: PackedVector3Array, at: Vector3) -> float:
	var most := -INF
	for p in points:
		if absf(p.y - at.y) < 0.008 and absf(p.z - at.z) < 0.015:
			most = maxf(most, p.x)
	return most


## The barrel ends at the socket and the socket is on its axis.
static func _muzzle(points: PackedVector3Array, at: Vector3) -> String:
	var near := PackedVector3Array()
	var tip := INF
	for p in points:
		if absf(p.x - at.x) < 0.015 and absf(p.y - at.y) < 0.015:
			near.append(p)
			tip = minf(tip, p.z)
	if near.is_empty():
		return "no barrel at the socket"
	var box := AABB(Vector3(at.x, at.y, tip), Vector3.ZERO)
	var first := true
	for p in near:
		if p.z < tip + 0.015:
			box = AABB(p, Vector3.ZERO) if first else box.expand(p)
			first = false
	var off := Vector2(box.get_center().x - at.x, box.get_center().y - at.y).length()
	if absf(tip - at.z) > 0.01 or off > 0.006:
		return "barrel tip at z %.3f, %.3f m off its axis" % [tip, off]
	return ""


## The socket is on the magazine's lower face: a point of it there, and none far below along the floorplate's normal
## (past [param loop], the row's pull loop, which the extension encloses).
static func _floorplate(points: PackedVector3Array, at: Vector3, tilt: float, loop: float) -> String:
	var down := Basis(Vector3.RIGHT, tilt) * Vector3.DOWN
	var nearest := INF
	var below := -INF
	for p in points:
		nearest = minf(nearest, p.distance_to(at))
		if absf(p.z - at.z) < 0.02:
			below = maxf(below, (p - at).dot(down))
	below -= loop
	if nearest > 0.015 or absf(below) > 0.012:
		return "socket off the magazine's floorplate (nearest %.3f m, magazine %.3f m past it)" % [nearest, below]
	return ""


static func _under(mesh: Node, gun: Node, name: String) -> bool:
	var up := mesh
	while up != null and up != gun:
		if String(up.name) == name:
			return true
		up = up.get_parent()
	return false


static func _sample(mesh: MeshInstance3D, gun: Node3D, out: PackedVector3Array) -> void:
	var xf := Transform3D.IDENTITY
	var up: Node = mesh
	while up != null and up != gun:
		if up is Node3D:
			xf = (up as Node3D).transform * xf
		up = up.get_parent()
	var faces := mesh.mesh.get_faces()
	for t in range(0, faces.size() - 2, 3):
		var a := xf * faces[t]
		var b := xf * faces[t + 1]
		var c := xf * faces[t + 2]
		var steps := clampi(ceili(maxf(maxf(a.distance_to(b), a.distance_to(c)), b.distance_to(c)) / STEP), 1, 64)
		for i in steps + 1:
			for j in steps + 1 - i:
				out.append(a + (b - a) * (float(i) / steps) + (c - a) * (float(j) / steps))
