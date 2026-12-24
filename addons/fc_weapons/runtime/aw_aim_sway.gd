@tool
class_name AwAimSway
extends RefCounted

## One player's aim sway and held breath, on the machine that aims. Every frame [method step] returns how far the
## view moves, in degrees (x yaw, y pitch); add it to the look angles, so the crosshair, the shot and the scope
## all move together and the player can steady against it with the mouse. Amounts come from [AwSwayRules].

const BREATH_IN := &"breath_in"
const BREATH_OUT := &"breath_out"
const BREATH_GASP := &"breath_gasp"

## Least breath left to begin a hold, seconds.
const MIN_HOLD_SEC := 0.5
## How fast the amount of sway follows a change of weapon, stance or breath, per second.
const EASE := 6.0

var rules := AwSwayRules.new()
var holding := false
## Set when the breath ran out; releasing the key clears it.
var exhausted := false
var _left := INF
var _time := 0.0
var _degrees := 0.0
var _applied := Vector2.ZERO
var _blocking := false
var _events: Array[StringName] = []


## The wandering of the aim at [param time] seconds, each axis within [-1, 1].
static func wave(time: float) -> Vector2:
	return Vector2(
		(sin(TAU * 0.23 * time) + 0.5 * sin(TAU * 0.41 * time + 1.3)) / 1.5,
		(sin(TAU * 0.31 * time + 0.7) + 0.5 * sin(TAU * 0.57 * time + 2.1)) / 1.5)


## Advances [param delta] seconds and returns the view movement. [param ids] are the fitted attachments.
## [param active] false (dead, spectating, in a menu) stops the sway without moving the view.
func step(delta: float, def: Object, ids: Array, aimed: bool, key_held: bool, active: bool = true) -> Vector2:
	var kind := AwSwayRules.kind_of(def) if active else AwSwayRules.KIND_NONE
	if not active:
		holding = false # silently: a death or a menu is nobody breathing out
	_breathe(delta, active and key_held and aimed and kind == AwSwayRules.KIND_SNIPER and rules.scale > 0.0, key_held)
	if not active:
		_degrees = 0.0
		_applied = Vector2.ZERO
		return Vector2.ZERO
	var target := rules.degrees_for(kind, aimed) * AwSwayRules.attachment_scale(ids)
	if holding:
		target *= rules.breath_share
	_degrees = lerpf(_degrees, target, 1.0 - exp(-EASE * delta))
	_time = fposmod(_time + delta, 3600.0)
	var offset := wave(_time) * Vector2(1.0, 0.7) * _degrees
	var moved := offset - _applied
	_applied = offset
	return moved


## True while the breath key belongs to the scope, so what else it does (a dash) must wait. With [param latch] it
## stays true until the key comes up, so lowering the scope with it held does nothing either; without it the key
## is free as soon as the scope is down (it is also the sprint key).
func takes_key(def: Object, aimed: bool, key_held: bool, latch: bool = true) -> bool:
	var scoped := key_held and aimed and rules.scale > 0.0 and AwSwayRules.kind_of(def) == AwSwayRules.KIND_SNIPER
	_blocking = scoped or (_blocking and key_held and latch)
	return _blocking


## Share of a full breath left, 0 to 1.
func breath_left() -> float:
	if rules.hold_sec <= 0.0:
		return 1.0
	return clampf(_left / rules.hold_sec, 0.0, 1.0)


## The sounds due since the last call, oldest first ([constant BREATH_IN], [constant BREATH_OUT], [constant BREATH_GASP]).
func take_events() -> Array[StringName]:
	var out := _events.duplicate()
	_events.clear()
	return out


func _breathe(delta: float, wanted: bool, key_held: bool) -> void:
	var limited := rules.hold_sec > 0.0
	_left = minf(_left, rules.hold_sec) if limited else INF
	if not key_held:
		exhausted = false
	var can := wanted and not exhausted and (holding or not limited or _left >= minf(MIN_HOLD_SEC, rules.hold_sec))
	if can != holding:
		holding = can
		_events.append(BREATH_IN if can else BREATH_OUT)
	if holding:
		if limited:
			_left -= delta
			if _left <= 0.0:
				_left = 0.0
				holding = false
				exhausted = true
				_events.append(BREATH_GASP)
	elif limited:
		_left = rules.hold_sec if rules.recover_sec <= 0.0 else minf(rules.hold_sec, _left + delta * rules.hold_sec / rules.recover_sec)
