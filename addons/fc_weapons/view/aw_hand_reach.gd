extends RefCounted

## Where a weapon's hands go, measured from its own mesh. No `class_name`: [AwViewModel] preloads it by path.

const IronSight := preload("res://addons/gs_weapon/view/gs_weapon_iron_sight.gd")

## How far above the body's underside a hand's centre may sit, as a fraction of the gun's length.
const REACH := 0.06
## How much of the fore-end raise the support hand keeps at full aim (0 = the unraised point).
const AIM_RAISE := 0.25

# The two ray-cast spans cost a triangle walk of the whole mesh each; a weapon's art does not change, so a re-equip reuses them.
static var _span_cache: Dictionary[String, Array] = {}
# A section's extent across and up, by art, fit, point, axis and reach ([method section_rect]).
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
	return GSSimRigHooks.hand_measure(art, weapon, holder, false)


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
	return GSSimRigHooks.eject_local(weapon, art)


## Every mesh under [param node].
static func meshes(node: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []

	if node is MeshInstance3D:
		out.append(node)

	for child in node.get_children():
		out.append_array(meshes(child))

	return out


## The section of [param faces] by the plane through [param point] square to [param axis], within [param reach] of the
## point, as its extent across (x) and up (y); its position is [code]Vector2.INF[/code] when
## nothing is cut there.
static func section_rect(faces: PackedVector3Array, point: Vector3, axis: Vector3, reach: float) -> Rect2:
	return GSSimRigHooks.hand_section(faces, point, axis, reach)


## The spans' walk of the mesh as a job to `step(usec)` a frame at a time, then [method spans_store]; null when the spans are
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
	return GSSimRigHooks.hand_span_key(art, holder, forward)
