extends RefCounted

## Where a weapon's hands go, measured from its own mesh. No `class_name`: [AwViewModel] preloads it by path.

const IronSight := preload("res://addons/gs_weapon/view/gs_weapon_iron_sight.gd")

## How far above the body's underside a hand's centre may sit, as a fraction of the gun's length.
const REACH := 0.06
## How much of the fore-end raise the support hand keeps at full aim (0 = the unraised point).
const AIM_RAISE := 0.25

# The two ray-cast spans cost a triangle walk of the whole mesh each; a weapon's art does not change, so a re-equip reuses them.
static var _span_cache: Dictionary[String, Array] = {}
# A section's extent across and up, by art, fit, point, axis and reach ([method section_box]).
static var _width_cache: Dictionary[String, Rect2] = {}
## How far from the hand the grip's slice counts, in the model's metres: a hand's width, so the receiver beside it is not the grip.
const GRIP_SLICE_REACH := 0.04
## The thinnest grip the fingers wrap (metres): a thinner slice is a seam, not a handle.
const MIN_GRIP_RADIUS := 0.008
## How far from the support hand the fore-end's slice counts (model metres): the whole handguard round the bore. At the grip's
## reach a socket under the handguard cut only its bottom rail, and the hand closed on 9 mm (the rifle's fingers 0.024 m off).
const FORE_SLICE_REACH := 0.08
## How high up the fore-end's section the hip support hand may be lifted into view, as a share of its height from the bottom.
## At 0.75 the palm rides the receiver's top and reads as resting on the gun; 0.6 holds the flank. 0.5 puts the drum
## shotgun's support fingertips 0.029 off its fore-end (selftest fingertips, TOUCH 0.028).
const FORE_LIFT_SHARE := 0.6
## A thrown weapon's wrap radius, as a fraction of its smaller width across. At 0.4 the fingers curled round a ball larger than
## the grenade and stood 0.021-0.028 m off it (frag, sticky, incendiary); the palm and fingers already add their thickness.
const THROWN_WRAP := 0.25


## Grip, fore-end, their axes and the grip radius for [param art] on [param weapon], in [param holder]'s space (grip and fore before the holder's transform).
static func measure(art: AwWeaponVisual, weapon: Node3D, holder: Node3D) -> Dictionary:
	var forward := art.model_forward.normalized()
	var up := Vector3.UP if absf(forward.dot(Vector3.UP)) < 0.9 else Vector3.BACK
	var grip := Vector3.ZERO
	var fore := forward * 0.4
	# Where the support hand goes at full aim: the fore point before its raise onto the handguard.
	var fore_aimed := Vector3.INF
	var grip_axis := up
	var fore_axis := forward
	var radius := 0.0
	# Half the gun's width across its side: the most the fore-end's own section may count as.
	var half_width := 0.0
	if weapon != null:
		var box := bounds_in(holder, weapon)
		if box.size != Vector3.ZERO:
			half_width = box.size.x * 0.5
			var t_min := INF
			var t_max := -INF
			for i in 8:
				var t := box.get_endpoint(i).dot(forward)
				t_min = minf(t_min, t)
				t_max = maxf(t_max, t)
			var centre := box.get_center()
			var on_axis := centre - forward * centre.dot(forward)
			match art.pose:
				&"melee":
					# Round the handle, a hand's width up from its butt (the origin).
					grip = forward * minf(0.055, (t_max - t_min) * 0.3)
					grip_axis = art.hand_axis.normalized() if art.hand_axis.length() > 0.001 else forward
					radius = minf(box.size.x, box.size.z) * 0.38
				&"thrown":
					grip = centre
					grip_axis = forward
					radius = minf(box.size.x, box.size.z) * THROWN_WRAP
				_:
					# Under the body: the grip and fore-end are below the bore, so the hands
					# sit a third and a half of the way up from the bottom of the model.
					var low := box.position.y
					var tall := box.size.y
					grip = on_axis + forward * lerpf(t_min, t_max, art.grip_along)
					grip.y = low + tall * art.grip_up
					fore = on_axis + forward * lerpf(t_min, t_max, art.fore_along)
					fore.y = low + tall * art.fore_up
					# A scope on top or a magazine below inflates the bounds' height; the hand
					# takes the body at its own station, never higher than a hand's span.
					var spans := spans_for(art, weapon, holder, forward)
					var under: Dictionary = spans[0]
					if not under.is_empty():
						var cap := float(under.low) + float(under.length) * REACH
						# The magazine deepens the bounds too: a fore point under the fore-end's underside held air, so it rises to its middle, within the span.
						# Not a pistol's: its support hand cups the firing one under the frame (raised, the revolver's sleeve crossed the view).
						# Aimed, a raised hand puts the upper arm's sleeve into the near plane, so aiming keeps it low.
						fore_aimed = fore
						fore_aimed.y = minf(fore_aimed.y, cap)
						if art.pose != &"pistol" and fore.y < float(under.low):
							fore.y = (float(under.low) + float(under.high)) * 0.5
							fore_aimed.y = lerpf(fore_aimed.y, minf(fore.y, cap), AIM_RAISE)
						fore.y = minf(fore.y, cap)
					var rear: Dictionary = spans[1]
					if not rear.is_empty():
						grip.y = minf(grip.y, float(rear.low) + float(rear.length) * REACH * 1.6)
					# A pistol grip rakes: its top is forward of its bottom.
					grip_axis = (up + forward * 0.3).normalized()
					radius = box.size.x * 0.3

	return _settle(art, weapon, holder, {"grip": grip, "fore": fore, "fore_aimed": fore_aimed, "grip_axis": grip_axis,
		"fore_axis": fore_axis, "radius": radius, "half_width": half_width, "fore_radius": 0.0,
		"fore_flank": Vector2(half_width, half_width), "fore_lift": INF})


## [method measure]'s points [param m] with the profile's sockets applied and the hands' wrap radii measured off the mesh.
static func _settle(art: AwWeaponVisual, weapon: Node3D, holder: Node3D, m: Dictionary) -> Dictionary:  # perf-lint: allow untyped_array measure's mixed record (points, axes, radii)
	if weapon != null:
		# A profile's sockets, in the model's own space, replace what the mesh bounds gave.
		if art.grip_socket.is_finite():
			m.grip = weapon.transform * art.grip_socket
		if art.support_grip.is_finite():
			m.fore = weapon.transform * art.support_grip
			m.fore_aimed = m.fore
		var gun := art.pose not in [&"melee", &"thrown"] and float(m.radius) > 0.0
		# The radius is the mesh's own width, sliced square to the grip at the hand, not the bounds' width (that wraps the
		# fingers round air). A socket off the grip's middle would leave half the fingers in the air, so the hand closes on
		# the section's middle.
		if gun:
			var at_grip := grip_across(art, weapon, holder, m.grip, m.grip_axis, GRIP_SLICE_REACH)
			if at_grip.is_finite():
				m.radius = clampf((at_grip.y - at_grip.x) * 0.5, MIN_GRIP_RADIUS, float(m.radius))
				var centred: Vector3 = m.grip
				centred.x = (at_grip.x + at_grip.y) * 0.5
				m.grip = centred
		# The support hand wraps the fore-end: its own width, sliced square to the barrel at the hand, the middle where the row
		# or bounds put it (the hip flank hold moves only within this section). Whole-gun bounds put the hand 0.03-0.06 m out
		# in the air beside a narrow fore-end (quad launcher tubes, drum shotgun drum).
		if gun and art.pose != &"pistol":
			var fore: Vector3 = m.fore
			var at_fore := section_box(art, weapon, holder, fore, m.fore_axis, FORE_SLICE_REACH)
			if at_fore.position.is_finite():
				m.fore_radius = clampf(at_fore.size.x * 0.5, MIN_GRIP_RADIUS, float(m.half_width))
				# Room from the point to each flank (+x, -x), and up to the section's upper quarter: the palm on the flank, the
				# fingers over the top. Capped at the middle, the drum shotgun's thin tube left only its thumb near the gun.
				m.fore_flank = Vector2(maxf(at_fore.end.x - fore.x, 0.0), maxf(fore.x - at_fore.position.x, 0.0))
				m.fore_lift = maxf(at_fore.position.y + at_fore.size.y * FORE_LIFT_SHARE - fore.y, 0.0)
		# A grenade has no fore-end: its fore radius is its body's true half width at the hand, for arms with real fingers
		# ([method AwViewModel.art_hand_grip]); its wrap radius keeps [constant THROWN_WRAP]'s share for the mitts.
		if art.pose == &"thrown":
			var at_body := grip_across(art, weapon, holder, m.grip, m.grip_axis, FORE_SLICE_REACH)
			if at_body.is_finite():
				m.fore_radius = minf((at_body.y - at_body.x) * 0.5, float(m.radius) * 0.5 / THROWN_WRAP)
	if not (m.fore_aimed as Vector3).is_finite():
		m.fore_aimed = m.fore
	return m


## The bounds of every mesh under [param node], in [param space]'s own coordinates.
static func bounds_in(space: Node3D, node: Node) -> AABB:
	var out := AABB()
	var seeded := false
	for mi: MeshInstance3D in meshes(node):
		if mi.mesh == null:
			continue
		var to_space := Transform3D.IDENTITY
		var walk: Node = mi
		while walk != null and walk != space:
			if walk is Node3D:
				to_space = (walk as Node3D).transform * to_space
			walk = walk.get_parent()
		var b := to_space * mi.mesh.get_aabb()
		out = b if not seeded else out.merge(b)
		seeded = true
	return out


## [param art]'s ejection port in [param weapon]'s own space: on the receiver's right side, at the art's `eject_port` fractions of
## the bare model's bounds (default 45% from stock to muzzle). Measured on the model alone, so a fitted suppressor, sight or belt
## never moves it; cached. Shared by the first-person rig and the held third-person gun.
static func eject_local(weapon: Node3D, art: AwWeaponVisual) -> Vector3:
	var f := art.eject_port if art != null and art.eject_port != Vector3.ZERO else Vector3(0.9, 0.72, 0.55)
	var key := hash(f) ^ (art.model_path.hash() if art != null else 0)
	if _eject_cache.has(key):
		return _eject_cache[key]
	var bare := AwModelCache.instantiate(art.model_path) if art != null and art.model_path != "" else null
	var port := _port_on(bare if bare != null else weapon, f)
	if bare != null:
		bare.free()
		_eject_cache[key] = port
	return port


static var _eject_cache: Dictionary[int, Vector3] = {}

## The port's search for the receiver wall: steps down from the fraction's height, and the least half width that counts as a
## wall (a sight blade or a rail above the receiver is thinner).
const PORT_STEP := 0.004
const PORT_STEPS := 24
const PORT_MIN_WALL := 0.009


## The port on [param gun]: its bounds' fractions [param f], then x on the first wall a ray from the right meets at or under
## that height. The bounds' side is past the widest part (a bolt handle, a drum), which left cases starting in the air.
static func _port_on(gun: Node3D, f: Vector3) -> Vector3:
	var box := bounds_in(gun, gun)
	if box.size == Vector3.ZERO:
		return Vector3.ZERO
	var port := Vector3(box.end.x * f.x, box.position.y + box.size.y * f.y, box.position.z + box.size.z * f.z)
	var faces := PackedVector3Array()
	for mi: MeshInstance3D in meshes(gun):
		if mi.mesh == null:
			continue
		var to_gun := Transform3D.IDENTITY
		var walk: Node = mi
		while walk != null and walk != gun:
			if walk is Node3D:
				to_gun = (walk as Node3D).transform * to_gun
			walk = walk.get_parent()
		for v: Vector3 in mi.mesh.get_faces():
			faces.append(to_gun * v)
	var best := Vector3.INF
	for step in PORT_STEPS:
		var y := port.y - PORT_STEP * step
		var wall := -INF
		for i in range(0, faces.size(), 3):
			var hit: Variant = Geometry3D.ray_intersects_triangle(
				Vector3(box.end.x + 0.1, y, port.z), Vector3.LEFT, faces[i], faces[i + 1], faces[i + 2])
			if hit != null:
				wall = maxf(wall, (hit as Vector3).x)
		if wall >= PORT_MIN_WALL:
			return Vector3(wall, y, port.z)
		if wall > 0.0 and not best.is_finite():
			best = Vector3(wall, y, port.z)
	return best if best.is_finite() else port


## Every mesh under [param node].
static func meshes(node: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []

	if node is MeshInstance3D:
		out.append(node)

	for child in node.get_children():
		out.append_array(meshes(child))

	return out


## The grip's extent across (the holder's X, as Vector2(least, most)), sliced square to [param grip_axis] near the hand,
## cached like the spans; [code]Vector2.INF[/code] when the slice is empty.
static func grip_across(
	art: AwWeaponVisual, weapon: Node3D, holder: Node3D, grip: Vector3, grip_axis: Vector3, reach: float = GRIP_SLICE_REACH
) -> Vector2:
	var box := section_box(art, weapon, holder, grip, grip_axis, reach)
	return Vector2(box.position.x, box.end.x) if box.position.is_finite() else Vector2.INF


## The section of [param weapon]'s mesh by the plane through [param point] square to [param axis], within [param reach] of the
## point, as its extent across (x) and up (y) in [param holder]'s space; cached by art and fit. Its position is
## [code]Vector2.INF[/code] when nothing is cut there.
static func section_box(
	art: AwWeaponVisual, weapon: Node3D, holder: Node3D, point: Vector3, axis: Vector3, reach: float
) -> Rect2:
	var key := "%s|%s|%s|%s" % [_span_key(art, holder, art.model_forward.normalized()), (point * 1000.0).round(), (axis * 1000.0).round(), reach]  # perf-lint: allow string_build the cache key, once per equip
	if not _width_cache.has(key):
		_width_cache[key] = section_rect(IronSight.faces_of(weapon, holder), point, axis, reach)
	return _width_cache[key]


## The extent across X (Vector2(least, most)) of the section of [param faces] by the plane through [param point] square
## to [param axis], counting only the section within [param reach] of the point; [code]Vector2.INF[/code] when nothing is
## cut there.
static func section_across(faces: PackedVector3Array, point: Vector3, axis: Vector3, reach: float) -> Vector2:
	var box := section_rect(faces, point, axis, reach)
	return Vector2(box.position.x, box.end.x) if box.position.is_finite() else Vector2.INF


## [method section_across]'s section as its extent across (x) and up (y); its position is [code]Vector2.INF[/code] when
## nothing is cut there.
static func section_rect(faces: PackedVector3Array, point: Vector3, axis: Vector3, reach: float) -> Rect2:
	var n := axis.normalized()
	var lo := INF
	var hi := -INF
	var low := INF
	var high := -INF
	var reach2 := reach * reach
	for i in range(0, faces.size() - 2, 3):
		var a := faces[i]
		var b := faces[i + 1]
		var c := faces[i + 2]
		var da := (a - point).dot(n)
		var db := (b - point).dot(n)
		var dc := (c - point).dot(n)
		if (da > 0.0 and db > 0.0 and dc > 0.0) or (da < 0.0 and db < 0.0 and dc < 0.0):
			continue
		for k in 3:
			var p0 := a if k == 0 else (b if k == 1 else c)
			var p1 := b if k == 0 else (c if k == 1 else a)
			var d0 := da if k == 0 else (db if k == 1 else dc)
			var d1 := db if k == 0 else (dc if k == 1 else da)
			if (d0 > 0.0) == (d1 > 0.0) or d0 == d1:
				continue
			var p := p0.lerp(p1, d0 / (d0 - d1))
			if p.distance_squared_to(point) > reach2:
				continue
			lo = minf(lo, p.x)
			hi = maxf(hi, p.x)
			low = minf(low, p.y)
			high = maxf(high, p.y)
	return Rect2(lo, low, hi - lo, high - low) if hi > lo else Rect2(Vector2.INF, Vector2.ZERO)


static func spans_for(art: AwWeaponVisual, weapon: Node3D, holder: Node3D, forward: Vector3) -> Array:
	var key := _span_key(art, holder, forward)
	if not _span_cache.has(key):
		_span_cache[key] = IronSight.spans(IronSight.faces_of(weapon, holder), forward, [art.fore_along, 0.30])
	return _span_cache[key]


## [method spans_for]'s walk of the mesh as a job to `step(usec)` a frame at a time, then [method spans_store]; null when the spans are
## cached already. The first [method measure] after the store reads them back, so the stage that measures costs nothing extra.
static func spans_job(art: AwWeaponVisual, weapon: Node3D, holder: Node3D) -> RefCounted:
	var forward := art.model_forward.normalized()
	if weapon == null or _span_cache.has(_span_key(art, holder, forward)):
		return null
	return IronSight.spans_job(IronSight.faces_of(weapon, holder), forward, [art.fore_along, 0.30])


## Keeps the answer of a done [param job] from [method spans_job].
static func spans_store(art: AwWeaponVisual, holder: Node3D, job: RefCounted) -> void:
	_span_cache[_span_key(art, holder, art.model_forward.normalized())] = job.result


static func _span_key(art: AwWeaponVisual, holder: Node3D, forward: Vector3) -> String:
	# Not the art's instance id: `HipHold.sized` makes a new art per equip, and that id is reused.
	# The holder's scale and origin are the art's fit; its rotation is idle sway that differs a hair between the prewarm's spare view and the real one, which made the real view miss and re-walk the mesh (~70 ms on the first equip after a map change). Rotation is left out of the key.
	return "%s|%s|%s|%s|%s|%s" % [art.id, art.model_path, (holder.transform.basis.get_scale() * 1000.0).round(), (holder.transform.origin * 1000.0).round(), forward, art.fore_along]
