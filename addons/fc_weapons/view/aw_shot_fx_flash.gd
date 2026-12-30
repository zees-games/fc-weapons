extends "aw_shot_fx_native.gd"

## Flash, pooled-effect and lifetime half of AwShotFx, split out for file size: the muzzle flash, its light,
## and the live-effect list every effect is added to. Behaviour lives in [AwShotFx], which extends this.

## Most effects alive at once, per carrier.
const MAX_LIVE := 48
## Every render layer: a light's default cull mask, given back to a pooled light the view used last.

## Each class's flash and case ([AwWeaponSound] class; unlisted = rifle's, no `case` ejects nothing): `size` (1 = 12 cm), `light`, `petals`, `length`, `case`/`dia` (true cartridge metres), `hull` (shotgun red). `fan`/`fan_out` splay petals off the bore
## (crossed petals alone are seen end-on at the hip), `fp_across`/`fp_length`/`petal_life`/`petal_hold` keep the star, `fp_up` is the case's upward share, `delay` is when it leaves:
## the cycle's rearmost point (AwViewModelState.CYCLE_WAIT + cycle_time * 0.4; lifted bolt: CYCLE_WAIT + cycle_time * 0.415; gs-sim's GSSimWeaponCycle has the stroke).
const FLASH := {
	AwWeaponSound.LIGHT: {"size": 0.7, "light": 0.7, "petals": 2, "length": 0.9, "case": 0.019, "dia": 0.0099},
	AwWeaponSound.SUPPRESSED: {"size": 0.3, "light": 0.15, "petals": 1, "length": 0.6, "case": 0.019, "dia": 0.0099},
	AwWeaponSound.SMG: {"size": 0.75, "light": 0.75, "petals": 2, "length": 0.9, "case": 0.019, "dia": 0.0099},
	AwWeaponSound.MAGNUM: {"size": 1.15, "light": 1.1, "petals": 3, "length": 1.0},
	AwWeaponSound.RIFLE: {"size": 1.0, "light": 1.0, "petals": 2, "length": 1.0, "case": 0.039, "dia": 0.0113},
	AwWeaponSound.HEAVY: {"size": 1.25, "light": 1.25, "petals": 3, "length": 1.1, "case": 0.051, "dia": 0.0119},
	AwWeaponSound.SNIPER: {"size": 1.25, "light": 1.4, "petals": 2, "length": 1.3, "case": 0.051, "dia": 0.0119, "delay": 0.49},
	AwWeaponSound.SHOTGUN: {"size": 1.6, "light": 1.5, "petals": 4, "length": 0.9, "case": 0.070, "dia": 0.0205, "hull": true, "delay": 0.30,
		"fan": 6, "fan_out": 62.0, "fp_across": 0.15, "fp_length": 0.17, "petal_life": 0.1, "petal_hold": 0.5},
	AwWeaponSound.MINIGUN: {"size": 1.1, "light": 0.9, "petals": 3, "length": 1.2, "case": 0.051, "dia": 0.0119},
	AwWeaponSound.LAUNCHER: {"size": 2.0, "light": 1.8, "petals": 4, "length": 1.4, "fp_across": 0.16, "fp_ahead": 0.07},
	# The pack's finer sound classes (AwWeaponPack.SOUND_CLASSES): without a row they drew a rifle's flash and threw no case.
	&"mpistol": {"size": 0.7, "light": 0.7, "petals": 2, "length": 0.8, "case": 0.019, "dia": 0.0099},
	&"derringer": {"size": 0.9, "light": 0.9, "petals": 3, "length": 0.7},
	&"carbine": {"size": 0.9, "light": 0.9, "petals": 2, "length": 0.9, "case": 0.045, "dia": 0.0096},
	&"battle": {"size": 1.2, "light": 1.2, "petals": 3, "length": 1.1, "case": 0.051, "dia": 0.0119},
	&"marksman": {"size": 1.2, "light": 1.3, "petals": 2, "length": 1.2, "case": 0.051, "dia": 0.0119},
	&"lmg": {"size": 1.2, "light": 0.6, "light_reach": 1.1, "petals": 3, "length": 1.1, "case": 0.051, "dia": 0.0119, "fp_up": Vector2(-0.9, -0.5)},
	&"autoshot": {"size": 1.5, "light": 1.4, "petals": 4, "length": 0.9, "case": 0.070, "dia": 0.0205, "hull": true,
		"fan": 6, "fan_out": 62.0, "fp_across": 0.14, "fp_length": 0.15, "petal_life": 0.08, "petal_hold": 0.4},
	&"grenade": {"size": 1.1, "light": 1.0, "petals": 3, "length": 0.8},
	&"rail": {"size": 1.1, "light": 1.2, "petals": 2, "length": 1.6},
	# The Rail Rifle's own class (AwWeaponSound.WEAPONS) and the game's &"rail" (AwWeaponPack.SOUND_CLASSES) are one flash.
	AwWeaponSound.CHARGE: {"size": 1.1, "light": 1.2, "petals": 2, "length": 1.6},
}

@export_group("Muzzle flash")

## Draw gs-fx's `GSMuzzleFlash` (sized by the profile's `extra.muzzle_flash`, else the weapon class) when gs-fx is linked; off, or without gs-fx, the procedural flash below is drawn.
@export var binbun_flash: bool = true

## Where a weapon's `extra.muzzle_flash` is read from; the rig sets it. Without it the class decides.
var catalogue: GSWeaponCatalogue = null

## Multiplier on every flash's size, on top of the weapon class's own ([constant FLASH]).
@export_range(0.0, 3.0, 0.05) var flash_scale: float = 1.0

## Size of a first-person flash on top of everything else; the rig sets it below 1 while the view is aimed: a scope magnifies the flash with the world, and over bare sights a full flash hides the target.
var first_person_flash_scale: float = 1.0

## The gun firing has a suppressor on: its flash is the suppressed class's, whatever its own. Set before every shot by whoever draws it.
var suppressed: bool = false
## A flash hider on the held gun: smoke, but no flash and no flash light.
var flash_hidden: bool = false

## The drawn gun the next shot comes from, which its barrel's heat is kept by and its smoke follows. Set before every shot by
## whoever draws it and used up by it; with none a shot leaves its puff and heats nothing.
var barrel_node: Node3D = null
## The wind the smoke drifts in, m/s: the weather's, written by the game.
static var smoke_wind := Vector3.ZERO
## The effects quality the smoke is drawn at, 0 (low) to 3 (ultra), written by the game's settings.
static var smoke_quality: int = 3

## The render layer (1 to 20, 0 for none) a first-person flash's drawn parts go on: the view's own, so the shooter's camera sees them and nobody
## else's does (another camera would see a flare at the view's muzzle, not the gun's). The rig sets it to the view layer; its light is limited to that layer too.
var first_person_layer: int = 0

## Multiplier on the flash's light. 0 draws no light at all.
@export_range(0.0, 3.0, 0.05) var flash_light_scale: float = 1.0

## Most flash lights alive at once, per carrier. A held minigun asks for one per shot and each
## lives 0.06 s, so without a cap it is a light per frame; past the cap the flash is drawn
## without its light.
@export_range(0, 8) var max_flash_lights: int = 2

## Physics layers the presentation ray stops on, and the walls that hide another shooter's flash light.
@export_flags_3d_physics var collision_mask: int = 0xFFFFFFFF

## Pooled gs-fx flashes by `category/size name/first person`.
var _pack_flashes: Dictionary = {}

## The last [method _pack_flash] put a flash on screen (and its light), so the core is drawn without a second light.
var _pack_drew := false

## The pack flash node the last [method _pack_flash] drew, so a first-person flash can follow the muzzle.
var _pack_node: Node3D = null

## Reused flash lights and quads (gs-fx), so a shot builds and frees no node.
var _lights: GSFxLightPool = null
var _meshes: GSFxMeshPool = null

## The barrel's smoke for this shot, drawn by the node every shooter shares ([AwFxPool]). Read off the weapon, not the sound
## class: a suppressor hides the flash, not the smoke.
# hot-script: once a shot, hands the library its numbers
func _barrel_smoke(muzzle: Transform3D, id: StringName, first_person: bool, follow: Callable) -> void:
	var gun := barrel_node if is_instance_valid(barrel_node) else null
	barrel_node = null
	var size := first_person_flash_scale if first_person else 1.0
	if rules.barrel_smoke <= 0.0 or size <= 0.0 or id == &"":
		return
	if not first_person and _too_far(muzzle.origin, rules.smoke_distance):
		return
	var smoke := AwFxPool.barrel_smoke(self)
	if smoke != null:
		# A watched gun's effects have no catalogue of their own.
		var def: GSWeaponDef = (catalogue if catalogue != null else AwWeaponCatalogue.shared()).get_def(id)
		smoke.fired(def, gun, muzzle, first_person_layer if first_person else -1, size, follow.is_valid())


## Whether [param id] fires a rocket, whose motor blows out of the tube's rear; a grenade launcher shares the launcher's report but not its blast.
static func fires_rocket(id: StringName) -> bool:
	return AwMissileArt.fires_rocket(id)


## Puts [param node] and everything under it that draws on [member first_person_layer] (nothing when it is 0).
func _on_view_layer(node: Node) -> void:
	if first_person_layer <= 0 or node == null or not is_instance_valid(node):
		return
	if node is VisualInstance3D and not node is Light3D:
		(node as VisualInstance3D).layers = 1 << (first_person_layer - 1)
	for child in node.get_children():
		_on_view_layer(child)


## Weapon class to the gs-fx category `GSMuzzleFlash.size_for` sizes by.
const CLASS_CATEGORY := {
	AwWeaponSound.LIGHT: "pistol", AwWeaponSound.MAGNUM: "magnum", AwWeaponSound.SMG: "smg",
	AwWeaponSound.RIFLE: "rifle", AwWeaponSound.HEAVY: "dmr", AwWeaponSound.SNIPER: "sniper",
	AwWeaponSound.SHOTGUN: "shotgun", AwWeaponSound.MINIGUN: "lmg", AwWeaponSound.LAUNCHER: "rifle",
	AwWeaponSound.CHARGE: "rifle", &"mpistol": "smg", &"derringer": "revolver", &"carbine": "carbine",
	&"battle": "dmr", &"marksman": "dmr", &"lmg": "lmg", &"autoshot": "shotgun", &"grenade": "carbine", &"rail": "rifle",
}

## First-person pack flash size over the gs-fx category's, where that undersells ("magnum", "lmg", "dmr" are MEDIUM like a
## rifle): a free scale, no other art. A launcher is shrunk: a grown flash covers the sight and draws a 600 px white disc at
## the hip; rockets and grenades show little muzzle fire.
const PACK_GROW := {
	AwWeaponSound.MAGNUM: 1.35, AwWeaponSound.HEAVY: 1.35, AwWeaponSound.MINIGUN: 1.4,
	&"battle": 1.25, &"marksman": 1.3, &"lmg": 1.3, &"derringer": 1.2,
	AwWeaponSound.LAUNCHER: 0.45, &"grenade": 0.55,
}

## Scale of a pack flash seen from outside: gs-fx art is sized for a view model, and at 1 it is as long as a carrier's torso.
const THIRD_PERSON_PACK_SCALE := 0.45

## The Binbun flash materials a first-person flash was given, by the shared original: see [method _unfade].
var _unfaded: Dictionary = {}

## Turns the art's proximity fade off on a first-person flash, once, when attached: gs-fx fades it over [member GSMuzzleFlashConfig.first_person_fade] (0.6 m) in front
## of the depth behind it, which in first person is the gun's own barrel, so only the core quad showed. The art's materials are shared by every copy, so this flash gets
## its own copies (one per original, shared by its pool) with the fade off, drawn over the gun ([method over_shader]) so the receiver does not hide them either.
func _unfade(flash: Node) -> void:
	for node: Node in flash.find_children("*", "GeometryInstance3D", true, false):
		var geo := node as GeometryInstance3D
		var mat := geo.material_override as ShaderMaterial
		if mat == null:
			continue
		if not _unfaded.has(mat):
			var own := mat.duplicate() as ShaderMaterial
			own.shader = over_shader(mat.shader)
			# Set again after the shader swap, so no value of the art's is lost with it.
			for u: Dictionary in mat.shader.get_shader_uniform_list():
				own.set_shader_parameter(u["name"], mat.get_shader_parameter(u["name"]))
			own.set_shader_parameter("proximity_fade", false)
			# Over the core quad and petals (priority 1), so the art's shape reads on top of the glow.
			own.render_priority = 2
			_unfaded[mat] = own
			_unfaded[own] = own
		geo.material_override = _unfaded[mat]


## True when every shader material under a first-person [param flash] draws without the proximity fade and over the
## gun. For the selftest.
static func is_unfaded(flash: Node) -> bool:
	for node: Node in flash.find_children("*", "GeometryInstance3D", true, false):
		var mat := (node as GeometryInstance3D).material_override as ShaderMaterial
		if mat == null:
			continue
		if bool(mat.get_shader_parameter("proximity_fade")) or mat.shader == null \
				or not mat.shader.code.contains("depth_test_disabled"):
			return false
	return true

## Frees the least recently fired pooled flashes until one more fits under [member AwShotFxRules.flash_keep] (0 keeps all).
func _trim_pack_flashes() -> void:
	var keep: int = rules.flash_keep
	if keep <= 0:
		return
	for key: Variant in _pack_flashes.keys():
		if _pack_flashes.size() < keep:
			break
		var old: Variant = _pack_flashes[key]
		if old != null and is_instance_valid(old):
			if old == _pack_node:
				continue
			(old as Node).queue_free()
		_pack_flashes.erase(key)


## Whether a flash is drawn over the gun firing it: first person at the hip only. Over the sights the muzzle is behind the gun's own body, and a
## flash drawn through it sat in the middle of the receiver; depth-tested, only what clears the gun is seen.
# hot-script: hook a flag read once a shot when its flash is drawn
func _through_gun(first_person: bool) -> bool:
	return first_person and first_person_flash_scale >= 1.0


## One pooled flash per size and view, moved to the muzzle for each shot. False only when gs-fx is not linked; size none, quality off and a headless server draw nothing and count as handled.
func _pack_flash(muzzle: Transform3D, weapon_class: StringName, id: StringName, first_person: bool) -> bool:
	if not ResourceLoader.exists(GSWeaponMuzzle.SCRIPT_PATH):
		return false
	var def: GSWeaponDef = catalogue.get_def(id) if catalogue != null and catalogue.has(id) else null
	var category: String = CLASS_CATEGORY.get(weapon_class, "rifle")
	var shared: Node3D = null if first_person else _fx_pool().shared_flash(category, def, weapon_class == AwWeaponSound.SUPPRESSED)
	if shared != null:
		# Not this node's child, so this node's being hidden has to be asked.
		if is_visible_in_tree():
			shared.global_transform = muzzle
			shared.scale = Vector3.ONE * THIRD_PERSON_PACK_SCALE
			_pack_node = shared
			GSWeaponMuzzle.fire(shared)
			_pack_drew = true
		return true
	var through := _through_gun(first_person)
	var key := "%s/%s/%s/%s" % [category, GSWeaponMuzzle.flash_name(def), first_person, through]
	var fresh := false
	if not _pack_flashes.has(key) or (_pack_flashes[key] != null and not is_instance_valid(_pack_flashes[key])):
		_trim_pack_flashes()
		var made := GSWeaponMuzzle.attach(self, category, def, first_person, weapon_class == AwWeaponSound.SUPPRESSED)
		if made != null:
			made.top_level = true
		_pack_flashes[key] = made
		fresh = true
	var flash: Node3D = _pack_flashes[key]
	if flash == null:
		return true
	# Most recently fired last, so the trim frees the longest unused.
	_pack_flashes.erase(key)
	_pack_flashes[key] = flash
	flash.global_transform = muzzle
	_pack_node = flash
	var grow: float = float(PACK_GROW.get(weapon_class, 1.0)) if first_person else 1.0
	flash.scale = Vector3.ONE * (first_person_flash_scale * grow if first_person else THIRD_PERSON_PACK_SCALE)
	GSWeaponMuzzle.fire(flash)
	if first_person:
		# After fire: a flash built without a spare makes its pool of parts inside its first fire.
		_on_view_layer(flash)
	if fresh and through:
		# After fire: a flash attached without a spare builds its pool inside its first fire.
		_unfade(flash)
	_pack_drew = true
	return true

## Effects this shooter may keep alive at once.
## An effect's, mark's or shell's node, or null once it is freed: a typed read of a freed instance
## errors ("freed instance"), as a map change or a pooled clear frees nodes the lists still hold.
static func _node_of(entry: Dictionary) -> Node3D:
	var held: Variant = entry.get("node")
	return held as Node3D if is_instance_valid(held) else null


var _reseat_queued: bool = false


## A carried gun is posed and kicked by its skeleton, whose update is deferred: it lands after every [method _process], so a
## piece placed there is drawn a kick behind the barrel. Queues one more placing behind that update.
func _queue_reseat() -> void:
	if not _reseat_queued:
		_reseat_queued = true
		_reseat_later.call_deferred()  # perf-lint: allow dynamic_call deferred on purpose, once a frame a shooter


## Deferred twice: a shot fired between frames queues this before the skeleton is marked for its update.
func _reseat_later() -> void:
	_reseat.call_deferred()  # perf-lint: allow dynamic_call deferred on purpose, once a frame a shooter


## [AwShotFx] places them.
func _reseat() -> void:
	pass


func _mesh(mesh: Mesh, material: Material) -> MeshInstance3D:
	if _meshes == null:
		var plain := MeshInstance3D.new()
		plain.mesh = mesh
		plain.material_override = material
		plain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		plain.top_level = true
		add_child(plain)
		return plain
	var node := _meshes.acquire(mesh, Transform3D.IDENTITY, material)
	node.top_level = true
	node.transparency = 0.0
	# A quad the view layer had (a first-person flash or smoke) is back on the world's: reused for an impact it drew only in the view.
	node.layers = 1
	return node


## Gives a finished effect node back: a pooled quad or light is reused, anything else is freed.
func _dispose(node: Node) -> void:
	if not is_instance_valid(node):
		return
	if node is MeshInstance3D and node.get_parent() == _meshes:
		_meshes.release(node as MeshInstance3D)
	elif node is OmniLight3D and node.get_parent() == _lights:
		return  # the light pool's own timer takes it back
	else:
		node.queue_free()


## A case's throw (before its speed): out of the port, up by the profile's lift and a little back. A first-person case barely comes
## back toward the eye, and `fp_up` (a profile's) throws it out and down: a belt-fed gun's cases fall from under the receiver;
## thrown up they hung beside the muzzle in every frame of a long burst (real-match judge rm11-rm13, lmg D2).
func _case_throw(profile: Dictionary, out: Vector3, up: Vector3, back: Vector3) -> Vector3:  # perf-lint: allow untyped_array profile rows are loose data
	var lift: Vector2 = profile.get("fp_up", Vector2(0.5, 0.9)) if first_person else Vector2(0.5, 0.9)
	return out + up * randf_range(lift.x, lift.y) + back * randf_range(0.0, 0.08 if first_person else 0.35)
