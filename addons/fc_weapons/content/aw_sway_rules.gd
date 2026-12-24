@tool
class_name AwSwayRules
extends RefCounted

## The server's say over aim sway and the sniper's held breath: the `fc_sway*` and `fc_breath*` cvars.
## Bind them on a server with [method bind_cvars] (replicated) and follow them on a client with [method follow_cvars].
## The state that turns these into a view movement is [AwAimSway].

## `name: [property, description, min, max]`; a max below the min is open ended.
const SPECS := {
	"fc_sway": [&"scale", "Aim sway, a multiplier over every amount below (0 = off)", 0.0, -1.0],
	"fc_sway_degrees": [&"normal_degrees", "How far an ordinary gun sways from the aim at the hip, degrees", 0.0, -1.0],
	"fc_sway_aimed": [&"aimed_share", "Share of an unscoped gun's sway left while aiming, 0 to 1", 0.0, 1.0],
	"fc_sway_heavy_degrees": [&"heavy_degrees", "How far a heavy weapon sways at the hip, degrees", 0.0, -1.0],
	"fc_sway_sniper_degrees": [&"sniper_degrees", "How far a scoped rifle sways while aimed, degrees", 0.0, -1.0],
	"fc_sway_sniper_hip_degrees": [&"sniper_hip_degrees", "How far a scoped rifle sways at the hip, degrees", 0.0, -1.0],
	"fc_breath_hold_sec": [&"hold_sec", "Seconds a sniper can hold their breath (0 = no limit)", 0.0, -1.0],
	"fc_breath_recover_sec": [&"recover_sec", "Seconds an empty breath takes to fill again (0 = at once)", 0.0, -1.0],
	"fc_breath_sway": [&"breath_share", "Share of the sway left while breath is held, 0 to 1", 0.0, 1.0],
}

const KIND_NONE := &"none"
const KIND_NORMAL := &"normal"
const KIND_HEAVY := &"heavy"
const KIND_SNIPER := &"sniper"

## A weapon this many weight units or more handles as a heavy one, tagged or not.
const HEAVY_WEIGHT := 6.0
const STILL_BEHAVIOURS := ["gs_weapon_melee.gd", "gs_weapon_thrown.gd"]

var scale := 1.0
var normal_degrees := 0.13
var aimed_share := 0.7
var heavy_degrees := 0.38
var sniper_degrees := 0.35
var sniper_hip_degrees := 0.25
var hold_sec := 4.0
var recover_sec := 5.0
var breath_share := 0.08


## How [param def] handles: [constant KIND_SNIPER] (scoped), [constant KIND_HEAVY], [constant KIND_NORMAL],
## or [constant KIND_NONE] for no weapon, melee and thrown.
static func kind_of(def: Object) -> StringName:
	if def == null:
		return KIND_NONE
	if STILL_BEHAVIOURS.has(String(def.get(&"behaviour_path")).get_file()):
		return KIND_NONE
	if bool(def.call(&"has_tag", &"scoped")):
		return KIND_SNIPER
	if bool(def.call(&"has_tag", &"heavy")) or float(def.get(&"weight")) >= HEAVY_WEIGHT:
		return KIND_HEAVY
	return KIND_NORMAL


## The product of the `sway` of every fitted attachment in [param ids] ([constant AwAttachmentPack.ROWS]).
static func attachment_scale(ids: Array) -> float:
	var out := 1.0
	for id: Variant in ids:
		var row: Dictionary = AwAttachmentPack.ROWS.get(StringName(id), {})
		out *= float(row.get("sway", 1.0))
	return out


## Peak sway in degrees for a weapon of [param kind], before attachments and held breath.
func degrees_for(kind: StringName, aimed: bool) -> float:
	var out := 0.0
	match kind:
		KIND_SNIPER:
			out = sniper_degrees if aimed else sniper_hip_degrees
		KIND_HEAVY:
			out = heavy_degrees * (aimed_share if aimed else 1.0)
		KIND_NORMAL:
			out = normal_degrees * (aimed_share if aimed else 1.0)
	return out * scale


## Registers the cvars through [param add], shaped `(name, default, description, flags) -> cvar`.
func bind_cvars(add: Callable, flags: int = 0) -> Array:
	var made: Array = []
	for cvar_name: String in SPECS:
		var spec: Array = SPECS[cvar_name]
		var cvar: Object = add.call(cvar_name, str(get(spec[0])), String(spec[1]), flags)
		if cvar == null:
			continue
		if float(spec[3]) >= float(spec[2]) and cvar.has_method(&"with_range"):
			cvar.call(&"with_range", float(spec[2]), float(spec[3]))
		if cvar.has_signal(&"changed"):
			cvar.connect(&"changed", _on_cvar_changed.bind(cvar_name, cvar))
		if cvar.has_method(&"get_string"):
			var _applied := set_cvar(cvar_name, String(cvar.call(&"get_string")))
		made.append(cvar)
	return made


## Keeps these rules on a server's values, as [param source] (the `GSClientLink`) reports them.
func follow_cvars(source: Object) -> bool:
	if source == null or not is_instance_valid(source):
		return false
	if not source.has_method(&"replicated_cvar") or not source.has_signal(&"replicated_cvar_changed"):
		return false
	for cvar_name: String in SPECS:
		var held := String(source.call(&"replicated_cvar", cvar_name, ""))
		if held != "":
			var _applied := set_cvar(cvar_name, held)
	if not source.is_connected(&"replicated_cvar_changed", _on_replicated):
		source.connect(&"replicated_cvar_changed", _on_replicated)
	return true


## Applies one cvar by name. False for another's name or a number that does not parse.
func set_cvar(cvar_name: String, value: String) -> bool:
	if not SPECS.has(cvar_name) or not value.strip_edges().is_valid_float():
		return false
	var spec: Array = SPECS[cvar_name]
	var number := maxf(value.strip_edges().to_float(), float(spec[2]))
	if float(spec[3]) >= float(spec[2]):
		number = minf(number, float(spec[3]))
	set(spec[0], number)
	return true


func _on_cvar_changed(_old: Variant, _new: Variant, cvar_name: String, cvar: Object) -> void:
	var _applied := set_cvar(cvar_name, String(cvar.call(&"get_string")))


func _on_replicated(cvar_name: String, value: String) -> void:
	var _applied := set_cvar(cvar_name, value)
