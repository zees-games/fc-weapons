extends Node

## Barrel smoke for every [AwShotFx] that shares this node: a puff a shot, and a wisp off a barrel fired hot that hangs on
## after the trigger is let go. GSSimBarrelSmoke counts the heat, moves the puffs and writes both draws; one call a shot and
## one a frame go to it, and none once every barrel is cold. [AwFxPool] shares one between all shooters.

const Heat := preload("../content/aw_barrel_heat.gd")
## The library class; without it no gun smokes.
const NATIVE := &"GSSimBarrelSmoke"
## Share of the smoke drawn at each effects quality, low to ultra.
const QUALITY: Array[float] = [0.35, 0.6, 0.85, 1.0]
## Half the box the draws are culled by: the puffs are placed in the world by the library.
const REACH := 16384.0

## The GSSimBarrelSmoke.
var _smoke: RefCounted = ClassDB.instantiate(NATIVE)
var _view: MultiMeshInstance3D = null
var _world: MultiMeshInstance3D = null
## Weapon id to its row in the library, -1 for none.
var _rows: Dictionary[StringName, int] = {}
var _tuned: Array = []


func _ready() -> void:
	# After the guns are posed and the shooters' own effects (100) have run.
	process_priority = 101
	_view = _draw_node("ViewSmoke")
	_world = _draw_node("WorldSmoke")
	_smoke.call(&"configure", Heat.figures())  # perf-lint: allow dynamic_call GSSimBarrelSmoke is made through ClassDB (optional library)
	_smoke.call(&"bind", _view.multimesh, _world.multimesh)  # perf-lint: allow dynamic_call GSSimBarrelSmoke is made through ClassDB (optional library)
	set_process(false)


func _draw_node(title: String) -> MultiMeshInstance3D:
	var mesh := MultiMesh.new()
	mesh.transform_format = MultiMesh.TRANSFORM_3D
	mesh.use_colors = true
	mesh.mesh = AwShotFx._quad_mesh()
	var out := MultiMeshInstance3D.new()
	out.name = title
	out.multimesh = mesh
	out.material_override = AwShotFx._smoke_mat()
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	out.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	out.custom_aabb = AABB(Vector3.ONE * -REACH, Vector3.ONE * REACH * 2.0)
	add_child(out)
	return out


## A shot from [param muzzle] (down -Z). [param gun]: the drawn gun the smoke stays on, null for a puff alone.
## [param seated]: the muzzle is that gun's own. [param layer]: the local gun's render layer (0: all), -1 anybody else's.
# hot-script: one call a shot, the rest is the library's
func fired(def: GSWeaponDef, gun: Node3D, muzzle: Transform3D, layer: int, size: float, seated: bool) -> void:
	if def == null:
		return
	if not _rows.has(def.id):
		_rows[def.id] = Heat.index_for(def)
	var row := _rows[def.id]
	if row < 0:
		return
	var rules := AwShotFx.rules
	var amount := rules.barrel_smoke * QUALITY[clampi(AwShotFx.smoke_quality, 0, QUALITY.size() - 1)]
	if amount <= 0.0:
		return
	var tuned := [amount, rules.smoke_limit, AwShotFx.smoke_wind]
	if tuned != _tuned:
		_tuned = tuned
		_smoke.call(&"tune", amount, rules.smoke_limit, AwShotFx.smoke_wind)  # perf-lint: allow dynamic_call GSSimBarrelSmoke is made through ClassDB (optional library)
	if layer >= 0:
		_view.layers = 1 << (layer - 1) if layer > 0 else 1
	_smoke.call(&"fired", gun, muzzle, row, layer >= 0, size, seated)  # perf-lint: allow dynamic_call GSSimBarrelSmoke is made through ClassDB (optional library)
	set_process(true)


## Puffs alive on the local gun's layer ([param view]) or in the world. For a suite, and for a describe line.
func count(view: bool) -> int:  # native-twin: GSSimBarrelSmoke.count
	return _smoke.call(&"count", view)  # perf-lint: allow dynamic_call GSSimBarrelSmoke is made through ClassDB (optional library)


## The heat of [param gun]'s barrel, 0 to 1, below zero while it smokes.
func heat(gun: Node3D) -> float:  # native-twin: GSSimBarrelSmoke.heat
	return _smoke.call(&"heat", gun)  # perf-lint: allow dynamic_call GSSimBarrelSmoke is made through ClassDB (optional library)


func clear() -> void:  # native-twin: GSSimBarrelSmoke.clear
	_smoke.call(&"clear")  # perf-lint: allow dynamic_call GSSimBarrelSmoke is made through ClassDB (optional library)
	set_process(false)


func _process(delta: float) -> void:  # native-twin: GSSimBarrelSmoke.frame
	if _smoke.call(&"frame", delta, get_viewport().get_camera_3d()) == 0:  # perf-lint: allow dynamic_call GSSimBarrelSmoke is made through ClassDB (optional library)
		set_process(false)
