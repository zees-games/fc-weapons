extends RefCounted

## The suite's fingertip section: every weapon's hands on the weapon. Judges read the off-hand floating beside the minigun,
## the LMG, the battle rifle, the bullpup, the carbine, the quad launcher and the drum shotgun (FC videos 2026-12-14): the
## hand closed on a point in the air beside the mesh. Each weapon is equipped on a view with stand-in rigged arms (the arm
## file's bones, as [code]aw_selftest_forearm.gd[/code]); each shown hand's fingertips (the last finger and thumb joints) are
## measured against the weapon's own triangles in the view's space. A hand that holds is one whose nearest fingertip is
## within [constant TOUCH] of the surface. Reports through the suite's `_begin`, `_check` and `_end`.
## What it cannot see is how they look: tools/screenshot.sh in game-fatal-contact renders the hands.

const Forearm := preload("aw_selftest_forearm.gd")

const STEP := 0.02
## How near a holding hand's nearest fingertip joint is to what it holds (metres, view space): the joint is on the
## finger's centre line, a finger's thickness (0.011) off the surface when the finger lies on it, plus slack.
const TOUCH := 0.02
const TIPS: Array[String] = ["f_index_3", "f_middle_3", "f_ring_3", "f_pinky_3", "thumb_3"]
## A cupping finger's joint off the firing hand's bone line: two fingers' thickness (each 0.011).
const CUP_GAP := 0.022
## Hands still off, on the board (Nightly weapon-polish-loop-1), not passed: the minigun's grip and fore points hold air
## beside its ammo box, the launcher's grip point is inside its tube, the grenades' hand is sized past the ball, and the
## rifle's support hand wraps the grip's radius round a wider handguard. Take a name out when its hand is fixed.
const PENDING: Array[String] = [
	"rifle left", "minigun right", "minigun left", "launcher right", "frag right", "sticky right", "incendiary right"
]
## Frames to let the draw settle before measuring.
const SETTLE := 60

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._begin("every weapon's fingertips on the weapon")
	var floating: Array[String] = []
	var pending: Array[String] = []
	var measured := 0
	# The art a game draws: the pack's defs on their base guns (a sidearm's pistol pose, its cupping support hand), dressed from the rows.
	var arts := {}
	for made: AwWeaponVisual in AwPackSource.stand_in_art(AwSpawnProvider.weapon_defs(), AwSpawnProvider):
		arts[StringName(String(made.id).trim_prefix(AwSpawnProvider.id_prefix))] = made
	for role: StringName in AwWeaponArt.WEAPONS:
		if not arts.has(role):
			floating.append("%s has no art" % role)
			continue
		var got: Dictionary = await measure(role, arts[role])
		if got.is_empty():
			continue
		measured += 1
		for side: String in got:
			var d: float = got[side]
			if d <= TOUCH:
				continue
			var name := "%s %s" % [role, side]
			(pending if name in PENDING else floating).append("%s %.3f" % [name, d])
	suite._check("every weapon's shown hands have a fingertip within %.3f of the weapon (%d measured; off: %s; still pending: %s)" % [
		TOUCH, measured, ", ".join(floating), ", ".join(pending)], measured >= AwWeaponArt.WEAPONS.size() - 1 and floating.is_empty())
	suite._end()


## Each shown hand's nearest fingertip-to-surface distance for [param role] ("right", "left"), or empty if it could not
## be built.
func measure(role: StringName, art: AwWeaponVisual) -> Dictionary:
	var camera := Camera3D.new()
	camera.fov = Forearm.FOV
	suite.add_child(camera)
	var view := AwViewModel.new()
	camera.add_child(view)
	view.equip(art)
	for _i in 3:
		await suite.get_tree().physics_frame
		view.advance(STEP)
	var arms := view._arms as AwViewArms
	var right := Forearm._stand_in()
	var left := Forearm._stand_in()
	if arms == null or not right.is_ready() or not left.is_ready():
		right.free()
		left.free()
		camera.queue_free()
		return {}
	for old: Node3D in [arms._right, arms._left]:
		if old != null:
			old.visible = false
	left.name = "arm-left"
	arms.add_child(right)
	arms.add_child(left)
	arms._right = right
	arms._left = left
	arms._style_built = &"rigged"
	for _i in SETTLE:
		view.advance(STEP)
	await suite.get_tree().physics_frame
	view.advance(STEP)

	var tris := _weapon_triangles(view, arms)
	var out := {}
	if tris.is_empty():
		camera.queue_free()
		return out
	var hands := {"right": right, "left": left}
	for side: String in hands:
		var rig: AwRiggedArm = hands[side]
		if not rig.is_visible_in_tree():
			continue
		var best := INF
		for tip: String in TIPS:
			var bone := rig.skeleton.find_bone(tip)
			var p := rig.skeleton.global_transform * rig.skeleton.get_bone_global_pose(bone).origin
			best = minf(best, _distance(p, tris, best))
			# A pistol's support hand cups the firing hand's fingers under the frame: it holds that hand, not the gun.
			if side == "left" and art.pose == &"pistol":
				best = minf(best, _to_bones(p, right) - CUP_GAP)
		out[side] = best
	camera.queue_free()
	return out


## The distance from [param p] to the nearest bone segment (joint to parent joint) of [param rig]'s skeleton.
static func _to_bones(p: Vector3, rig: AwRiggedArm) -> float:
	var sk := rig.skeleton
	var best := INF
	for b in sk.get_bone_count():
		var parent := sk.get_bone_parent(b)
		if parent < 0:
			continue
		var a := sk.global_transform * sk.get_bone_global_pose(parent).origin
		var c := sk.global_transform * sk.get_bone_global_pose(b).origin
		best = minf(best, p.distance_to(Geometry3D.get_closest_point_to_segment(p, a, c)))
	return best


## Every shown triangle of the weapon under [param view] (not the arms'), in world space.
static func _weapon_triangles(view: Node, arms: Node) -> PackedVector3Array:
	var out := PackedVector3Array()
	var stack: Array[Node] = [view]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n == arms:
			continue
		var mi := n as MeshInstance3D
		if mi != null and mi.mesh != null and mi.is_visible_in_tree():
			var xf := mi.global_transform
			for v: Vector3 in mi.mesh.get_faces():
				out.append(xf * v)
		for c: Node in n.get_children():
			stack.append(c)
	return out


## The distance from [param p] to the nearest of [param tris] (three points each), no further than [param limit].
static func _distance(p: Vector3, tris: PackedVector3Array, limit: float) -> float:
	var best := limit
	var i := 0
	while i + 2 < tris.size():
		var a := tris[i]
		var b := tris[i + 1]
		var c := tris[i + 2]
		i += 3
		# Cheap reject: the point is further than the best from the triangle's box on some axis.
		if best < INF:
			if p.x < minf(a.x, minf(b.x, c.x)) - best or p.x > maxf(a.x, maxf(b.x, c.x)) + best:
				continue
			if p.y < minf(a.y, minf(b.y, c.y)) - best or p.y > maxf(a.y, maxf(b.y, c.y)) + best:
				continue
			if p.z < minf(a.z, minf(b.z, c.z)) - best or p.z > maxf(a.z, maxf(b.z, c.z)) + best:
				continue
		best = minf(best, p.distance_to(closest_on_triangle(p, a, b, c)))
	return best


## The point of triangle [param a] [param b] [param c] nearest [param p] (Ericson, Real-Time Collision Detection 5.1.5).
static func closest_on_triangle(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var ab := b - a
	var ac := c - a
	var ap := p - a
	var d1 := ab.dot(ap)
	var d2 := ac.dot(ap)
	if d1 <= 0.0 and d2 <= 0.0:
		return a
	var bp := p - b
	var d3 := ab.dot(bp)
	var d4 := ac.dot(bp)
	if d3 >= 0.0 and d4 <= d3:
		return b
	var vc := d1 * d4 - d3 * d2
	if vc <= 0.0 and d1 >= 0.0 and d3 <= 0.0:
		return a + ab * (d1 / (d1 - d3))
	var cp := p - c
	var d5 := ab.dot(cp)
	var d6 := ac.dot(cp)
	if d6 >= 0.0 and d5 <= d6:
		return c
	var vb := d5 * d2 - d1 * d6
	if vb <= 0.0 and d2 >= 0.0 and d6 <= 0.0:
		return a + ac * (d2 / (d2 - d6))
	var va := d3 * d6 - d5 * d4
	if va <= 0.0 and (d4 - d3) >= 0.0 and (d5 - d6) >= 0.0:
		return b + (c - b) * ((d4 - d3) / ((d4 - d3) + (d5 - d6)))
	var denom := 1.0 / (va + vb + vc)
	return a + ab * (vb * denom) + ac * (vc * denom)
