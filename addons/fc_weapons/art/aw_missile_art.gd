class_name AwMissileArt
extends RefCounted

## A launcher fires the round its reload loads (an [AwReloadParts] part): the rocket, or the revolver's 40 mm projectile with no
## case (a cased round draws as a cube in flight). The models show no loaded round, so nothing is left in the tube after a shot.
## Every round is centred on its middle with its nose toward -Z, so a host points it along the velocity.

const ReloadParts := preload("../view/aw_reload_parts.gd")

## Weapon id -> [reload part that flies for it (its +Y turned to -Z), scale]. The quad launcher's tubes take a smaller rocket.
const ROUNDS := {
	&"launcher": [&"res://addons/fc_weapons/assets/models/pg7v_round.glb", 1.0],
	&"quad_launcher": [&"res://addons/fc_weapons/assets/models/m74_round.glb", 1.0],
	&"carl_gustaf": [&"res://addons/fc_weapons/assets/models/heat84_round.glb", 1.0],
	&"javelin": [&"res://addons/fc_weapons/assets/models/javelin_missile.glb", 1.0],
	&"stinger": [&"res://addons/fc_weapons/assets/models/stinger_missile.glb", 1.0],
	&"grenade_launcher": [&"grenade_shot", 1.0],
	&"mgl_m32": [&"grenade_shot", 1.0],
}

## Rows another pack's art brought ([method register]); [constant ROUNDS] wins over them.
static var _registered := {}


## Registers [param reload]'s `round` when it names a model of its own.
static func register_row(weapon_id, reload: Dictionary) -> void:
	var fired := StringName(str(reload.get("round", "")))
	if is_model(fired):
		register(weapon_id, fired, float(reload.get("round_scale", 1.0)))


## Gives another pack's launcher its own missile: [param part] is a model path (nose +Y, origin at the nozzle) or a part name
## of [AwReloadParts]. An art row whose `reload.round` is a `res://` path is registered by [AwArtDress].
static func register(weapon_id: StringName, part: StringName, scale := 1.0) -> void:
	_registered[weapon_id] = [part, scale]


## Whether a row's `reload.round` names a model of its own, another pack's rocket, instead of a part here.
static func is_model(part: StringName) -> bool:
	return String(part).begins_with("res://")


## Whether [param part] is held, loaded and fired as a rocket.
static func is_rocket(part: StringName) -> bool:
	return part == &"rocket" or is_model(part)


## Whether [param id] fires a rocket: this pack's, or a registered pack's own.
static func fires_rocket(id: StringName) -> bool:
	var row := round_of(id)
	return not row.is_empty() and is_rocket(row[0])


## [code][part, scale][/code] for [param weapon_id], or empty when it flies nothing of its own.
static func round_of(weapon_id: StringName) -> Array:
	return ROUNDS[weapon_id] if ROUNDS.has(weapon_id) else _registered.get(weapon_id, [])


## Whether [param weapon_id] has a missile of its own.
static func has_missile(weapon_id: StringName) -> bool:
	return not round_of(weapon_id).is_empty()


## A new missile for [param weapon_id], or null when it has none, so the host draws its own. Its child `Body` holds the round.
static func build(weapon_id: StringName) -> Node3D:
	var row := round_of(weapon_id)
	if row.is_empty():
		return null
	var part := ReloadParts.build(row[0])
	if part == null:
		return null
	var turn := Basis(Vector3.RIGHT, -PI * 0.5).scaled(Vector3.ONE * float(row[1]))
	var box := _bounds(part, Transform3D.IDENTITY)
	part.name = "Body"
	part.transform = Transform3D(turn, -(turn * box.get_center()))
	var root := Node3D.new()
	root.name = "Missile"
	root.add_child(part)
	return root


## The box around every mesh under [param node], in the space [param xf] puts it in.
static func _bounds(node: Node3D, xf: Transform3D) -> AABB:
	var box := AABB()
	var seen := false
	var here := xf * node.transform if node != null else xf
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		box = here * (node as MeshInstance3D).mesh.get_aabb()
		seen = true
	for child: Node in node.get_children():
		if child is Node3D:
			var got := _bounds(child as Node3D, here)
			if got.size != Vector3.ZERO:
				box = got if not seen else box.merge(got)
				seen = true
	return box
