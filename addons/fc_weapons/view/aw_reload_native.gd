extends RefCounted

## A composed reload's data and its way into gs-sim's [code]GSSimReloadSequence[/code]: the tables are handed over once, at the first frame that asks, then
## [method frame] and [method placed] sample them. There is no script version: without the library every number is 0 and no part shows. A subclass overriding
## one of [constant HOOKS] has its own samplers asked, and its parts stood by [code]props_at[/code]. Assign a table again rather than editing it in place.

const NATIVE_CLASS := &"GSSimReloadSequence"
const HOOKS_PATH := "res://addons/gs_core/core/gs_native_hooks.gd"
const SEQUENCE_PATH := "res://addons/fc_weapons/view/aw_reload_sequence.gd"
## What a subclass may override; with any of them the parts are stood one by one through the overrides.
const HOOKS: PackedStringArray = [
	"left_hand", "right_offset", "holds_magazine", "props_at", "own_magazine_out", "bolt_back", "handle_reach", "bolt_stroke",
]
## The native side's numbers for a phase and for how a part moves (gs-sim's reload_seq.rs); anything else is 0.
const KINDS: Dictionary[StringName, float] = {
	&"charge_back": 1.0, &"slide_back": 1.0, &"mag_out": 2.0, &"pouch": 2.0, &"rise": 2.0, &"show": 2.0, &"mag_in": 2.0,
	&"seat": 2.0, &"bolt_up": 3.0, &"bolt_back": 4.0, &"bolt_fwd": 5.0, &"bolt_down": 6.0, &"return": 7.0,
	&"cover_open": 8.0, &"slap": 9.0,
}
const MODES: Dictionary[String, float] = {
	"hand": 1.0, "rhand": 2.0, "at": 3.0, "line": 4.0, "drum": 5.0, "from": 6.0, "into": 7.0, "fall": 8.0, "drop": 9.0,
	"eject": 10.0,
}
## Where [method frame] keeps each value.
const LEFT := 0
const RIGHT := 3
const STROKE := 6
const REACH := 8
const HOLDS := 9
const OWN_OUT := 10
const DRUM := 11
const COVER := 12
const ANSWER := 13

var style: StringName = &"generic"
## [{name, t0, t1, gun, left: Vector3, right: Vector3 offset from the grip}]
var phases: Array = []
var left_keys: Array = []
var right_keys: Array = []
var gun_keys: Array = []
## [{part, segments: [[t0, t1, mode, a: Vector3, i, turn0, turn1]]}]; mode "hand" (follows the left hand), "rhand", "at" (fixed),
## "line" (a to the eighth value), "drum" (on chamber i of a turning drum), "from" (starts at a, rides in the hand), "into" (eases from the hand to a), "fall" (from a), "drop" (falls from where the hand was
## at t0), "eject". The optional turn0/turn1 (degrees) ramp the prop's turn over the segment.
var props: Array = []
## While the gun's own magazine is out of it: [t0, t1], or empty.
var own_out: Array = []
## A drum's turns: [[t, degrees]] (aw_reload_tubes.gd); empty for a gun without one.
var drum_keys: Array = []  # perf-lint: allow untyped_array key rows mix time and angle

var _anchors: Dictionary = {}
var _grip := Vector3.ZERO
var _spec: Dictionary = {}

## Set when a reload is whole; nothing is sent until then.
var _composed := false
var _native: RefCounted = null
var _sent := false
## Whether this script overrides one of HOOKS, known once the tables are sent.
var _own_samplers := false
var _answer := _nothing()
var _answer_f := NAN


## Everything a frame asks at [param f], by the offsets above.
# native-twin: GSSimReloadSequence.frame
func frame(f: float) -> PackedFloat64Array:
	if _composed and not _sent:
		_send()
	if _native != null and f != _answer_f:
		_answer = _native.frame(f)  # perf-lint: allow dynamic_call the optional library has no script type
		_answer_f = f
	return _answer


## [method frame] under the name gs-sim's first-person hands ask for.
func answer(f: float) -> PackedFloat64Array:
	return frame(f)


static func _nothing() -> PackedFloat64Array:
	var zeros := PackedFloat64Array()
	zeros.resize(ANSWER)
	return zeros


## Whether the parts are stood through this script's own samplers.
# hot-script: hook tells whether a game's sequence overrides a sampler
func stands_own_parts() -> bool:
	frame(0.0)
	return _own_samplers


## The native sequence holding this composition, for gs-sim's third-person player; null without the library or for a script with
## its own samplers.
func native_sequence() -> RefCounted:
	return null if stands_own_parts() else _native


## Draws [param view]'s frame of this reload at [param f] in one native call: the magazine in the gun, the parts in hand and the
## bolt. False when this script has its own samplers, so the view model must ask them.
# native-twin: GSSimReloadSequence.show
func show_in(view: Node3D, f: float) -> bool:
	if stands_own_parts():
		return false
	if _native != null:
		_native.show(view, f)  # perf-lint: allow dynamic_call one native call does the whole step
	return true


## A new composition starts: nothing sent before counts.
func _recompose() -> void:
	_composed = false
	_sent = false
	_native = null
	_answer = _nothing()
	_answer_f = NAN


# hot-script: once per composed reload
func _send() -> void:
	_sent = true
	var base: Script = load(SEQUENCE_PATH)
	# gs-core is optional; without it any subclass counts as overriding.
	_own_samplers = get_script() != base and (not ResourceLoader.exists(HOOKS_PATH) \
			or load(HOOKS_PATH).overridden(self, base, HOOKS, "reload sequence"))
	if not ClassDB.class_exists(NATIVE_CLASS):
		return
	var made: RefCounted = ClassDB.instantiate(NATIVE_CLASS)
	var times := PackedFloat64Array()
	for p: Dictionary in phases:
		times.append_array([KINDS.get(p.name, 0.0), float(p.get("t0", 0.0)), float(p.get("t1", 0.0))])
	var drum := PackedFloat64Array()
	for k: Array in drum_keys:
		drum.append_array([float(k[0]), float(k[1])])
	var parts := PackedFloat64Array()
	var segments := PackedFloat64Array()
	for k in props.size():
		var prop: Dictionary = props[k]
		parts.append_array([float(prop.get("own", false)), float(prop.get("size", 1.0))])
		for s: Array in prop.segments:
			segments.append_array(_segment_row(k, s))
	if made.set_rows(_head(), times, _key_rows(left_keys), _key_rows(right_keys), drum, parts, segments):
		_native = made


# hot-script: once per composed reload
func _head() -> PackedFloat64Array:
	var out := own_out.size() == 2
	var drum: Dictionary = _spec.get("drum", {})
	var turns := drum.has("axis")
	var right: Vector3 = _anchors.get(&"right", Vector3.RIGHT)
	var aim: Transform3D = _anchors.get(&"to_aim", Transform3D.IDENTITY)
	var b := aim.basis
	return PackedFloat64Array([
		float(style == &"bolt"), float(style == &"magazine" or style == &"pistol" or style == &"cell"),
		float(out), float(own_out[0]) if out else 0.0, float(own_out[1]) if out else 0.0,
		float(turns), float(drum.axis[0]) if turns else 0.0, float(drum.axis[1]) if turns else 0.0,
		_grip.x, _grip.y, _grip.z, right.x, right.y, right.z,
		b.x.x, b.y.x, b.z.x, b.x.y, b.y.y, b.z.y, b.x.z, b.y.z, b.z.z,
		aim.origin.x, aim.origin.y, aim.origin.z, 0.0,
	])


# hot-script: once per composed reload
static func _key_rows(keys: Array) -> PackedFloat64Array:  # perf-lint: allow untyped_array key rows mix time, position and rotation
	var rows := PackedFloat64Array()
	for key: Array in keys:
		var at: Vector3 = key[1]
		var turn: Vector3 = key[2]
		rows.append_array([float(key[0]), at.x, at.y, at.z, turn.x, turn.y, turn.z])
	return rows


# hot-script: once per composed reload
static func _segment_row(part: int, s: Array) -> PackedFloat64Array:  # perf-lint: allow untyped_array a segment mixes times, a mode and Vectors
	var a: Vector3 = s[3]
	var turns := s.size() >= 7
	var from: Vector3 = s[5] if turns else Vector3.ZERO
	var to: Vector3 = s[6] if turns else Vector3.ZERO
	var ends := s.size() >= 8
	var end: Vector3 = s[7] if ends else Vector3.ZERO
	return PackedFloat64Array([
		part, float(s[0]), float(s[1]), MODES.get(str(s[2]), 0.0), a.x, a.y, a.z, float(int(s[4])) if s.size() > 4 else 0.0,
		float(turns), from.x, from.y, from.z, to.x, to.y, to.z, float(ends), end.x, end.y, end.z,
	])
