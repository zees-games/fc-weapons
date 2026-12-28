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
## Guns of another class built the same way: the M590A1 model has a shoulder stock and no pistol grip.
const STOCKED: Array[StringName] = [&"m590a1"]
## Guns whose support hand closes over the firing hand, so the two are not held apart.
const BOTH_ON_THE_GRIP: Array[StringName] = [&"pistol", &"revolver", &"derringer"]
## Launchers whose two handles stand side by side under the launch unit: their hands are apart across the gun, not along it.
const SIDE_BY_SIDE: Array[StringName] = [&"javelin"]
## How far under the grip point the handle is measured again, metres: a guard's bottom bar can meet the handle right at it.
const UNDER := 0.02
## The most a trigger guard's opening may stand above the grip point, metres: any more and the hand hangs under the trigger it should pull.
const TRIGGER_ABOVE := 0.032
## How far under or over the gun's own section a carried support point may sit, metres.
const SECTION_OFF := 0.006
## The least a face covers on the side view to have an inside, square metres twice over.
const EDGE_ON := 1e-8

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._begin("grip points: each gun's hands are on its handle and its fore-end, read off the model's silhouette")
	var grips := {}
	var supports := {}
	var triggers := {}
	var guards := 0
	var measured := 0
	var carried := {}
	var carried_seen := 0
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
		if run_z.z > GRIP_OFF or (AwWeaponPack.Modern.resolve(role) not in STOCK_WRIST and role not in STOCKED and deep > HANDLE_DEEP):
			grips[role] = [grip, run_z]
		var above := guard_above(tris, grip)
		guards += int(above < INF)
		if above < INF and above > TRIGGER_ABOVE:
			triggers[role] = snappedf(above, 0.001)
		if art.world_support_grip.is_finite():
			carried_seen += 1
			var gap := off_side(tris, Vector2(art.world_support_grip.z, art.world_support_grip.y))
			if gap > SUPPORT_OFF:
				carried[role] = [art.world_support_grip, snappedf(gap, 0.001)]
		var fore: Vector3 = points["fore"]
		var off := off_side(tris, Vector2(fore.z, fore.y))
		var apart := absf(fore.x - grip.x) if role in SIDE_BY_SIDE else grip.z - fore.z
		if off > SUPPORT_OFF or (AwWeaponPack.Modern.resolve(role) not in BOTH_ON_THE_GRIP and apart < HANDS_APART):
			supports[role] = [fore, snappedf(off, 0.001)]
	suite._check("%d guns' grip points sit on a handle at most %.3f m deep (off: %s)" % [measured, HANDLE_DEEP, grips], measured > 15 and grips.is_empty())
	suite._check("the trigger is within the firing finger's reach, at most %.3f m above the grip point, on the %d guns whose guard shows (off: %s)" % [TRIGGER_ABOVE, guards, triggers],
		guards >= 8 and triggers.is_empty())
	suite._check("each support hand is within %.3f m of the gun and %.2f m ahead of the grip (off: %s)" % [SUPPORT_OFF, HANDS_APART, supports], supports.is_empty())
	suite._check("the %d support hands placed for third person are within %.3f m of the gun, in the model's own space (off: %s)" % [carried_seen, SUPPORT_OFF, carried],
		carried_seen >= 4 and carried.is_empty())
	_carried_all()
	suite._end()


## Every two-handed gun as another player carries it: the point its support hand is sent to is on the model at the size it is drawn, whatever the
## row leaves to the bounds, whose box a hanging magazine pulls down.
func _carried_all() -> void:
	var off := {}
	var seen := 0
	for role: StringName in AwWeaponArt.weapon_rows(""):
		var row: Dictionary = AwWeaponArt.weapon_rows("")[role]
		if str(row.get("motion", "")) != "gun" or AwWeaponPack.Modern.resolve(role) in BOTH_ON_THE_GRIP:
			continue
		var art := AwWeaponVisual.make(role)
		AwArtDress.apply(art, row)
		var held := AwWorldModel.new()
		suite.add_child(held)
		held.equip(art)
		var at := held._support_local
		if at.is_finite() and held._weapon != null:
			seen += 1
			var gap := run_at(on_end(side_triangles(held._holder, held._weapon)), at.z, at.y).z
			if gap > SECTION_OFF:
				off[role] = [at, snappedf(gap, 0.001)]
		held.free()
	suite._check("the support hand of all %d long guns carried in third person is within %.3f m of the gun right there, above or below (off: %s)" % [seen, SECTION_OFF, off],
		seen >= 12 and off.is_empty())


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


## The same silhouette stood on its end, so [method run_at] reads the runs up and down at one place along the gun.
static func on_end(tris: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in tris:
		out.append(Vector2(p.y, p.x))
	return out


## Every unbroken run of the silhouette at height [param y], front to back: (z start, z end).
static func runs_at(tris: PackedVector2Array, y: float) -> Array[Vector2]:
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
	var out: Array[Vector2] = []
	for span in spans:
		if out.is_empty() or span.x > out[-1].y + 0.001:
			out.append(span)
		else:
			out[-1].y = maxf(out[-1].y, span.y)
	return out


## The run at height [param y] nearest [param z]: its two ends, then how far off it [param z] is.
static func run_at(tris: PackedVector2Array, y: float, z: float) -> Vector3:
	var best := Vector3(0.0, 0.0, INF)
	for run in runs_at(tris, y):
		var off := maxf(maxf(run.x - z, z - run.y), 0.0)
		if off < best.z:
			best = Vector3(run.x, run.y, off)
	return best


## How far the middle of the trigger guard's opening is above [param grip], metres; INF when no closed opening shows ahead of the handle.
## Read from the receiver down: the first gap ahead of the handle that ends on a bar is the guard's, a gap still open at the bottom is not.
static func guard_above(tris: PackedVector2Array, grip: Vector3) -> float:
	const STEP := 0.003
	var top := INF
	for i in 45:
		var up := 0.09 - i * STEP
		var runs := runs_at(tris, grip.y + up)
		var gap := false
		for k in range(1, runs.size()):
			var ahead := grip.z - (runs[k - 1].y + runs[k].x) * 0.5
			gap = gap or (ahead > 0.03 and ahead < 0.12 and runs[k].x - runs[k - 1].y > 0.008)
		if gap and top == INF:
			top = up
		elif not gap and top < INF:
			var low := up + STEP
			if top - low >= 0.012:
				return (top + low) * 0.5
			top = INF
	return INF


## How far [param at] (z, y) is from the silhouette; 0 on it. A face seen edge-on has no inside, and the engine's test calls every point in its
## line inside it.
static func off_side(tris: PackedVector2Array, at: Vector2) -> float:
	var best := INF
	for i in range(0, tris.size(), 3):
		var area := absf((tris[i + 1] - tris[i]).cross(tris[i + 2] - tris[i]))
		if area > EDGE_ON and Geometry2D.point_is_inside_triangle(at, tris[i], tris[i + 1], tris[i + 2]):
			return 0.0
		for k in 3:
			best = minf(best, at.distance_to(Geometry2D.get_closest_point_to_segment(at, tris[i + k], tris[i + (k + 1) % 3])))
	return best
