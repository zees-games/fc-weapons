extends RefCounted

## Each launcher's reload, measured in the gun's own space against the bores its model has: every round is brought in the hand from
## out of the picture, goes in along a bore, one round to a bore, and stops inside it. The same for the round a watcher sees.

## A short round is held in the fingers this far over the palm (gs-sim draws it there).
const CARRY := Vector3(0.0, 0.035, 0.0)
const Launchers := preload("aw_selftest_launchers.gd")
const STEPS := 480
## The most the palm is off the body of the round it moves, and a round off the bore it goes into (metres of the gun's own space).
const IN_HAND := 0.02
const OFF_BORE := 0.006
const OFF_ANGLE := 3.0
## A round's tail stops this near the plane of the mouth it went in by (metres); a muzzle rocket stands out by its warhead.
const AT_HOME := 0.02
## A short round is held by its base: the palm no further up it than this, or the fingers cover it.
const PALM_UP := 0.01
## How much of a carried short round's length must rise: end on, the hand hides it.
const STANDS_UP := 0.6
## How the round is carried: a short one up out of the fingers, a rocket matte.
func _held(suite: Node, id: StringName, gun: Dictionary, up_the_round: float, seen: float) -> void:
	if gun.part == &"grenade":
		suite._check("the %s's round stands out ahead of the fingers (palm %.3f m up it)" % [id, up_the_round], up_the_round <= PALM_UP)
		suite._check("the %s's carried round stands up out of the hand (%.2f up)" % [id, seen], seen >= STANDS_UP)
	else:
		suite._check("the %s's carried rocket is flat paint, not sky-bright steel (%.2f)" % [id, seen], seen == 0.0)


## How far to the right a drum launcher's muzzle points while rounds go in (the sine of its turn across the view).
const SIDE_ON := 0.5
## The seen half-angle of a wide 75 degree lens: a round first drawn inside it pops into view.
const SEEN := Vector2(1.36, 0.767)

## The bores as modelled: `axes` the middle [x, y] of each, `mouth` where they open (z), `into` which way a round goes in, `radius` the
## widest round, `home` the tail's rest from the mouth along `into`, `solid` boxes of metal a round may only cross in a bore.
const BORES := {
	&"launcher": {"mag": 1, "part": &"res://addons/fc_weapons/assets/models/pg7v_round.glb", "length": 0.43, "round": 0.03, "mouth": -0.406, "into": 1.0, "radius": 0.031, "home": 0.22,
		"axes": [Vector2(0.0, 0.0864)], "solid": [AABB(Vector3(-0.031, 0.055, -0.406), Vector3(0.062, 0.062, 0.9))]},
	&"quad_launcher": {"mag": 4, "part": &"res://addons/fc_weapons/assets/models/m74_round.glb", "length": 0.40, "round": 0.043, "mouth": 0.253, "into": -1.0, "radius": 0.031, "home": 0.0,
		"axes": [Vector2(-0.0375, 0.227), Vector2(0.0375, 0.227), Vector2(-0.0375, 0.152), Vector2(0.0375, 0.152)],
		"solid": [AABB(Vector3(-0.09, 0.08, -0.448), Vector3(0.18, 0.19, 0.70))]},
	&"grenade_launcher": {"mag": 6, "part": &"grenade", "length": 0.10, "round": 0.021, "mouth": -0.127, "into": -1.0, "radius": 0.0215, "home": 0.0,
		"axes": [Vector2(-0.0589, 0.066), Vector2(0.0, 0.1), Vector2(0.0589, 0.066), Vector2(0.0589, -0.002), Vector2(0.0, -0.036), Vector2(-0.0589, -0.002)],
		"solid": [AABB(Vector3(-0.09, -0.058, -0.324), Vector3(0.18, 0.18, 0.197)), AABB(Vector3(-0.036, -0.04, -0.126), Vector3(0.072, 0.16, 0.15))]},
}

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._begin("a launcher's rounds go into its bores, by hand")
	for id: StringName in BORES:
		_first_person(id, BORES[id])
		_third_person(id, BORES[id])
	suite._end()


func _first_person(id: StringName, gun: Dictionary) -> void:
	var camera := Camera3D.new()
	suite.add_child(camera)
	var view := AwViewModel.new()
	view.show_arms = false
	camera.add_child(view)
	view.equip(suite._dressed(id))
	for _i in 80:
		view._frame.frame(view, 0.02)
	view.on_reload_begin(0, int(gun.mag), 0.0, 3.0)
	var seq: RefCounted = view.reload_sequence()
	var tracks: Dictionary = {}
	var loose := 0.0
	var through := 0
	var popped := 0
	var bores_open := 0
	var up_the_round := 0.0
	var look := Vector2.ZERO  # gloss, steepness
	for k in range(1, STEPS):
		var f := float(k) / STEPS
		view.on_reload(f)
		view._frame.frame(view, 0.0)
		bores_open = maxi(bores_open, view.reload_parts_shown(&"open_bore"))
		var to_gun: Transform3D = view._weapon.global_transform.affine_inverse()
		# A long round goes through the fist, on the hand's own point; a short one is held in the fingers over it.
		var fist: Vector3 = seq.left_hand(f) + (Vector3.ZERO if AwMissileArt.is_rocket(gun.part) else CARRY)
		var palm: Vector3 = to_gun * view._holder.global_transform * (view._holder.transform.affine_inverse() * fist)
		for index: int in view._props._nodes:
			var node: Node3D = view._props._nodes[index]
			if not node.visible or node.get_meta(&"part", &"") != gun.part:
				continue
			var at := to_gun * node.global_transform
			var tip := at * Vector3(0.0, float(gun.length), 0.0)
			if not tracks.has(index):
				var middle := camera.global_transform.affine_inverse() * node.global_transform * Vector3(0.0, float(gun.length) * 0.5, 0.0)
				var seen := middle.z < 0.0 and absf(middle.x / middle.z) < SEEN.x and absf(middle.y / middle.z) < SEEN.y
				popped += 1 if seen else 0
			elif (tracks[index] as Transform3D).origin.distance_to(at.origin) > 0.0005:
				loose = maxf(loose, Geometry3D.get_closest_point_to_segment(palm, at.origin, tip).distance_to(palm))
				up_the_round = maxf(up_the_round, (palm - at.origin).dot(at.basis.y.normalized()))
				look.y = maxf(look.y, at.basis.y.normalized().y)
			else:
				look.x = maxf(look.x, _gloss(node))
			tracks[index] = at
			through += 1 if _crosses(at.origin, tip, gun) else 0
	var used: Dictionary = {}
	var worst := Vector4.ZERO
	var drum := view._weapon.find_child("cylinder", true, false) as Node3D if id == &"grenade_launcher" else null
	var ends: Dictionary = tracks
	for index: int in ends:
		var at: Transform3D = ends[index]
		var bore := _nearest(at.origin, gun)
		var off := Vector2(at.origin.x, at.origin.y).distance_to((gun.axes as Array)[bore])  # perf-lint: allow untyped_array a table's own
		var tilt := rad_to_deg(acos(clampf(absf(at.basis.y.normalized().z), 0.0, 1.0)))
		var home := absf((at.origin.z - float(gun.mouth)) * float(gun.into) - float(gun.home))
		worst = Vector4(maxf(worst.x, off), maxf(worst.y, tilt), maxf(worst.z, home), maxf(worst.w, at.basis.get_scale().x * float(gun.round)))
		used[bore] = int(used.get(bore, 0)) + 1
	var turns := _drum_steps(view, drum, gun) if drum != null else 0
	if drum != null:
		# The hand comes from the left and behind: with the bores along the view it stands over the round it brings.
		var aside := 1.0
		for i in int(gun.mag):
			var span: Vector2 = seq._span(StringName("load_%d" % i))
			view.on_reload((span.x + span.y) * 0.5)
			view._frame.frame(view, 0.0)
			var muzzle := camera.global_transform.basis.inverse() * view._weapon.global_transform.basis * Vector3.FORWARD
			aside = minf(aside, muzzle.normalized().x)
		suite._check("the %s is turned side on while it is loaded (muzzle %.2f to the right)" % [id, aside], aside >= SIDE_ON)
	_held(suite, id, gun, up_the_round, look.y if gun.part == &"grenade" else look.x)
	var spread: int = turns if drum != null else used.size()
	suite._check("the %s's %d rounds are each drawn (%d)" % [id, gun.mag, ends.size()], ends.size() == int(gun.mag))
	suite._check("the %s's rounds move only in the hand (palm %.3f m off at worst)" % [id, loose], loose <= IN_HAND)
	suite._check("the %s's rounds cross no metal on the way in (%d frames)" % [id, through], through == 0)
	suite._check("the %s's rounds stop in a bore: %.3f m off its axis, %.1f degrees, %.3f m from home, %.3f m wide" % [id, worst.x, worst.y, worst.z, worst.w],
		worst.x <= OFF_BORE and worst.y <= OFF_ANGLE and worst.z <= AT_HOME and worst.w <= float(gun.radius))
	suite._check("the %s fills each of its bores once (%d of %d)" % [id, spread, gun.mag], spread == int(gun.mag))
	suite._check("no %s round pops into view (%d)" % [id, popped], popped == 0)
	if id != &"launcher":
		suite._check("the emptied %s shows its open bores (%d of %d)" % [id, bores_open, gun.mag], bores_open == int(gun.mag))
	camera.free()


## The round a watcher sees: into each bore along its axis, and nowhere through the gun.
func _third_person(id: StringName, gun: Dictionary) -> void:
	var person := Launchers.Person.new()
	person.carry = Launchers.Carry.new()
	suite.add_child(person)
	var held := AwWorldModel.new()
	person.add_child(held)
	held.equip(suite._dressed(id))
	held.set_ticking(false)
	held.set_process(false)
	for _i in 30:
		held.advance(1.0 / 60.0)
	held.on_reloading(true)
	var drum := held._weapon.find_child("cylinder", true, false) as Node3D if id == &"grenade_launcher" else null
	var rest := drum.transform.basis if drum != null else Basis.IDENTITY
	var through := 0
	var filled: Dictionary = {}
	var worst := Vector3.ZERO
	var was := Transform3D.IDENTITY
	var shown := false
	for _i in int(held._cycle_seconds() * 240.0) - 1:
		held.advance(1.0 / 240.0)
		var now: bool = held._round != null and held._round.visible
		if now:
			was = held._weapon.global_transform.affine_inverse() * held._round.global_transform
			through += 1 if _crosses(was.origin, was * Vector3(0.0, float(gun.length), 0.0), gun) else 0
		elif shown:
			# The frame it was last drawn on: it has to be in a bore by then, or it vanished in the air.
			var bore := _nearest(was.origin, gun)
			var step := posmod(roundi(rad_to_deg((rest.inverse() * drum.transform.basis).get_euler().z) / 60.0), 6) if drum != null else 0
			filled[bore * 10 + step] = true
			var off := Vector2(was.origin.x, was.origin.y).distance_to((gun.axes as Array)[bore])  # perf-lint: allow untyped_array a table's own
			worst = Vector3(maxf(worst.x, off), maxf(worst.y, absf((was.origin.z - float(gun.mouth)) * float(gun.into) - float(gun.home))),
				maxf(worst.z, was.basis.get_scale().x * float(gun.round)))
		shown = now
	suite._check("a watched %s's rounds cross no metal on the way in (%d frames)" % [id, through], through == 0)
	suite._check("a watched %s's rounds go into %d of %d bores: %.3f m off the axis, %.3f m from home, %.3f m wide" % [
		id, filled.size(), gun.mag, worst.x, worst.y, worst.z],
		filled.size() == int(gun.mag) and worst.x <= OFF_BORE and worst.y <= AT_HOME and worst.z <= float(gun.radius))
	person.queue_free()


## The shine left on [param node]'s meshes, as drawn: its most metallic surface, plus one for any glossy patch map.
func _gloss(node: Node3D) -> float:
	var most := 0.0
	for child: Node in node.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		for surface in mi.mesh.get_surface_count():
			var material := mi.get_active_material(surface) as BaseMaterial3D
			if material != null:
				most = maxf(most, material.metallic + (1.0 if material.roughness_texture != null else 0.0))
	return most


## Whether any of the round's middle line is in the gun's metal and not in line with a bore.
func _crosses(tail: Vector3, tip: Vector3, gun: Dictionary) -> bool:
	for i in 11:
		var p := tail.lerp(tip, float(i) / 10.0)
		for box: AABB in gun.solid:
			if box.has_point(p) and Vector2(p.x, p.y).distance_to((gun.axes as Array)[_nearest(p, gun)]) > OFF_BORE:  # perf-lint: allow untyped_array a table's own
				return true
	return false


func _nearest(at: Vector3, gun: Dictionary) -> int:
	var axes: Array = gun.axes
	var best := 0
	for i in axes.size():
		if Vector2(at.x, at.y).distance_to(axes[i]) < Vector2(at.x, at.y).distance_to(axes[best]):
			best = i
	return best


## How many different chambers stand at the gate, one for each round as it stops; the drum ends as it began.
func _drum_steps(view: AwViewModel, drum: Node3D, gun: Dictionary) -> int:
	var seq: RefCounted = view.reload_sequence()
	view.on_reload(0.9999)
	var rest := drum.transform
	var seen: Dictionary = {}
	for i in int(gun.mag):
		view.on_reload(float(seq._span(StringName("load_%d" % i)).y))
		var turn := rad_to_deg((rest.basis.inverse() * drum.transform.basis).get_euler().z)
		var step := posmod(roundi(turn / 60.0), 6)
		if absf(angle_difference(deg_to_rad(turn), deg_to_rad(step * 60.0))) < 0.02:
			seen[step] = true
	return seen.size()
