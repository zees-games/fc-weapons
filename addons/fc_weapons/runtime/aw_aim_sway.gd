@tool
class_name AwAimSway
extends RefCounted

## One player's aim sway and held breath, on the machine that aims. Every frame [method step] returns how far the
## view moves, in degrees (x yaw, y pitch); add it to the look angles, so the crosshair, the shot and the scope
## all move together and the player can steady against it with the mouse. Amounts come from [AwSwayRules].

const BREATH_IN := &"breath_in"
const BREATH_OUT := &"breath_out"
const BREATH_GASP := &"breath_gasp"

var rules := AwSwayRules.new()
var holding: bool:
	get: return _native.holding
## Set when the breath ran out; releasing the key clears it.
var exhausted: bool:
	get: return _native.exhausted
## The sway and the breath themselves, in GameSpice Sim.
var _native: Object = GSNativeHooks.make(&"GSSimAimSway", "the aim does not sway")
## The gun and attachments [member _kind] and [member _steady] were read off.
var _gun: Object
var _fitted: Array = []
var _kind: StringName = AwSwayRules.KIND_NONE
var _steady := 1.0
var _blocking := false


## Advances [param delta] seconds and returns the view movement. [param ids] are the fitted attachments.
## [param active] false (dead, spectating, in a menu) stops the sway without moving the view.
func step(delta: float, def: Object, ids: Array, aimed: bool, key_held: bool, active: bool = true) -> Vector2:
	if def != _gun or ids != _fitted: _bind_gun(def, ids)
	return _native.step(delta, rules, _kind, _steady, aimed, key_held, active)


## Reads the gun's kind and what its attachments [param ids] steady, once per gun in hand.
func _bind_gun(def: Object, ids: Array) -> void:
	_gun = def
	_fitted = ids.duplicate()
	_kind = AwSwayRules.kind_of(def)
	_steady = AwSwayRules.attachment_scale(ids)


## True while the breath key belongs to the scope, so what else it does (a dash) must wait. With [param latch] it
## stays true until the key comes up, so lowering the scope with it held does nothing either; without it the key
## is free as soon as the scope is down (it is also the sprint key).
func takes_key(def: Object, aimed: bool, key_held: bool, latch: bool = true) -> bool:
	var scoped := key_held and aimed and rules.scale > 0.0 and AwSwayRules.kind_of(def) == AwSwayRules.KIND_SNIPER
	_blocking = scoped or (_blocking and key_held and latch)
	return _blocking


## Share of a full breath left, 0 to 1.
func breath_left() -> float:
	return _native.breath_left(rules.hold_sec)


## The sounds due since the last call, oldest first ([constant BREATH_IN], [constant BREATH_OUT], [constant BREATH_GASP]).
func take_events() -> Array[StringName]:
	return _native.take_events()
