extends RefCounted

## The suite's grip points section: every held gun's firing hand is on its handle and its support hand is on the gun, read off the model's own
## side silhouette. The hand rig closes wherever a row says, so a point on the stock, in the air behind the handle or on the magazine draws a good
## hand holding nothing. Reports through the suite's `_check`.

const Reach := preload("res://addons/fc_weapons/view/aw_hand_reach.gd")
## The deepest a handle is front to back at the palm, metres: a wider run at that height is a stock or a receiver.
const HANDLE_DEEP := 0.09
## How far off the silhouette a grip and a support point may sit, metres: the palm stands on the surface, not inside it.
const GRIP_OFF := 0.004
const SUPPORT_OFF := 0.03
## The least a long gun's hands stand apart along the barrel, metres.
const HANDS_APART := 0.1
## Guns held by a stock's wrist, which has no handle to measure: the point has only to lie on the gun.
const STOCK_WRIST: Array[StringName] = [&"sniper", &"marksman"]
## Guns whose support hand closes over the firing hand, so the two are not held apart.
const BOTH_ON_THE_GRIP: Array[StringName] = [&"pistol", &"revolver", &"derringer"]
## How far under the grip point the handle is measured again, metres: a guard's bottom bar can meet the handle right at it.
const UNDER := 0.02

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._begin("grip points: each gun's hands are on its handle and its fore-end, read off the model's silhouette")
	var grips := {}
	var supports := {}
	var measured := 0
	for role: StringName in AwWeaponArt.weapon_rows(""):
		var row: Dictionary = AwWeaponArt.weapon_rows("")[role]
		var art := AwWeaponVisual.make(role)
		AwArtDress.apply(art, row)
		if art == null or str(row.get("motion", "")) != "gun" or art.pose in [&"melee", &"thrown", &"fists"]:
			continue
		var holder := Node3D.new()
		var weapon := (load(str(row["model"])) as PackedScene).instantiate() as Node3D
		holder.add_child(weapon)
		var points: Dictionary = Reach.measure(art, weapon, holder)
		var tris := side_triangles(holder, weapon)
		holder.free()
		measured += 1
		var grip: Vector3 = points["grip"]
		var run_z := run_at(tris, grip.y, grip.z)
		var under := run_at(tris, grip.y - UNDER, grip.z)
		var deep := minf(run_z.y - run_z.x, under.y - under.x)
		if run_z.z > GRIP_OFF or (role not in STOCK_WRIST and deep > HANDLE_DEEP):
			grips[role] = [grip, run_z]
		var fore: Vector3 = points["fore"]
		var off := off_side(tris, Vector2(fore.z, fore.y))
		if off > SUPPORT_OFF or (role not in BOTH_ON_THE_GRIP and grip.z - fore.z < HANDS_APART):
			supports[role] = [fore, snappedf(off, 0.001)]
	suite._check("%d guns' grip points sit on a handle at most %.3f m deep (off: %s)" % [measured, HANDLE_DEEP, grips], measured > 15 and grips.is_empty())
	suite._check("each support hand is within %.3f m of the gun and %.2f m ahead of the grip (off: %s)" % [SUPPORT_OFF, HANDS_APART, supports], supports.is_empty())
	suite._end()


## Every triangle under [param weapon], drawn flat on the gun's side as (z, y) corners.
static func side_triangles(space: Node3D, weapon: Node3D) -> PackedVector2Array:
	var out := PackedVector2Array()
	for mi: MeshInstance3D in Reach.meshes(weapon):
		if mi.mesh == null:
			continue
		var to_space := Transform3D.IDENTITY
		var at: Node = mi
		while at != null and at != space:
			if at is Node3D:
				to_space = (at as Node3D).transform * to_space
			at = at.get_parent()
		for p: Vector3 in mi.mesh.get_faces():
			var q := to_space * p
			out.append(Vector2(q.z, q.y))
	return out


## The unbroken run of the silhouette at height [param y] nearest [param z]: its two ends, then how far off it [param z] is.
static func run_at(tris: PackedVector2Array, y: float, z: float) -> Vector3:
	var spans: Array[Vector2] = []
	for i in range(0, tris.size(), 3):
		var lo := INF
		var hi := -INF
		for k in 3:
			var a := tris[i + k]
			var b := tris[i + (k + 1) % 3]
			if (a.y - y) * (b.y - y) > 0.0 or is_equal_approx(a.y, b.y):
				continue
			var cross := lerpf(a.x, b.x, (y - a.y) / (b.y - a.y))
			lo = minf(lo, cross)
			hi = maxf(hi, cross)
		if hi >= lo:
			spans.append(Vector2(lo, hi))
	spans.sort()
	var best := Vector3(0.0, 0.0, INF)
	var open := Vector2(INF, -INF)
	for i in spans.size() + 1:
		if i < spans.size() and (open.x == INF or spans[i].x <= open.y + 0.001):
			open = Vector2(minf(open.x, spans[i].x), maxf(open.y, spans[i].y))
			continue
		var off := maxf(maxf(open.x - z, z - open.y), 0.0)
		if off < best.z:
			best = Vector3(open.x, open.y, off)
		if i < spans.size():
			open = spans[i]
	return best


## How far [param at] (z, y) is from the silhouette; 0 on it.
static func off_side(tris: PackedVector2Array, at: Vector2) -> float:
	var best := INF
	for i in range(0, tris.size(), 3):
		if Geometry2D.point_is_inside_triangle(at, tris[i], tris[i + 1], tris[i + 2]):
			return 0.0
		for k in 3:
			best = minf(best, at.distance_to(Geometry2D.get_closest_point_to_segment(at, tris[i + k], tris[i + (k + 1) % 3])))
	return best
