extends Node3D

## Headless suite for the third-person support hand: a real humanoid figure holds each weapon, and its left palm
## (PALM_SEAT of the way from the wrist to the middle knuckle) ends within REACH of the gun's support grip point, the point the figure was told to reach.
## Run: godot --headless --path . res://examples/aw_selftest_tp_support.tscn

const CarryClass := preload("res://addons/fc_weapons/view/aw_carry_class.gd")
const STEP := 1.0 / 60.0
const REACH := 0.06
const CHOKE := 0.25
const FRAMES := 60
## The support palm is this near the drawn mesh itself: REACH only holds the hand to the point it was
## sent, and a written point in the hollow of a frame passes it with the hand in mid-air (the minigun, 7 cm).
const ON_GUN := 0.04
## The guns whose third-person pistol grip is held to the right palm (`world_offset` rows).
const GRIPPED: Array[StringName] = [&"shotgun", &"sniper", &"lmg", &"pistol", &"revolver", &"derringer"]
## The knife and the thrown items sit in one hand, so the right palm is on them this closely: off the handle or the
## body by more and the item reads as floating beside the fingers.
const IN_HAND := 0.015
## A thrown item's body fills the hand instead: the palm point is a joint, and the drawn chibi hand's face is 4.2 cm out
## from it (hand bones scaled 1.7), so 1.5 cm held the body 3 cm inside the hand. Past this it is off the fingers.
const IN_PALM := 0.035
const LOOSE: Array[StringName] = [&"knife", &"frag", &"sticky", &"flash", &"smoke", &"incendiary"]
## Sidearms are held two-handed in third person: a one-handed pistol reads as a stray hand off the gun.
const TWO_HANDED := [&"pistol", &"machine_pistol"]

var _checks := 0
var _failures := 0
## The last measure's left palm to the nearest drawn triangle of the gun.
var _palm_gap := 0.0
## The last measure's right (grip) palm to the nearest drawn triangle of the gun.
var _grip_gap := 0.0
## How far under the gun's highest point the last measure's left palm was.
var _under_top := 0.0
## The minigun's top handle is its highest point and the chibi hand stands well above its own palm: a palm nearer the
## top than this (0.20 m did) puts the fingers over the handle.
const UNDER_HANDLE := 0.22
## The share of the last measure's gun surface the drawn avatar leaves in sight, over its two sides and from above.
var _shown := 0.0
## A sidearm must show this much of itself past the hand: the derringer at its model's size sat inside the fist,
## invisible to everyone but its holder.
const SHOWN := 0.2
## Points of the gun's surface asked about, spread by area, and how far each looks for something in the way.
const SAMPLES := 200
const LOOK := 0.3

func _ready() -> void:
	print("fc-weapons third-person support-hand self-test")
	AwAttachmentPack.register_art()
	AwWeaponPose.breathing = false
	var ids: Array = AwWeaponArt.WEAPONS.keys()
	ids.sort()
	var seen := 0
	var held_seen := 0
	var off_gun := {}
	var off_grip := {}
	for id: StringName in ids:
		var got: Vector2 = await _measure(id)
		if got.x >= 0.0:
			held_seen += 1
			if _palm_gap > ON_GUN:
				off_gun[id] = snappedf(_palm_gap, 0.001)
			if GRIPPED.has(id) and _grip_gap > ON_GUN:
				off_grip[id] = snappedf(_grip_gap, 0.001)
		if id == &"minigun":
			_check("minigun: the left palm is under the top handle (%.3f m below the gun's top)" % _under_top, _under_top >= UNDER_HANDLE)
		if id == &"derringer" or id == &"pistol" or id == &"revolver":
			_check("%s: %.0f%% of the gun or more is in sight past the avatar (%.0f%%)" % [id, SHOWN * 100.0, _shown * 100.0], _shown >= SHOWN)
		if TWO_HANDED.has(id):
			# Dressed as the game dresses a sidearm (AwPackSource: the pistol base, then the row), not the rifle base _measure uses.
			var real := AwWeaponArtTable.pistol()
			AwArtDress.apply(real, AwWeaponArt.row_of(id))
			var two := real.hands == 2 or (real.hands == 0 and AwWeaponArtTable.pose_two_handed(real.pose))
			_check("%s: held two-handed in third person (hands %d, pose %s)" % [id, real.hands, real.pose], two)
		if got.x < 0.0:
			continue
		seen += 1
		_check("%s: left palm within %.0f cm of the grip point it was sent (%.1f cm)" % [id, REACH * 100.0, got.x * 100.0], got.x <= REACH)
		_check("%s: the hand is within %.0f cm of the written fore-end (%.0f cm back)" % [id, CHOKE * 100.0, got.y * 100.0], got.y <= CHOKE)
	_check("the support palm on each of the %d guns is within %.0f cm of the gun's mesh (off: %s)" % [held_seen, ON_GUN * 100.0, off_gun],
		held_seen > 10 and off_gun.is_empty())
	_check("the grip palm on the long guns and sidearms %s is within %.0f cm of the gun's mesh (off: %s)" % [GRIPPED, ON_GUN * 100.0, off_grip],
		off_grip.is_empty())
	for id: StringName in LOOSE:
		var got: Vector2 = await _measure_loose(id)
		var reach := IN_HAND if id == &"knife" else IN_PALM
		_check("%s: the right palm is within %.1f cm of its mesh (%.1f cm)" % [id, reach * 100.0, got.x * 100.0], got.x <= reach)
		if got.y >= 0.0:
			_check("%s: its grip point is within %.1f cm of the right palm (%.1f cm)" % [id, IN_HAND * 100.0, got.y * 100.0], got.y <= IN_HAND)
	for id: StringName in ids:
		var art := AwWeaponVisual.make(id)
		AwArtDress.apply(art, AwWeaponArt.row_of(id))
		var kind: Variant = CarryClass.of(art)
		if kind == &"sniper" or kind == &"launcher":
			for optic: StringName in ([&"", &"scope_6x", &"prism_3x"] if kind == &"sniper" else [&""]):
				var hits: int = await _face_hits(id, optic)
				_check("%s %s: neither the gun nor its sight goes through the avatar's head (%d crossing edges)" % [id, optic, hits], hits == 0)
	_check("some weapons were measured (%d)" % seen, seen > 10)
	print("")
	await _check_fittings()
	print("%d checks, %d failed" % [_checks, _failures])
	print("RESULT: %s" % ("PASS" if _failures == 0 else "FAIL"))
	get_tree().quit(0 if _failures == 0 else 1)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("  %s %s" % ["ok  " if ok else "FAIL", label])


## Distance from the figure's left fingertip to the support grip point after holding [param id] for a second (a process frame between steps, so the hand mount follows the posed skeleton: without it the mount lags at the hip and every distance is fiction); -1 for a weapon with
## no support hand (one-handed) or no model: x is the fingertip's miss of the point the figure was sent, y how far that point was pulled off the written one.
func _measure(id: StringName) -> Vector2:
	var row := AwWeaponArt.row_of(id)
	var art := AwWeaponArtTable.rifle()
	art.id = id
	AwArtDress.apply(art, row)
	var fig := GSHumanoidFigure.new()
	add_child(fig)
	fig.build(GSHumanoidLook.stock(1), 1.8)
	fig.set_hold(GSHumanoidFigure.Hold.GUN)
	var held := AwWorldModel.new()
	held._own_tick = true
	held.attach_to(fig)
	held.equip(art)
	held.set_ticking(false)
	held.set_process(false)
	var result := Vector2(-1.0, 0.0)
	for _i in FRAMES:
		held.advance(STEP)
		fig.animate(0.0, STEP)
		await get_tree().process_frame
	if held._two_art:
		var sk := fig.skeleton()
		var wrist := sk.find_bone("Middle1.L")
		if wrist >= 0:
			var at := _palm(sk, "Middle1.L")
			result = Vector2(at.distance_to(fig.support_point), fig.support_point.distance_to(held._support_world()))
			var tris := _triangles(held._weapon)
			_palm_gap = _gap(tris, at)
			var top := -INF
			for p: Vector3 in tris:
				top = maxf(top, p.y)
			_under_top = top - at.y
			_grip_gap = _gap(tris, _palm(sk, "Middle1.R"))
			_shown = _seen(tris, _drawn(fig, tris), held._weapon.global_transform.basis)
	fig.free()
	return result


## A knife or thrown item dressed and held as the game does it (AwPackSource's knife or frag base, the melee or empty
## figure hold): x is the right palm to the drawn mesh, y the right palm to its grip point, -1 when its row has none.
func _measure_loose(id: StringName) -> Vector2:
	var melee := id == &"knife"
	var art: AwWeaponVisual = AwWeaponArtTable.knife() if melee else AwWeaponArtTable.frag()
	art.id = id
	AwArtDress.apply(art, AwWeaponArt.row_of(id))
	var fig := GSHumanoidFigure.new()
	add_child(fig)
	fig.build(GSHumanoidLook.stock(1), 1.8)
	fig.set_hold(GSHumanoidFigure.Hold.MELEE if melee else GSHumanoidFigure.Hold.NONE)
	var held := AwWorldModel.new()
	held._own_tick = true
	held.attach_to(fig)
	held.equip(art)
	held.set_ticking(false)
	held.set_process(false)
	for _i in FRAMES:
		held.advance(STEP)
		fig.animate(0.0, STEP)
		await get_tree().process_frame
	var palm := _palm(fig.skeleton(), "Middle1.R")
	var weapon: Node3D = held._weapon
	var grip := palm.distance_to(weapon.global_transform * art.grip_socket) if art.grip_socket.is_finite() else -1.0
	var result := Vector2(_gap(_triangles(weapon), palm), grip)
	fig.free()
	return result


## How many edges of the gun go through the avatar's head, and of the head through the gun, after holding [param id] as
## the game dresses it; [param style] stands in for the class's stock carry (to try numbers).
func _face_hits(id: StringName, optic: StringName = &"", style: GSHumanoidCarry = null) -> int:
	var art := AwWeaponVisual.make(id)
	AwArtDress.apply(art, AwWeaponArt.row_of(id))
	var fig := GSHumanoidFigure.new()
	add_child(fig)
	fig.build(GSHumanoidLook.stock(1), 1.8)
	fig.set_hold(GSHumanoidFigure.Hold.GUN)
	if style != null:
		fig.carry.class_styles[style.id] = style
	var held := AwWorldModel.new()
	held._own_tick = true
	held.attach_to(fig)
	held.equip(art)
	held.set_ticking(false)
	held.set_process(false)
	for _i in FRAMES:
		held.advance(STEP)
		fig.animate(0.0, STEP)
		await get_tree().process_frame
	if optic != &"":
		var fit := GSWeaponFitting.make(id)
		fit.fit(&"optic", optic)
		held.set_fitting(fit)
		for _i in 4:
			held.advance(STEP)
			fig.animate(0.0, STEP)
			await get_tree().process_frame
	var gun := _triangles(held._weapon)
	var head := _head(fig)
	assert(not head.is_empty(), "the avatar has no head triangles")
	var hits := _crossings(gun, head) + _crossings(head, gun) if not head.is_empty() else -1
	fig.free()
	return hits


## [param id] held with [param attachment] on [param mount].
func _fitted(id: StringName, mount: StringName, attachment: StringName) -> Array:
	var art := AwWeaponVisual.make(id)
	AwArtDress.apply(art, AwWeaponArt.row_of(id))
	var fig := GSHumanoidFigure.new()
	add_child(fig)
	fig.build(GSHumanoidLook.stock(1), 1.8)
	fig.set_hold(GSHumanoidFigure.Hold.GUN)
	var held := AwWorldModel.new()
	held._own_tick = true
	held.attach_to(fig)
	held.equip(art)
	held.set_ticking(false)
	held.set_process(false)
	var fit := GSWeaponFitting.make(id)
	fit.fit(mount, attachment)
	held.set_fitting(fit)
	for _i in FRAMES:
		held.advance(STEP)
		fig.animate(0.0, STEP)
		await get_tree().process_frame
	return [fig, held]


func _check_fittings() -> void:
	var made: Array = await _fitted(&"rifle", &"underbarrel", &"vertical_grip")
	var fig: GSHumanoidFigure = made[0]
	var held: AwWorldModel = made[1]
	var part := _triangles(held._weapon.find_child("socket_underbarrel", true, false))
	var gap := _gap(part, _palm(fig.skeleton(), "Middle1.L"))
	_check("rifle: the left hand is on the fitted foregrip (%.3f m off)" % gap, gap <= REACH)
	var own := held._support_local
	held.set_fitting(GSWeaponFitting.make(&"rifle"))
	_check("rifle: without the foregrip the support point goes back to the gun's own", held._support_local != own)
	var lifted := 0
	var flat := 0
	held.set_fitting(_fitting_of(&"rifle", &"optic", &"prism_3x"))
	for mi: MeshInstance3D in held._weapon.find_child("socket_optic", true, false).find_children("*", "MeshInstance3D", true, false):
		for surface in mi.mesh.get_surface_count():
			var drawn := mi.get_surface_override_material(surface) as BaseMaterial3D
			if drawn != null and drawn.has_meta(&"src"):
				if drawn.detail_enabled:
					lifted += 1
				else:
					flat += 1
	_check("rifle: a fitted sight is lifted off the seat tone, not flat black (%d surfaces lifted, %d flat)" % [lifted, flat], lifted > 0 and flat == 0)
	fig.free()


static func _fitting_of(id: StringName, mount: StringName, attachment: StringName) -> GSWeaponFitting:
	var fit := GSWeaponFitting.make(id)
	fit.fit(mount, attachment)
	return fit


## The drawn triangles skinned wholly to the head bone and what hangs from it.
static func _head(fig: GSHumanoidFigure) -> PackedVector3Array:
	var sk := fig.skeleton()
	var head := sk.find_bone("Head")
	var all := _drawn(fig, PackedVector3Array([sk.global_transform * sk.get_bone_global_pose(head).origin]), head)
	return all


## How many edges of [param a]'s triangles pass through a triangle of [param b].
static func _crossings(a: PackedVector3Array, b: PackedVector3Array) -> int:
	var tree := TriangleMesh.new()
	tree.create_from_faces(b)
	var hits := 0
	for i in range(0, a.size(), 3):
		for k in 3:
			if not tree.intersect_segment(a[i + k], a[i + (k + 1) % 3]).is_empty():
				hits += 1
	return hits


## Where [param bone]'s hand holds: the figure seats the palm, not the wrist, on a grip point (gs-player-char API 108:
## PALM_SEAT of the way from the wrist to the middle knuckle).
static func _palm(sk: Skeleton3D, bone: String) -> Vector3:
	var wrist := sk.find_bone(bone)
	var knuckle := sk.get_bone_children(wrist)[0]
	return (sk.global_transform * sk.get_bone_global_pose(wrist).origin).lerp(
		sk.global_transform * sk.get_bone_global_pose(knuckle).origin, GSHumanoidFigure.PALM_SEAT)


static func _triangles(weapon: Node3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	for mi: MeshInstance3D in weapon.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		for p: Vector3 in mi.mesh.get_faces():
			out.append(mi.global_transform * p)
	return out


## The avatar's skinned triangles, as posed, that come near enough [param gun] to stand in front of it.
static func _drawn(fig: GSHumanoidFigure, gun: PackedVector3Array, under: int = -1) -> PackedVector3Array:
	var sk := fig.skeleton()
	var near := AABB(gun[0], Vector3.ZERO)
	for p: Vector3 in gun:
		near = near.expand(p)
	near = near.grow(LOOK if under < 0 else 10.0)
	var out := PackedVector3Array()
	for mi: MeshInstance3D in fig.find_children("*", "MeshInstance3D", true, false):
		if mi.skin == null or not mi.is_visible_in_tree():
			continue
		for surface in mi.mesh.get_surface_count():
			var data := mi.mesh.surface_get_arrays(surface)
			var verts: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = data[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = data[Mesh.ARRAY_WEIGHTS]
			var per := bones.size() / maxi(verts.size(), 1)
			var posed := PackedVector3Array()
			posed.resize(verts.size())
			var inside := PackedByteArray()
			inside.resize(verts.size())
			inside.fill(1)
			for v in verts.size():
				var sum := Vector3.ZERO
				for k in per:
					var weight := weights[v * per + k]
					if weight <= 0.0:
						continue
					var bind := bones[v * per + k]
					var bone := mi.skin.get_bind_bone(bind)
					if bone < 0:
						bone = sk.find_bone(mi.skin.get_bind_name(bind))
					if under >= 0 and weight > 0.5:
						var up := bone
						while up >= 0 and up != under:
							up = sk.get_bone_parent(up)
						inside[v] = 2 if up == under else 1
					sum += weight * (sk.get_bone_global_pose(bone) * mi.skin.get_bind_pose(bind) * verts[v])
				posed[v] = sk.global_transform * sum
			var order: PackedInt32Array = data[Mesh.ARRAY_INDEX] if data[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(verts.size()))
			for i in range(0, order.size(), 3):
				var a := posed[order[i]]
				var b := posed[order[i + 1]]
				var c := posed[order[i + 2]]
				if under >= 0 and (inside[order[i]] != 2 or inside[order[i + 1]] != 2 or inside[order[i + 2]] != 2):
					continue
				if near.intersects(AABB(a, Vector3.ZERO).expand(b).expand(c).grow(0.001)):
					out.append_array([a, b, c])
	return out


## The share of [param gun]'s surface with nothing of [param body] between it and a viewer on either side or above,
## along [param axes]' X and Y.
static func _seen(gun: PackedVector3Array, body: PackedVector3Array, axes: Basis) -> float:
	var total := 0.0
	for i in range(0, gun.size(), 3):
		total += (gun[i + 1] - gun[i]).cross(gun[i + 2] - gun[i]).length()
	var side := axes.x.normalized() * LOOK
	var views: Array[Vector3] = [side, -side, axes.y.normalized() * LOOK]
	var step := total / SAMPLES
	var next := step * 0.5
	var run := 0.0
	var asked := 0
	var seen := 0
	for i in range(0, gun.size(), 3):
		run += (gun[i + 1] - gun[i]).cross(gun[i + 2] - gun[i]).length()
		while run > next:
			next += step
			var from := (gun[i] + gun[i + 1] + gun[i + 2]) / 3.0
			for view: Vector3 in views:
				asked += 1
				seen += 0 if _blocked(from, from + view, body) else 1
	print("    in sight %d of %d rays past %d triangles" % [seen, asked, body.size() / 3])
	return float(seen) / asked if asked > 0 else 0.0


static func _blocked(from: Vector3, to: Vector3, body: PackedVector3Array) -> bool:
	for i in range(0, body.size(), 3):
		if Geometry3D.segment_intersects_triangle(from, to, body[i], body[i + 1], body[i + 2]) != null:
			return true
	return false


static func _gap(tris: PackedVector3Array, p: Vector3) -> float:
	var best := INF
	for i in range(0, tris.size(), 3):
		var a := tris[i]
		var b := tris[i + 1]
		var c := tris[i + 2]
		var n := (b - a).cross(c - a).normalized()
		var q := p - n * n.dot(p - a)
		var side := signf((b - a).cross(q - a).dot(n))
		if side != 0.0 and side == signf((c - b).cross(q - b).dot(n)) and side == signf((a - c).cross(q - c).dot(n)):
			best = minf(best, p.distance_to(q))
		else:
			for e: Array in [[a, b], [b, c], [c, a]]:
				best = minf(best, p.distance_to(Geometry3D.get_closest_point_to_segment(p, e[0], e[1])))
	return best
