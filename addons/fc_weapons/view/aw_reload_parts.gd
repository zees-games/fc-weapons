extends RefCounted

## What a heavy weapon reloads with when the kits have nothing: an energy cell and an
## ammunition box with its belt, built from primitives in code (`AwWeaponVisual.magazine_part`).
##
## [b]Built here, not vendored as files.[/b] Every game that draws this pack carries its own copy
## of `assets/` (seven of them, for pack delivery), so a new model there is a copy in seven
## repositories before the first player sees it, and a game that missed one reloads with nothing
## in the hand. A part built in code arrives with the addon. The shapes and sizes were drawn and
## looked at in Blender first (the model-3d workflow); these are the same primitives.
##
## Preloaded by path (no `class_name`), as gs-weapon's `gs_weapon_iron_sight.gd` is: a new global name would need a
## re-import in every consumer before any of them parsed.
##
## Both stand on their base, origin at the middle of the bottom face, +Y up, the way the kit's
## clips stand, so a [member AwWeaponVisual.magazine_offset] is where the part's foot sits.

const CELL := &"cell"
const AMMO_BOX := &"ammo_box"
const BOX_MAGAZINE := &"box_magazine"
const DRUM_MAGAZINE := &"drum_magazine"
## The reload sequence's loose pieces (aw_reload_sequence.gd): cases thrown out, rounds carried in.
## The rocket's baked model; [method _rocket] falls back to primitives without it.
const ROCKET_PAINT := Color(0.5, 0.52, 0.45)
const ROCKET_ROUGHNESS := 0.8
const ROCKET_MODEL := "res://addons/fc_weapons/assets/models/rocket_round.glb"
const LOOSE := [&"casing", &"round", &"shell", &"grenade", &"grenade_case", &"rocket", &"speedloader", &"clip", &"cartridge", &"belt", &"open_bore"]
## The radius `open_bore` is built at; the sequence sizes it to the bore.
const OPEN_BORE := 0.02


## Every part built once, for [method AwViewModel.prewarm] to dress and free under a loading cover: the first
## reload of a session otherwise built and dressed them mid-play (a 150 ms frame on a GPU box).
static func build_all() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for part: StringName in part_names():
		var node := build(part)
		if node != null:
			out.append(node)
	return out


## The name of every part [method build_all] builds, in order: [method AwViewModel.prewarm_step] builds them one a frame.
static func part_names() -> Array:
	return [CELL, AMMO_BOX, BOX_MAGAZINE, DRUM_MAGAZINE] + LOOSE


## The part named [param part] (tagged with it as the `part` meta), or null for a name this file does not know.
static func build(part: StringName) -> Node3D:
	var node: Node3D = null
	match part:
		CELL:
			node = cell()
		AMMO_BOX:
			node = ammo_box()
		BOX_MAGAZINE:
			node = box_magazine()
		DRUM_MAGAZINE:
			node = drum_magazine()
		&"casing":
			node = _cartridge(0.006, 0.026, false)
		&"round":
			node = _cartridge(0.006, 0.030, true)
		&"shell":
			node = _shell()
		&"grenade":
			node = _grenade(true)
		&"grenade_case":
			node = _grenade(false)
		&"grenade_shot":
			node = _grenade_shot()
		&"rocket":
			node = _rocket()
		&"open_bore":
			node = Node3D.new()
			_cylinder(node, OPEN_BORE, 0.0005, Vector3.ZERO, _material(Color(0.015, 0.015, 0.017), 0.0, 1.0))
		&"speedloader":
			node = _speedloader()
		&"clip":
			node = _clip()
		&"cartridge":
			node = _cartridge_lying()
		&"belt":
			node = _belt()
		_:
			if AwMissileArt.is_model(part):
				node = _rocket(String(part))
	if node != null:
		node.set_meta(&"part", part)
	return node


## A new material of one of the parts' two kinds, lit ([param glow], the cell's charge) or plain: each kind is
## its own shader, which [method AwViewModel.prewarm_step] compiles one a call before the parts that use it.
static func material_kind(glow: bool) -> StandardMaterial3D:
	if glow:
		return _material(Color(0.25, 0.95, 1.0), 0.0, 0.3, 1.6)
	return _material(Color(0.32, 0.34, 0.40), 0.3, 0.5)


## A bare cylinder in [param material], for the view model to warm its dressing of that material.
static func sample(material: Material) -> Node3D:
	var root := Node3D.new()
	root.name = "Sample"
	_cylinder(root, 0.03, 0.03, Vector3.ZERO, material)
	return root


static func _brass() -> StandardMaterial3D:
	return _material(Color(0.85, 0.62, 0.22), 0.6, 0.35)


## A pistol or rifle cartridge standing on its base; a spent one has no bullet.
static func _cartridge(radius: float, tall: float, live: bool) -> Node3D:
	var root := Node3D.new()
	root.name = "Round" if live else "Casing"
	_cylinder(root, radius, tall, Vector3(0.0, tall * 0.5, 0.0), _brass())
	if live:
		_cylinder(root, radius * 0.8, tall * 0.4, Vector3(0.0, tall * 1.2, 0.0), _material(Color(0.55, 0.36, 0.24), 0.5, 0.4))
	return root


## A red shotgun shell with a brass head, 7 cm: bright enough to read in a moving hand.
static func _shell() -> Node3D:
	var root := Node3D.new()
	root.name = "Shell"
	_cylinder(root, 0.011, 0.016, Vector3(0.0, 0.008, 0.0), _brass())
	_cylinder(root, 0.0105, 0.052, Vector3(0.0, 0.042, 0.0), _material(Color(0.75, 0.12, 0.10), 0.0, 0.6))
	return root


## A 40 mm grenade round, 10 cm: a brass case and, live, a dark olive ogive with a yellow band. A spent case is tarnished:
## bright brass seen end on read as a flat yellow coin. Both show the primer in the base, the end the eye gets.
static func _grenade(live: bool) -> Node3D:
	var root := Node3D.new()
	root.name = "Grenade" if live else "GrenadeCase"
	_cylinder(root, 0.021, 0.045, Vector3(0.0, 0.0225, 0.0), _brass() if live else _material(Color(0.42, 0.33, 0.18), 0.3, 0.6))
	_primer(root)
	if live:
		_ogive(root)
	return root


# hot-script: builds a prop's meshes once through build(), never per frame
static func _primer(root: Node3D) -> void:
	_cylinder(root, 0.015, 0.002, Vector3(0.0, -0.001, 0.0), _material(Color(0.20, 0.16, 0.10), 0.3, 0.6))
	_cylinder(root, 0.006, 0.002, Vector3(0.0, -0.002, 0.0), _material(Color(0.55, 0.56, 0.58), 0.3, 0.6))


# hot-script: builds a prop's meshes once through build(), never per frame
static func _ogive(root: Node3D) -> void:
	_cylinder(root, 0.020, 0.040, Vector3(0.0, 0.065, 0.0), _material(Color(0.30, 0.34, 0.20), 0.1, 0.7))
	_cylinder(root, 0.0205, 0.006, Vector3(0.0, 0.050, 0.0), _material(Color(0.95, 0.80, 0.15), 0.0, 0.5))
	var tip := SphereMesh.new()
	tip.radius = 0.019
	tip.height = 0.026
	tip.material = _material(Color(0.30, 0.34, 0.20), 0.1, 0.7)
	var node := MeshInstance3D.new()
	node.mesh = tip
	node.position = Vector3(0.0, 0.086, 0.0)
	root.add_child(node)


## The 40 mm grenade as it flies, along its own +Y: only the projectile leaves the case, and it reads round from any side
## (a flat-ended cased round draws as a small cube). An olive ball body (6 cm, a little longer than wide), yellow band, dark cap.
static func _grenade_shot() -> Node3D:
	var root := Node3D.new()
	root.name = "GrenadeShot"
	var olive := _material(Color(0.36, 0.40, 0.24), 0.1, 0.6)
	_sphere(root, 0.03, 0.068, Vector3(0.0, 0.034, 0.0), olive)
	_cylinder(root, 0.0302, 0.008, Vector3(0.0, 0.030, 0.0), _material(Color(0.95, 0.80, 0.15), 0.0, 0.5))
	_sphere(root, 0.016, 0.02, Vector3(0.0, 0.064, 0.0), _material(Color(0.22, 0.24, 0.16), 0.2, 0.5))
	return root


static func _sphere(root: Node3D, radius: float, height: float, at: Vector3, material: Material) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = 16
	mesh.rings = 8
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	root.add_child(node)


## The launcher's round, 43 cm along its own +Y with the nozzle at the origin: the pack's baked, textured model
## (tools/build_launchers.py `rocket_round`), else [method _rocket_primitives] for a game whose assets lack it.
static func _rocket(path := ROCKET_MODEL) -> Node3D:
	if ResourceLoader.exists(path):
		var model := AwModelCache.instantiate_merged(path)
		if model != null:
			return _baked(model, path == ROCKET_MODEL)
	return _rocket_primitives()


# hot-script: builds a prop's meshes once through build(), never per frame
static func _baked(model: Node, paint := true) -> Node3D:
	var root := Node3D.new()
	root.name = "Rocket"
	root.add_child(model)
	make_matte(root)
	# The baked FC rocket has no colours of its own; another pack's model keeps the ones it came with.
	if paint:
		_paint(root)
	return root


## A launcher's round as it sits in the gun: the warhead alone, opaque and matte. The booster is inside the tube, where its
## fins (4.2 cm out) came through a wall 3.1 cm out, and the bare steel read as glass against the sky.
static func loaded_round(part: StringName) -> Node3D:
	var model: Node3D = null
	var path := ROCKET_MODEL if part == &"rocket" else String(part)
	if AwMissileArt.is_rocket(part) and ResourceLoader.exists(path):
		model = AwModelCache.instantiate(path)
	var root := Node3D.new() if model != null else build(part)
	if root == null:
		return null
	if model != null:
		root.add_child(model)
		var motor := model.find_child("motor", true, false)
		if motor != null:
			motor.free()
	root.name = "LoadedRound"
	make_matte(root)
	if model != null and part == &"rocket":
		_paint(root)
	return root


## Copy for a carried or loaded round: every surface made opaque and matte. The baked steel is fully metallic, and a
## metal sphere of sky outdoors reads as pale grey-blue glass at a watcher's distance (FC judge, launcher D2).
const MATTE_METAL_MAX := 0.3
const MATTE_ROUGHNESS_MIN := 0.6


static func make_matte(root: Node) -> void:
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		for surface in mi.mesh.get_surface_count():
			var source := mi.get_active_material(surface) as BaseMaterial3D
			if source == null:
				continue
			var copy := source.duplicate() as BaseMaterial3D
			copy.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
			copy.albedo_color.a = 1.0
			copy.metallic = minf(copy.metallic, MATTE_METAL_MAX)
			copy.roughness = maxf(copy.roughness, MATTE_ROUGHNESS_MIN)
			copy.metallic_specular = minf(copy.metallic_specular, 0.4)
			mi.set_surface_override_material(surface, copy)


## The baked round's grey steel and its glossy patches wash out to white glass in the open this close to the eye: flat
## paint over the same texture. After [method make_matte], whose copies it edits.
static func _paint(root: Node) -> void:
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		for surface in mi.get_surface_override_material_count():
			var paint := mi.get_surface_override_material(surface) as BaseMaterial3D
			if paint == null:
				continue
			paint.albedo_color = ROCKET_PAINT
			paint.metallic = 0.0
			paint.roughness_texture = null
			paint.roughness = ROCKET_ROUGHNESS


## The same rocket from primitives: a dark booster tube with a ring of four swept fins at its foot, a banded olive
## warhead that bulges out of it and tapers to a fuse probe. Fourteen primitives sharing three materials.
static func _rocket_primitives() -> Node3D:
	var root := Node3D.new()
	root.name = "Rocket"
	var olive := _material(Color(0.33, 0.38, 0.22), 0.15, 0.6)
	var dark := _material(Color(0.10, 0.11, 0.12), 0.5, 0.45)
	var steel := _material(Color(0.55, 0.56, 0.58), 0.85, 0.35)
	# The booster: a nozzle, the tube and a collar where the warhead screws on.
	_cone(root, 0.012, 0.017, 0.02, Vector3(0.0, 0.01, 0.0), steel)
	_cylinder(root, 0.016, 0.16, Vector3(0.0, 0.10, 0.0), dark)
	_cylinder(root, 0.02, 0.012, Vector3(0.0, 0.186, 0.0), steel)
	for i in 4:
		var turn := Basis(Vector3.UP, PI * 0.5 * i + PI * 0.25)
		_box(root, Vector3(0.003, 0.07, 0.03), Vector3(0.0, 0.06, 0.0) + turn * Vector3(0.0, 0.0, 0.03), dark,
				turn * Basis(Vector3.RIGHT, -0.25))
	# The warhead: flared out of the collar, a full body with a band, an ogive and the probe.
	_cone(root, 0.02, 0.042, 0.045, Vector3(0.0, 0.215, 0.0), olive)
	_cylinder(root, 0.042, 0.06, Vector3(0.0, 0.2675, 0.0), olive)
	_cylinder(root, 0.0425, 0.008, Vector3(0.0, 0.255, 0.0), dark)
	_cone(root, 0.042, 0.014, 0.085, Vector3(0.0, 0.34, 0.0), olive)
	_cylinder(root, 0.007, 0.03, Vector3(0.0, 0.3975, 0.0), steel)
	_cone(root, 0.007, 0.0, 0.015, Vector3(0.0, 0.42, 0.0), steel)
	return root


## A cone or frustum of [param bottom] to [param top] radius, [param height] tall, centred on [param at].
static func _cone(root: Node3D, bottom: float, top: float, height: float, at: Vector3, material: Material) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 16
	mesh.rings = 1
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	root.add_child(node)


## A speedloader: a dark ring with six rounds standing in it.
static func _speedloader() -> Node3D:
	var root := Node3D.new()
	root.name = "Speedloader"
	_cylinder(root, 0.022, 0.014, Vector3(0.0, 0.007, 0.0), _material(Color(0.12, 0.13, 0.16), 0.3, 0.6))
	for i in 6:
		var a := TAU * float(i) / 6.0
		_cylinder(root, 0.0055, 0.03, Vector3(cos(a) * 0.014, 0.028, sin(a) * 0.014), _brass())
	return root


## A stripper clip of five full-power rifle rounds (71 mm, 12 mm across the head) stacked one above the other as the clip stands
## in its guides: bullets forward (-Z), the steel strip gripping the rims at the back. Origin at the middle of the bottom round.
static func _clip() -> Node3D:
	var root := Node3D.new()
	root.name = "Clip"
	var steel := _material(Color(0.18, 0.19, 0.21), 0.7, 0.45)
	const STEP := 0.0122
	for i in 5:
		_lying_round(root, Vector3(0.0, STEP * i, 0.0))
	var tall := STEP * 5.0 + 0.004
	var mid := STEP * 2.0
	# The spine holds the rims; its two side walls fold over them as lips, and a spring leaf runs down its middle.
	_box(root, Vector3(0.0135, tall, 0.0012), Vector3(0.0, mid, 0.0362), steel)
	_box(root, Vector3(0.0040, tall - 0.006, 0.0010), Vector3(0.0, mid, 0.0350), _material(Color(0.30, 0.31, 0.33), 0.8, 0.35))
	for side: float in [-1.0, 1.0]:
		_box(root, Vector3(0.0012, tall, 0.006), Vector3(0.0066 * side, mid, 0.033), steel)
		_box(root, Vector3(0.0030, tall, 0.0012), Vector3(0.0054 * side, mid, 0.0302), steel)
		# A thumb notch near the top of each wall and a stop tab at the bottom.
		_box(root, Vector3(0.0016, 0.004, 0.004), Vector3(0.0074 * side, -0.003, 0.034), steel)
	return root


## One rifle round lying along -Z (bullet forward), origin on its axis at the shoulder.
static func _cartridge_lying() -> Node3D:
	var root := Node3D.new()
	root.name = "Cartridge"
	_lying_round(root, Vector3.ZERO)
	return root


## A spitzer rifle round lying along -Z at [param at]: rimmed base and extractor groove, body, shoulder, neck, ogive.
static func _lying_round(root: Node3D, at: Vector3) -> void:
	var lie := Basis(Vector3.RIGHT, -PI / 2.0)
	var copper := _material(Color(0.72, 0.42, 0.26), 0.7, 0.3)
	var brass := _brass()
	_taper(root, 0.0061, 0.0061, 0.0016, at + Vector3(0.0, 0.0, 0.0347), _material(Color(0.62, 0.44, 0.18), 0.7, 0.4), lie)
	_taper(root, 0.0050, 0.0050, 0.0014, at + Vector3(0.0, 0.0, 0.0332), brass, lie)
	_taper(root, 0.0058, 0.0060, 0.038, at + Vector3(0.0, 0.0, 0.0135), brass, lie)
	_taper(root, 0.0044, 0.0058, 0.004, at + Vector3(0.0, 0.0, -0.0075), brass, lie)
	_taper(root, 0.0044, 0.0044, 0.007, at + Vector3(0.0, 0.0, -0.013), brass, lie)
	_taper(root, 0.0030, 0.0042, 0.010, at + Vector3(0.0, 0.0, -0.0215), copper, lie)
	_taper(root, 0.0008, 0.0030, 0.011, at + Vector3(0.0, 0.0, -0.032), copper, lie)


## A cylinder narrowing from [param bottom] radius to [param top] along its own +Y.
static func _taper(root: Node3D, top: float, bottom: float, height: float, at: Vector3, material: Material, basis: Basis) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 12
	mesh.rings = 1
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.transform = Transform3D(basis, at)
	root.add_child(node)


## A short length of linked belt, eight rounds across the feed tray.
static func _belt() -> Node3D:
	var root := Node3D.new()
	root.name = "Belt"
	var dark := _material(Color(0.12, 0.13, 0.16), 0.0, 0.7)
	for i in 8:
		var at := Vector3(-0.07 + 0.02 * i, 0.0, 0.0)
		_cylinder(root, 0.0065, 0.05, at, _brass(), Basis(Vector3.RIGHT, PI * 0.5))
		_box(root, Vector3(0.016, 0.004, 0.012), at + Vector3(0.0, -0.007, 0.008), dark)
	return root


## An energy cell, 16 cm tall: grey caps round a glowing cyan charge with dark bands across it.
## The glow is what reads at half size on a moving gun; a grey cylinder was a pipe.
static func cell() -> Node3D:
	var root := Node3D.new()
	root.name = "Cell"
	var cap := _material(Color(0.32, 0.34, 0.40), 0.3, 0.5)
	var band := _material(Color(0.12, 0.13, 0.16), 0.0, 0.7)
	var charge := _material(Color(0.25, 0.95, 1.0), 0.0, 0.3, 1.6)
	_cylinder(root, 0.034, 0.030, Vector3(0.0, 0.015, 0.0), cap)
	_cylinder(root, 0.027, 0.090, Vector3(0.0, 0.075, 0.0), charge)
	for y in [0.050, 0.075, 0.100]:
		_cylinder(root, 0.029, 0.006, Vector3(0.0, y, 0.0), band)
	_cylinder(root, 0.034, 0.030, Vector3(0.0, 0.135, 0.0), cap)
	_cylinder(root, 0.015, 0.012, Vector3(0.0, 0.156, 0.0), band)
	return root


## A steel ammunition can, 15 cm long along the barrel (Z), with a belt of seven brass rounds climbing out of it and leaning
## toward the gun (-X). Its lid lip, carry handle, latch, side ribs and stencil band are what say "ammo can": a plain
## bright box read as a placeholder. The olive stays lighter than army olive, which vanished against a grey floor.
static func ammo_box() -> Node3D:
	var root := Node3D.new()
	root.name = "AmmoBox"
	var olive := _material(Color(0.27, 0.31, 0.19), 0.45, 0.5)
	var lid := _material(Color(0.20, 0.23, 0.14), 0.45, 0.5)
	var dark := _material(Color(0.12, 0.13, 0.16), 0.5, 0.5)
	var stencil := _material(Color(0.90, 0.74, 0.18), 0.0, 0.7)
	var brass := _material(Color(0.85, 0.62, 0.22), 0.6, 0.35)
	var w := 0.075
	var tall := 0.10
	var length := 0.15
	_box(root, Vector3(w, tall, length), Vector3(0.0, tall * 0.5, 0.0), olive)
	_box(root, Vector3(w + 0.008, 0.014, length + 0.008), Vector3(0.0, tall + 0.004, 0.0), lid)
	_box(root, Vector3(w + 0.004, 0.008, length + 0.004), Vector3(0.0, 0.004, 0.0), lid)
	for side: float in [-1.0, 1.0]:
		var face := side * w * 0.5
		# Two pressed ribs down each long face, the stencil band between them.
		for z: float in [-0.052, 0.052]:
			_box(root, Vector3(0.005, tall * 0.74, 0.010), Vector3(face, tall * 0.48, z), lid)
		_box(root, Vector3(0.002, 0.016, 0.070), Vector3(face, tall * 0.42, 0.0), stencil)
	# The latch over the lid's front end and the hinge along its back.
	_box(root, Vector3(0.024, 0.040, 0.006), Vector3(0.0, tall - 0.012, -length * 0.5 - 0.004), dark)
	_cylinder(root, 0.005, w * 0.8, Vector3(0.0, tall, length * 0.5 + 0.005), dark, Basis(Vector3.BACK, PI * 0.5))
	# The folding carry handle, standing a finger clear of the lid, behind the belt's slot.
	for z: float in [0.018, 0.058]:
		_box(root, Vector3(0.008, 0.016, 0.006), Vector3(0.018, tall + 0.018, z), dark)
	_cylinder(root, 0.0045, 0.052, Vector3(0.018, tall + 0.028, 0.038), dark, Basis(Vector3.RIGHT, PI * 0.5))
	var count := 7
	for i in count:
		var t := float(i) / float(count - 1)
		var at := Vector3(-0.012 - 0.05 * t * t, tall + 0.028 + 0.07 * t, 0.0)
		var along := Basis(Vector3.RIGHT, PI * 0.5)
		_cylinder(root, 0.0085, 0.05, at, brass, along)
		_cylinder(root, 0.006, 0.014, at + Vector3(0.0, 0.0, -0.032), dark, along)
		_box(root, Vector3(0.024, 0.006, 0.012), at + Vector3(0.0, -0.010, 0.012), dark,
			Basis(Vector3.BACK, deg_to_rad(55.0 * t)))
	return root


## A stick magazine for a real-sized pistol, machine pistol or rifle, 14 cm tall: a gunmetal body
## in three slightly curved segments (a banana, not a slab), raised ribs down both faces, a
## lighter floor plate with a lip, feed lips and a brass round showing at the top. Neutral greys: a hair of blue in them read as a blue plastic box under the sky. The kit those
## guns come from has no magazine, only a 6.5 cm cartridge, which inside a grip and a glove was
## nothing on screen: a reload where the gun lifted and nothing left it.
static func box_magazine() -> Node3D:
	var root := Node3D.new()
	root.name = "BoxMagazine"
	var body := _material(Color(0.21, 0.215, 0.22), 0.55, 0.45)
	var rib := _material(Color(0.34, 0.345, 0.35), 0.6, 0.4)
	var plate := _material(Color(0.45, 0.455, 0.46), 0.6, 0.35)
	var brass := _material(Color(0.85, 0.62, 0.22), 0.7, 0.3)
	# Three segments, each leaning a little more toward -Z, so the stick curves like a real one.
	var y := 0.012
	var z := 0.0
	for i in 3:
		var lean := deg_to_rad(4.0 * i)
		var seg := 0.042
		var mid := Vector3(0.0, y + seg * 0.5, z - seg * 0.5 * sin(lean))
		_box(root, Vector3(0.028, seg + 0.002, 0.042), mid, body, Basis(Vector3.RIGHT, -lean))
		for sx in [-1.0, 1.0]:
			_box(root, Vector3(0.0035, seg * 0.8, 0.032), mid + Vector3(sx * 0.0145, 0.0, 0.0), rib, Basis(Vector3.RIGHT, -lean))
		y += seg * cos(lean)
		z -= seg * sin(lean)
	_box(root, Vector3(0.036, 0.012, 0.052), Vector3(0.0, 0.006, 0.0), plate)
	_box(root, Vector3(0.030, 0.006, 0.010), Vector3(0.0, 0.015, 0.027), plate)
	_box(root, Vector3(0.030, 0.008, 0.044), Vector3(0.0, y + 0.002, z), rib)
	_cylinder(root, 0.0075, 0.03, Vector3(0.0, y + 0.012, z + 0.004), brass, Basis(Vector3.RIGHT, PI * 0.5))
	return root


## A round drum magazine for a drum-fed gun, 14 cm across and 6 cm wide (along X), standing on a
## short neck that seats in the well: a banded gunmetal drum with brass-coloured hub caps, a
## lighter rim, radial ribs round the face and a round showing in the neck.
static func drum_magazine() -> Node3D:
	var root := Node3D.new()
	root.name = "DrumMagazine"
	var body := _material(Color(0.23, 0.235, 0.24), 0.55, 0.45)
	var rim := _material(Color(0.45, 0.455, 0.46), 0.6, 0.35)
	var rib := _material(Color(0.34, 0.345, 0.35), 0.6, 0.4)
	var brass := _material(Color(0.85, 0.62, 0.22), 0.7, 0.3)
	var along_x := Basis(Vector3.BACK, PI * 0.5)
	var centre := Vector3(0.0, 0.085, 0.0)
	_box(root, Vector3(0.030, 0.030, 0.040), Vector3(0.0, 0.015, 0.0), body)
	_box(root, Vector3(0.036, 0.008, 0.046), Vector3(0.0, 0.004, 0.0), rim)
	_cylinder(root, 0.068, 0.056, centre, body, along_x)
	for sx in [-1.0, 1.0]:
		_cylinder(root, 0.071, 0.006, centre + Vector3(sx * 0.030, 0.0, 0.0), rim, along_x)
		_cylinder(root, 0.024, 0.008, centre + Vector3(sx * 0.031, 0.0, 0.0), brass, along_x)
		_cylinder(root, 0.010, 0.012, centre + Vector3(sx * 0.033, 0.0, 0.0), rib, along_x)
	for i in 8:
		var a := TAU * float(i) / 8.0
		var out := Vector3(0.0, cos(a), sin(a))
		_box(root, Vector3(0.060, 0.008, 0.012), centre + out * 0.066, rib,
			Basis(Vector3.RIGHT, -a))
	_cylinder(root, 0.0075, 0.03, Vector3(0.0, 0.034, 0.0), brass, Basis(Vector3.RIGHT, PI * 0.5))
	return root


static func _material(colour: Color, metal: float, rough: float, glow: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = colour
	m.metallic = metal
	m.roughness = rough
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = colour
		m.emission_energy_multiplier = glow
	return m


static func _cylinder(root: Node3D, radius: float, height: float, at: Vector3,
		material: Material, basis: Basis = Basis.IDENTITY) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 12
	mesh.rings = 1
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.transform = Transform3D(basis, at)
	root.add_child(node)


static func _box(root: Node3D, size: Vector3, at: Vector3, material: Material,
		basis: Basis = Basis.IDENTITY) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.transform = Transform3D(basis, at)
	root.add_child(node)
