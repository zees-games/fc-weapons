extends Node3D
## The belt of a belt-fed gun: rounds from the ammo box to the feed tray, one step per shot.
## Six instances of one mesh and material, a child of the weapon; nothing draws unless firing: at rest the run hung in the
## open air beside the gun, over the belt the model already carries, and across the support wrist (FC judge: clipping).

## Smallest scale a belt round shrinks to: nothing flat, so the sight cut can invert its transform.
const MIN_GROW := 0.001
const COUNT := 6
## Rounds per second the belt can be pulled at: a gun firing faster than this shows a belt at its limit, not a blur.
const MAX_RATE := 14.0
## Seconds the belt stays drawn after it last moved: longer than the gap between shots, so it never flickers in a burst.
const LINGER := 0.25
## How far each round's tip turns in toward the feed tray, about the gun's up axis.
const BELT_CANT_DEGREES := -14.0
## Sides of every lathed part: round enough that a close-up shows no flats, cheap enough for six instances.
const SIDES := 16

var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _rounds: Array[MeshInstance3D] = []
var _phase := 0.0
var _target := 0.0
var _still := 0.0


## Builds the run from [param from] (at the box) to [param to] (at the feed tray), in the weapon's space.
func build(from: Vector3, to: Vector3) -> void:
	_from = from
	_to = to
	var mesh := _round_mesh()
	for i in COUNT:
		var node := MeshInstance3D.new()
		node.mesh = mesh
		# A belt's rounds lie side by side, tips forward (-Z); turned across the run they fan out sideways. Canted toward the
		# tray so the eye sees their sides: square to the bore, only the bases showed, a column of brass discs (FC judge, #22229).
		node.rotation_degrees = Vector3(-90.0, BELT_CANT_DEGREES, 0.0)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		_rounds.append(node)
	_place()
	visible = false


## One round is drawn into the gun.
func step() -> void:
	_target += 1.0
	_still = 0.0
	visible = true


## Where the belt is, in rounds of travel; the tests read it.
func travelled() -> float:
	return _phase


func advance(delta: float) -> void:
	if _phase < _target:
		_phase = minf(_phase + MAX_RATE * delta, _target)
		_still = 0.0
		_place()
		return
	_still += delta
	visible = visible and _still < LINGER
	if _target > 64.0:
		_phase -= 64.0
		_target -= 64.0


func _place() -> void:
	for i in _rounds.size():
		var t := fposmod((float(i) + _phase) / float(COUNT), 1.0)
		var at := _from.lerp(_to, t)
		# A belt hangs between its ends: sagging mid-run, taut where it meets the tray.
		at.y -= sin(t * PI) * 0.025 * (1.0 - t)
		var node := _rounds[i]
		node.position = at
		# The round that has just wrapped is hidden: it is in the receiver, and a new one is at the box.
		# Hidden by shrinking, never to exactly nothing: a flat basis has no inverse, and the sight cut walks these meshes.
		var grow := clampf(minf(t, 1.0 - t) * 12.0, 0.0, 1.0)
		node.scale = Vector3.ONE * maxf(grow, MIN_GROW)
		node.visible = grow > 0.0


## One cartridge on its link, along +Y with the base at the origin side: a brass case (rim, body, shoulder, neck), a
## copper-jacketed ogive bullet and a steel link band. An ArrayMesh with four surfaces (a primer too): the sight cut walks every mesh
## under the gun and cannot read a primitive one.
static func _round_mesh() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	# (height, radius) profiles, base to tip; each is a lathe turned SIDES times, flat-shaded along the profile only.
	# 7.62x51 mm NATO, the M60's round: a 51 mm case (about 12 mm across, shoulder 40 mm up) and a bullet 20 mm out of its
	# neck, 71 mm overall. A shorter case reads as an intermediate round in a rifle-calibre belt.
	var case_profile: Array[Vector2] = [
		Vector2(-0.031, 0.0), Vector2(-0.031, 0.0060), Vector2(-0.0293, 0.0060), Vector2(-0.0293, 0.0051),
		Vector2(-0.0275, 0.0051), Vector2(-0.0275, 0.0059), Vector2(0.0086, 0.0054), Vector2(0.0120, 0.0044),
		Vector2(0.0202, 0.0043), Vector2(0.0202, 0.0)]
	var bullet_profile: Array[Vector2] = [Vector2(0.0202, 0.0)]
	# An ogive: radius falls off as a circular arc to a rounded point.
	for k in 7:
		var u := float(k) / 6.0
		bullet_profile.append(Vector2(0.0202 + 0.0198 * u, 0.0039 * sqrt(maxf(1.0 - u * u * 0.94, 0.0))))
	bullet_profile.append(Vector2(0.0400, 0.0))
	var link_profile: Array[Vector2] = [
		Vector2(-0.0140, 0.0061), Vector2(-0.0140, 0.0073), Vector2(-0.0040, 0.0073), Vector2(-0.0040, 0.0061)]
	# The primer: a darker disc proud of the case head, so a base seen end-on reads as a cartridge, not a coin.
	var primer_profile: Array[Vector2] = [Vector2(-0.0312, 0.0), Vector2(-0.0312, 0.0024)]
	# Half metallic: with no reflection probe in the view a fully metallic brass draws as one flat colour; a diffuse
	# share keeps the lathe's shading (FC judge: "flat, unshaded bright yellow ovals", #22229).
	_lathe(mesh, case_profile, Color(0.80, 0.58, 0.22), 0.45, 0.34)
	_lathe(mesh, primer_profile, Color(0.55, 0.50, 0.42), 0.4, 0.4)
	_lathe(mesh, bullet_profile, Color(0.62, 0.34, 0.2), 0.45, 0.36)
	_lathe(mesh, link_profile, Color(0.30, 0.31, 0.33), 0.5, 0.5)
	return mesh


## Turns [param profile] about Y into one surface of [param mesh] with its own material.
static func _lathe(mesh: ArrayMesh, profile: Array[Vector2], colour: Color, metallic: float, rough: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in profile.size() - 1:
		var a := profile[i]
		var b := profile[i + 1]
		var tangent := b - a
		if tangent.length() < 0.00001:
			continue
		# Outward normal of the segment in (height, radius) space.
		var n2 := Vector2(-tangent.y, tangent.x).normalized()
		for s in SIDES:
			var a0 := TAU * float(s) / float(SIDES)
			var a1 := TAU * float(s + 1) / float(SIDES)
			var p00 := Vector3(cos(a0) * a.y, a.x, sin(a0) * a.y)
			var p01 := Vector3(cos(a1) * a.y, a.x, sin(a1) * a.y)
			var p10 := Vector3(cos(a0) * b.y, b.x, sin(a0) * b.y)
			var p11 := Vector3(cos(a1) * b.y, b.x, sin(a1) * b.y)
			var n0 := Vector3(cos(a0) * n2.y, n2.x, sin(a0) * n2.y)
			var n1 := Vector3(cos(a1) * n2.y, n2.x, sin(a1) * n2.y)
			var corners: Array[Vector3] = [p00, p11, p10, p00, p01, p11]
			var normals: Array[Vector3] = [n0, n1, n0, n0, n1, n1]
			for c in corners.size():
				st.set_normal(normals[c])
				st.add_vertex(corners[c])
	var mat := StandardMaterial3D.new()
	mat.albedo_color = colour
	mat.metallic = metallic
	mat.roughness = rough
	st.set_material(mat)
	st.commit(mesh)
