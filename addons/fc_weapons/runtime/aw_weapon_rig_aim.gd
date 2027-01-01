@tool
extends "aw_weapon_rig_setup.gd"

## AwWeaponRig's aim. gs-sim's [code]GSSimRigTurn[/code] turns the barrel for a sprint carry or a wall, runs the aim-in
## ramp and scales the shot; this file holds what it asks of the pack's art and what a game reads back.

## gs-sim's tick of a rig.
static var _turn: RefCounted = GSNativeHooks.make(&"GSSimRigTurn", "weapon rigs do not tick")

## Layers a wall-pushed barrel stops on when the rig draws no shots itself (a server): the shot effects' default, every layer.
@export_flags_3d_physics var wall_shot_mask: int = 0xFFFFFFFF


func current_def() -> GSWeaponDef:
	return arsenal.current_def() if arsenal != null else null


var _art_table: Script = AwWeaponArtTable


func current_art() -> AwWeaponVisual:
	var def := current_def()
	return AwWeaponArtTable.table().get(def.id, null) if def != null else null


## Sideways speed last given to [method drive_view]; the wall shot tilts with it, as the drawn gun does. A server sets it from `context.extra[&"strafe"]` instead.
var _drive_strafe: float = 0.0


## The rotation (view space) a wall puts on the held gun's barrel for an eye at [param origin] looking along [param direction].
# hot-script: hook the world looks at the wall itself; asks this only for a weapon without a wall row. Per-tick work here: WRITE IT IN RUST.
func wall_barrel(origin: Vector3, direction: Vector3, art: AwWeaponVisual, speed: float, aim: float, strafe: float = 0.0) -> Basis:
	if _turn == null or art == null:
		return Basis.IDENTITY
	return _turn.call(&"wall_barrel", self, origin, direction, art, speed, aim, strafe, AwWallSlam.bound_first)  # perf-lint: allow dynamic_call one native call runs the whole step


## The sprint carry's rotation in degrees for art that sets none.
# native-twin: GSSimRigHooks.sprint_view
func _sprint_rotation(art: AwWeaponVisual) -> Vector3:
	return AwWeaponArtTable.sprint_view(art.pose)[1]


## The accuracy class's aim spread, hip spread and aim recoil for [param b], for the values it leaves at -1.
# native-twin: GSSimRigHooks.class_preset
func _class_preset(b: GSWeaponBallistics, def: GSWeaponDef) -> Vector3:
	return ClassDB.class_call_static(&"GSSimRigHooks", &"class_preset", b, def)


## Tells the view model whether its carrier sprints, on a tick that builds no context.
# native-twin: GSSimRigHooks.show_sprint
func _show_sprint(_tick: int) -> void:
	ClassDB.class_call_static(&"GSSimRigHooks", &"show_sprint", self)


## The aim facts a shot carries, for a stat rule: `ads_progress` (-1 when untagged) and `quickscope`.
static func aim_facts(shot: GSShot) -> Dictionary:
	if shot == null:
		return {"ads_progress": -1.0, "quickscope": false}
	return {"ads_progress": float(shot.get_meta(&"ads_progress", -1.0)), "quickscope": bool(shot.get_meta(&"quickscope", false))}


## The walk-speed multiplier of the last simulated command: [member AwAdsRules] move speed while it
## held the aim button, else 1. A game multiplies its motor's speed by it on the server and in prediction.
func ads_move_scale() -> float:
	return _ads_move


## How far into the aim-in the last simulated command was (0 at the hip, 1 fully aimed), by ticks.
func ads_progress() -> float:
	return _ads_progress
