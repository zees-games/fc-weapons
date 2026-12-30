extends RefCounted

## What a suite needs of the shot crowd: a first-person muzzle flash with no round behind it, and what is drawn of it.

const ShotCrowd := preload("res://addons/fc_weapons/view/aw_shot_crowd.gd")


## Draws [param fx]'s own-view flash from [param muzzle], [param size] times its class's, and nothing else.
static func fire(fx: AwShotFx, muzzle: Transform3D, size: float, weapon_class: StringName, id: StringName) -> void:
	var crowd := fx._make_shot_crowd() as ShotCrowd
	if crowd != null:
		crowd.fire(fx, muzzle, PackedVector3Array(), ShotCrowd.ROUNDS, 0.0, 0.0, size, weapon_class, id, true, Callable())


## The light of [param fx]'s last shot, or null.
static func light_of(fx: AwShotFx) -> OmniLight3D:
	var lights := fx.shown_nodes().filter(func(node: Node3D) -> bool: return node is OmniLight3D)
	return lights.back() if not lights.is_empty() else null


## The flash cores and petals [param fx] shows, in its own view and in others'.
static func fires_of(fx: AwShotFx) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for through: bool in [true, false]:
		out.append_array(fx.shown_nodes(AwShotFx._flash_mat(through)))
		out.append_array(fx.shown_nodes(AwShotFx._petal_mat(through)))
	return out


## The backblast puffs [param fx] shows.
static func blast_of(fx: AwShotFx) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for shade in 3:
		out.append_array(fx.shown_nodes(AwShotFx._backblast_mat(shade)))
	return out
