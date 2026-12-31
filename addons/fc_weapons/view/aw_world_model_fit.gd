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
	GSSimWeaponPull.show_attachment(self, code)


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
	GSSimRigHooks.aw_detach_magazine(self)


## Where the support hand holds [param art]'s model, in the holder's space: its own `support_grip`, else
## the fractions [member AwWeaponVisual.fore_along] and [member AwWeaponVisual.fore_up] over the mesh's bounds.
## A `fore_end` node the model's own GLB carries wins over both.
func _support_point_for(art: AwWeaponVisual) -> Vector3:
	return ClassDB.class_call_static(&"GSSimRigHooks", &"aw_support_for", self, art)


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
	ClassDB.class_call_static(&"GSSimRigHooks", &"aw_shadows", self)


## Matte copies of the imported materials, by the source material's instance id: made once per material, shared by every carrier.
static var _matte_materials: Dictionary[String, BaseMaterial3D] = {}


## Gives the model's surfaces [param art]'s `world_matte` finish as surface overrides (the imported materials stay as they are:
## the first-person model shares them). Off (a negative `world_matte`) clears any override a spare kept from an earlier art.
func _apply_matte(art: AwWeaponVisual) -> void:
	ClassDB.class_call_static(&"GSSimRigHooks", &"world_matte", self, art)


## The override [param art]'s third-person copy draws the surface of mesh [param part] with (null: [param source] as
## imported): matte and tinted, and flat in the first-person model's colour on a `view_parts` mesh (the shotgun's pump).
# hot-script: builds each material once when a model is dressed, cached; nothing here runs per tick or frame
static func world_override(art: AwWeaponVisual, part: String, source: Material) -> Material:
	return ClassDB.class_call_static(&"GSSimRigHooks", &"world_override", art, part, source)


## A matte copy of [param source], or null when it is already as matte, untinted, unlifted and has no occlusion map;
## [param tint] (alpha 0 = none) replaces its base colour. The occlusion map goes: it scales the ambient light, which is all
## a gun in the shade has, and most of these maps are near 0 over whole parts, so the gun was a black cut-out there.
# hot-script: builds each material once when a model is dressed, cached; nothing here runs per tick or frame
static func _matte_of(source: Material, metal: float, rough: float, specular: float = 0.3, tint := Color(0, 0, 0, 0), lift := 0.0) -> Material:
	return ClassDB.class_call_static(&"GSSimRigHooks", &"matte_of", source, metal, rough, specular, tint, lift)


## The flat grey the detail layer mixes in at weight [param lift], by weight in 1/255.
static var _lift_maps: Dictionary[int, ImageTexture] = {}


# hot-script: one 4x4 texture per weight, made once
static func _lift_map(lift: float) -> ImageTexture:
	return ClassDB.class_call_static(&"GSSimRigHooks", &"lift_map", lift)


func _meshes(node: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []

	if node is MeshInstance3D:
		out.append(node)

	for child in node.get_children():
		out.append_array(_meshes(child))

	return out
