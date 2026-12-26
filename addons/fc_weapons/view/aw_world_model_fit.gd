@tool
extends "aw_world_model_inspect.gd"

## Fitting half of [AwWorldModel], split out for file size: dressing the gun with its attachments, its
## shadows, the support hand point and the dropped magazine. Behaviour lives in [AwWorldModel], which extends this.

const Dress := preload("aw_attachment_dress.gd")
const MagCarve := preload("aw_mag_carve.gd")
const HandReach := preload("aw_hand_reach.gd")
## A `view_parts` colour in the open sun is this much darker than under the first-person light, and its wood has the
## first-person grain ([member AwViewModel.finish_wood_grain]).
const PART_SHADE := 0.25
const PART_GRAIN := 70.0
## A darkened `view_parts` colour is at least this bright: the grenade launcher's cylinder drew as a black hole in the shade.
const PART_FLOOR := 0.16
## The grey [member world_lift] mixes in (sRGB): dark parkerised steel, about the mean of the guns that need it.
const LIFT_TONE := 0.25
const Housing := preload("aw_scope_housing.gd")
## The support hand's handguard node on a third-person model (API 66), and the meta marking the one the fit placed.
const FORE_END := "fore_end"
const FORE_END_META := &"aw_fore_end"
var _art: AwWeaponVisual = null
var _dressed: Dictionary = {}
var _fit_code: int = -1
var _fitting: GSWeaponFitting = null
## The third-person model's own extra parts (art parts and the `world_scope` tube).
var _attachments: Array[Node3D] = []
var _id: StringName = &""
var _weapon: Node3D = null
## The catalogue [method on_fitted] decodes a replicated fitting against; the arsenal's own.
var attachments: GSWeaponAttachments = null
var _holder: Node3D = null
var _mag: Node3D = null
var _mag_local := Transform3D.IDENTITY
## Whether [member _mag] is the model's own magazine node (the row's `mag_node`), put back rather than merged back.
var _mag_own := false
var _support_local := Vector3.INF
## The ejection port in the model's space, measured on the first shot after an equip (INF until then).
var _eject_local: Vector3 = Vector3.INF

@export_group("Behaviour")

## Whether the weapon casts a shadow. On by default because a weapon with no shadow floats, and a floating weapon
## is one of the few third-person artefacts a player will actually mention.
@export var cast_shadow: bool = true


## Draws [param fitting]'s attachments on the weapon in hand, and moves the muzzle to the suppressor's end.
# hot-script: once when the attachments change, not per frame
func set_fitting(fitting: GSWeaponFitting) -> void:
	_fitting = fitting.duplicate_fitting() if fitting != null else null
	if _weapon == null or _art == null:
		return
	_dressed = Dress.apply(_weapon, _fitting, _art.model_forward, _dressed)
	_wake()  # The library's wall probe holds the muzzle, which a suppressor moves.
	_apply_shadows()
	_show_scope_housing()


## The model's own third-person scope tube (`world_scope`) goes while a fitted optic replaces the gun's scope.
func _show_scope_housing() -> void:
	for node: Node3D in _attachments:
		if node.has_meta(Housing.TAG):
			node.visible = not bool(_dressed.get("replaced", false))


## Follows a carrier's replicated [code]net_fitted[/code] [param code]; needs [member attachments] to decode it.
func on_fitted(code: int) -> void:
	if code == _fit_code or attachments == null or _id == &"":
		return
	_fit_code = code
	var base := AwWeaponCatalogue.shared().get_def(_id)
	if base != null and attachments.code_bits(base) <= GSWeaponNetSync.FITTED_BITS:
		set_fitting(attachments.decode(base, code))


## Where the spent case leaves this gun in the world: the same port the first-person rig throws from. Effects only.
func eject_transform() -> Transform3D:
	if _weapon == null:
		return global_transform
	if not _eject_local.is_finite():
		_eject_local = HandReach.eject_local(_weapon, _art)
	var world := _weapon.global_transform
	return Transform3D(world.basis.orthonormalized(), world * _eject_local)


## The case port of the gun in hand, asked again when the case leaves it ([method AwShotFx.play_eject]); invalid with no gun.
func eject_follow() -> Callable:
	return _eject_port_of.bind(_weapon.get_instance_id()) if _weapon != null else Callable()  # perf-lint: allow dynamic_call bound once a shot, to the gun that fired


## A non-finite origin once another gun is in hand: the case stayed in the one put away.
func _eject_port_of(gun: int) -> Transform3D:
	if _weapon == null or _weapon.get_instance_id() != gun:
		return Transform3D(Basis.IDENTITY, Vector3.INF)
	return eject_transform()


## Which way the barrel points in the world: the art's forward through the model's basis.
func muzzle_direction() -> Vector3:
	if _weapon == null or _art == null:
		return -global_basis.z.normalized()

	return (_weapon.global_basis * _art.model_forward).normalized()


## The reload's magazine: the model's own magazine node (the row's `mag_node`), else split out of the gun on the reload's
## first frame (the first person view measured where it sits); pulled out with the support hand, carried to the belt and
## back, and seated. Without the own node the rifle reloaded for others with its magazine seated throughout (FC judge D4).
func _detach_magazine() -> void:
	if _mag != null or _weapon == null or _art == null or not _support_local.is_finite():
		return
	if _art.hide_during_reload != &"":
		_mag = Dress.carried_magazine(_weapon.find_child(String(_art.hide_during_reload), true, false) as Node3D, _dressed)
		_mag_own = _mag != null
		if _mag != null:
			_mag_local = _mag.transform
		return
	var box := MagCarve.recall(_art.model_path, _art.reload)
	if box.size == Vector3.ZERO:
		return
	_mag = MagCarve.carve(_weapon, _holder, Transform3D.IDENTITY, box, MagCarve.key_of(_art.model_path, box), MagCarve.takes_whole(_art.model_path))
	if _mag != null:
		_mag_local = _mag.transform
		_apply_shadows()


## Where the support hand holds [param art]'s model, in the holder's space: its own `support_grip`, else
## the fractions [member AwWeaponVisual.fore_along] and [member AwWeaponVisual.fore_up] over the mesh's bounds.
## A `fore_end` node the model's own GLB carries wins over both.
func _support_point_for(art: AwWeaponVisual) -> Vector3:
	if _weapon != null:
		var own := _weapon.find_child(FORE_END, true, false) as Node3D
		if own != null and not own.has_meta(FORE_END_META):
			var at := own.position
			var walk := own.get_parent()
			while walk != null and walk != _weapon:
				if walk is Node3D:
					at = (walk as Node3D).transform * at
				walk = walk.get_parent()
			return _weapon.transform * at
	if art.world_support_grip.is_finite():
		return art.world_support_grip
	if art.support_grip.is_finite():
		return art.support_grip
	if _weapon == null:
		return Vector3.INF
	var box := AABB()
	var seeded := false
	for mi in _meshes(_weapon):
		if mi.mesh == null:
			continue
		var to_holder := Transform3D.IDENTITY
		var walk: Node = mi
		while walk != null and walk != _holder:
			if walk is Node3D:
				to_holder = (walk as Node3D).transform * to_holder
			walk = walk.get_parent()
		var part := to_holder * mi.mesh.get_aabb()
		box = part if not seeded else box.merge(part)
		seeded = true
	if not seeded:
		return Vector3.INF
	var forward := art.model_forward.normalized()
	var t_min := INF
	var t_max := -INF
	for i in 8:
		var t := box.get_endpoint(i).dot(forward)
		t_min = minf(t_min, t)
		t_max = maxf(t_max, t)
	var centre := box.get_center()
	var point := centre - forward * centre.dot(forward) + forward * lerpf(t_min, t_max, art.fore_along)
	point.y = box.position.y + box.size.y * art.fore_up
	return point


## Where the support hand holds the handguard in the world: the model's `fore_end` node, at [member _support_local] out of the
## holder, turned with the gun. The point a game's third-person arms reach for with the support hand (API 66); the
## holder's own transform with no gun in hand.
func fore_end_transform() -> Transform3D:
	if _weapon == null or not _support_local.is_finite():
		return global_transform
	return Transform3D(_weapon.global_basis.orthonormalized(), _holder.global_transform * _support_local)


## Puts a Marker3D named `fore_end` on the model at [member _support_local], so the handguard hold is looked up by name like the
## muzzle; a GLB with its own `fore_end` keeps it. A spared model's marker is moved.
func _place_fore_end() -> void:
	if _weapon == null or not _support_local.is_finite():
		return
	var mark := _weapon.find_child(FORE_END, true, false) as Node3D
	if mark == null:
		mark = Marker3D.new()
		mark.name = FORE_END
		mark.set_meta(FORE_END_META, true)
		_weapon.add_child(mark)
	if mark.has_meta(FORE_END_META):
		mark.transform = Transform3D(Basis.IDENTITY, _weapon.transform.affine_inverse() * _support_local)


func _apply_shadows() -> void:
	var mode := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow \
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# The holder, not self: the shot and charge effects hang off self too, and their pooled quads keep shadows off on purpose.
	# Walking self turned every tracer and flash on a re-fitted gun into a shadow caster (hundreds of surfaces in a 32-player match).
	if _holder == null:
		return
	for mesh in _meshes(_holder):
		mesh.cast_shadow = mode


## Matte copies of the imported materials, by the source material's instance id: made once per material, shared by every carrier.
static var _matte_materials: Dictionary[String, BaseMaterial3D] = {}


## Gives the model's surfaces [param art]'s `world_matte` finish as surface overrides (the imported materials stay as they are:
## the first-person model shares them). Off (a negative `world_matte`) clears any override a spare kept from an earlier art.
func _apply_matte(art: AwWeaponVisual) -> void:
	if _weapon == null:
		return
	for mesh in _meshes(_weapon):
		if mesh.mesh == null:
			continue
		for i in mesh.mesh.get_surface_count():
			mesh.set_surface_override_material(i, world_override(art, String(mesh.name), mesh.mesh.surface_get_material(i)))


## The override [param art]'s third-person copy draws the surface of mesh [param part] with (null: [param source] as
## imported): matte and tinted, and flat in the first-person model's colour on a `view_parts` mesh (the shotgun's pump).
# hot-script: builds each material once when a model is dressed, cached; nothing here runs per tick or frame
static func world_override(art: AwWeaponVisual, part: String, source: Material) -> Material:
	if art.world_matte < 0.0 or source == null:
		return null
	var tint: Color = art.world_tints.get(String(source.resource_name), Color(0, 0, 0, 0))
	var matte := _matte_of(source, art.world_matte, art.world_matte_rough, art.world_matte_specular, tint, art.world_lift)
	var colour: Color = art.view_parts.get(part, Color(0, 0, 0, 0))
	var base := (matte if matte != null else source) as BaseMaterial3D
	if colour.a <= 0.0 or base == null:
		return matte
	var key := "%d/%s" % [base.get_instance_id(), colour.to_html()]  # perf-lint: allow string_build once per surface, when a model is dressed
	if not _matte_materials.has(key):
		var painted := base.duplicate() as BaseMaterial3D  # perf-lint: allow alloc once per material and colour, cached
		painted.albedo_texture = null
		painted.detail_enabled = false  # the lift is for a texture; wood lays its own grain below
		var shaded := colour.darkened(PART_SHADE)
		shaded.v = maxf(shaded.v, PART_FLOOR)
		painted.albedo_color = shaded
		painted.metallic = 0.0
		painted.metallic_texture = null
		if AwWeaponFinish.is_wood_colour(colour):
			AwWeaponFinish.wood(painted, PART_GRAIN)
		_matte_materials[key] = painted
	return _matte_materials[key]


## A matte copy of [param source], or null when it is already as matte, untinted, unlifted and has no occlusion map;
## [param tint] (alpha 0 = none) replaces its base colour. The occlusion map goes: it scales the ambient light, which is all
## a gun in the shade has, and most of these maps are near 0 over whole parts, so the gun was a black cut-out there.
# hot-script: builds each material once when a model is dressed, cached; nothing here runs per tick or frame
static func _matte_of(source: Material, metal: float, rough: float, specular: float = 0.3, tint := Color(0, 0, 0, 0), lift := 0.0) -> Material:
	# Glossy glass (a lens, metallic 0) mirrors the sky as much as bare metal does: it is dulled too.
	if not (source is BaseMaterial3D) or (tint.a <= 0.0 and lift <= 0.0 and (source as BaseMaterial3D).ao_texture == null and (source as BaseMaterial3D).metallic <= metal and (source as BaseMaterial3D).roughness >= rough and (source as BaseMaterial3D).metallic_specular <= specular):
		return null
	var key := "%d/%.3f/%.3f/%.3f/%s/%.3f" % [source.get_instance_id(), metal, rough, specular, tint.to_html(), lift]  # perf-lint: allow string_build once per surface, when a model is dressed
	if not _matte_materials.has(key):
		var matte := source.duplicate() as BaseMaterial3D  # perf-lint: allow alloc once per source material, cached
		if tint.a > 0.0:
			matte.albedo_color = tint
		# The maps scale these numbers, so they go too: a glossy texel under a high factor still mirrored the sky (a blue scope).
		matte.metallic = minf(matte.metallic, metal)
		matte.metallic_texture = null
		matte.roughness = maxf(matte.roughness, rough)
		matte.roughness_texture = null
		matte.metallic_specular = minf(matte.metallic_specular, specular)
		matte.ao_enabled = false
		matte.ao_texture = null
		if lift > 0.0:
			matte.detail_enabled = true
			matte.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MIX
			matte.detail_albedo = _lift_map(lift)
		_matte_materials[key] = matte
	return _matte_materials[key]


## The flat grey the detail layer mixes in at weight [param lift], by weight in 1/255.
static var _lift_maps: Dictionary[int, ImageTexture] = {}


# hot-script: one 4x4 texture per weight, made once
static func _lift_map(lift: float) -> ImageTexture:
	var weight := clampi(roundi(lift * 255.0), 0, 255)
	if not _lift_maps.has(weight):
		var image := Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
		image.fill(Color(LIFT_TONE, LIFT_TONE, LIFT_TONE, weight / 255.0))
		_lift_maps[weight] = ImageTexture.create_from_image(image)
	return _lift_maps[weight]


func _meshes(node: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []

	if node is MeshInstance3D:
		out.append(node)

	for child in node.get_children():
		out.append_array(_meshes(child))

	return out
