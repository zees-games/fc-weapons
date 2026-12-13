extends RefCounted

## The suite's revolver mesh section: the handle is short enough that the firing hand covers it, and the cylinder is fluted.
## Both read from the model's own vertices, so a re-baked glb cannot quietly bring back the long handle or the plain drum.
## Reports through the suite's `_check`.

## How far the butt may hang below the model's origin (the grip), metres: the long handle (0.073 m) drew 1.54 knuckle spans of
## grip on screen against the hand's 1.40 (FC judge, headless_viewarms grip-per-hand, 2026-12-13).
const GRIP_DROP_MAX := 0.060
## Where the flutes are looked for: z along the cylinder's smooth front section (model space, -Z is the muzzle).
const FLUTE_Z := -0.060
## How far below the drum's outer radius a flute's floor must sit, metres, and how many flutes there must be.
const FLUTE_DEPTH_MIN := 0.002
const FLUTES_MIN := 6
const FLUTE_STEP_DEG := 2

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._begin("revolver mesh: handle at most %.3f m below the grip, at least %d cylinder flutes %.1f mm deep" % [GRIP_DROP_MAX, FLUTES_MIN, FLUTE_DEPTH_MIN * 1000.0])
	var row: Dictionary = AwWeaponArt.weapon_rows("")[&"revolver"]
	var root := (load(str(row["model"])) as PackedScene).instantiate() as Node3D
	var body := _mesh(root, Transform3D.IDENTITY, "body")
	var cyl := _mesh(root, Transform3D.IDENTITY, "cylinder")
	root.free()
	var low := INF
	for p: Vector3 in body:
		low = minf(low, p.y)
	suite._check("revolver: butt %.4f m below the grip, at most %.3f" % [-low, GRIP_DROP_MAX], body.size() > 0 and -low <= GRIP_DROP_MAX)
	var surface := _surface(cyl)
	var outer := 0.0
	var inner := INF
	for r in surface:
		outer = maxf(outer, r)
		inner = minf(inner, r)
	var flutes := _flutes(surface, outer - FLUTE_DEPTH_MIN)
	suite._check("revolver: %d cylinder flutes at least %.1f mm deep at z %.3f (surface r %.1f-%.1f mm), want %d" % [flutes, FLUTE_DEPTH_MIN * 1000.0, FLUTE_Z, inner * 1000.0, outer * 1000.0, FLUTES_MIN], flutes >= FLUTES_MIN)
	suite._end()


## The named mesh's triangles (three vertices each), in the model's frame.
func _mesh(n: Node, parent: Transform3D, want: String) -> PackedVector3Array:
	var t := parent
	if n is Node3D:
		t = parent * (n as Node3D).transform
	var mi := n as MeshInstance3D
	if mi != null and mi.mesh != null and String(n.name) == want:
		var out := PackedVector3Array()
		for s in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			if idx.is_empty():
				for p in v:
					out.append(t * p)
			for i in idx:
				out.append(t * v[i])
		return out
	for c in n.get_children():
		var got := _mesh(c, t, want)
		if not got.is_empty():
			return got
	return PackedVector3Array()


## The drum's outer surface at FLUTE_Z, one radius per FLUTE_STEP_DEG: the mesh is sliced at FLUTE_Z into 2D segments, and a ray
## from the axis (the mesh's box centre) takes the outermost segment it crosses; 0 where it crosses none. Plain floats with a
## little slack at the segment ends: Geometry3D's float32 ray test slips through the seams between facets and finds the bore.
func _surface(tris: PackedVector3Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	if tris.is_empty():
		return out
	var box := AABB(tris[0], Vector3.ZERO)
	for p in tris:
		box = box.expand(p)
	var cx := box.get_center().x
	var cy := box.get_center().y
	var seg := PackedFloat64Array()
	for i in range(0, tris.size(), 3):
		var cut := PackedFloat64Array()
		for e in 3:
			var p := tris[i + e]
			var q := tris[i + (e + 1) % 3]
			if (p.z - FLUTE_Z) * (q.z - FLUTE_Z) <= 0.0 and p.z != q.z:
				var t := (FLUTE_Z - p.z) / (q.z - p.z)
				cut.append(p.x + (q.x - p.x) * t - cx)
				cut.append(p.y + (q.y - p.y) * t - cy)
		if cut.size() >= 4:
			seg.append_array(cut.slice(0, 4))
	for k in range(0, 360, FLUTE_STEP_DEG):
		var dx := cos(deg_to_rad(k))
		var dy := sin(deg_to_rad(k))
		var r := 0.0
		for i in range(0, seg.size(), 4):
			var ex := seg[i + 2] - seg[i]
			var ey := seg[i + 3] - seg[i + 1]
			var den := dx * ey - dy * ex
			if absf(den) < 1e-12:
				continue
			var s := (dy * seg[i] - dx * seg[i + 1]) / den
			var t := (seg[i] * ey - seg[i + 1] * ex) / den
			if s >= -1e-6 and s <= 1.0 + 1e-6 and t > 0.0:
				r = maxf(r, t)
		out.append(r)
	return out


## Counts the flutes round the drum: runs of surface radii at or under `floor_r` (a miss is no flute).
func _flutes(surface: PackedFloat32Array, floor_r: float) -> int:
	var n := surface.size()
	var runs := 0
	for k in n:
		var deep := surface[k] > 0.0 and surface[k] <= floor_r
		var before := surface[(k - 1 + n) % n] > 0.0 and surface[(k - 1 + n) % n] <= floor_r
		if deep and not before:
			runs += 1
	if runs == 0 and n > 0 and surface[0] > 0.0 and surface[0] <= floor_r:
		runs = 1
	return runs
