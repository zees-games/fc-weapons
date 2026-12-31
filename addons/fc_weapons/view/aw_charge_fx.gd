extends GSSimAwChargeNode
## The energy ball a charging weapon builds at its muzzle: grows with the draw, pulses at 100%,
## collapses on release, fizzles on an early one. One node per model, built on first charge.

const SWIRL := 6
## The ball's look, in the order `GSSimChargeFx.set_look` reads it. A fizzle is a short stutter and a snap out, not a slow
## shrink (it read as a lingering wedge).
const LOOK: Array[float] = [0.12, 1.0, 0.005, 0.026, 1.5, 0.5, 0.1, 0.3, 0.15, 1.2, 0.3, 0.45, 1.8, 0.4, 0.15]

## Where the ball sits, in world space; read every frame.
var follow: Callable = Callable()
## False for a watcher's copy, which gets no light of its own.
var with_light := true
## The render layer (1-20) its meshes go on; 0 keeps the world layer. A held gun's ball goes on the view model's layer,
## or a scope's lens camera (which sees the world layers only) draws it blown up as a pale dome in the lens.
var view_layer := 0

## The ball itself (`GSSimChargeFx`), or null without the library, and then no ball is shown.
var _drawn: RefCounted = GSNativeHooks.make(&"GSSimChargeFx", "a charging weapon shows no energy ball")
var _ball: MeshInstance3D = null
var _light: OmniLight3D = null
var _voice: AudioStreamPlayer3D = null
## True while the light must stay off: a held gun's view model hands it `is_scoped`. Through a scope its blue light washes
## the matte housing steel-blue, a second ring round the lens.
var dark_when := Callable()

signal became_ready
signal fizzled


func _init(layer := 0, dark: Callable = Callable()) -> void:
	view_layer = layer
	dark_when = dark
	top_level = true
	visible = false
	# After the view model has posed the barrel this frame, so the orb is never a frame behind the muzzle.
	process_priority = 100


func _ready() -> void:
	# Asleep until a draw or a shot (set_charge, note_fired) wakes it; a parked or unused one never ticks.
	# Not in _init: the engine switches processing on after it for a script with a _process.
	# (A draw or a shot made before it entered the tree keeps it awake.)
	set_process(visible or _drawn != null)


## The weapon's draw, 0 to 1. Called every frame while the weapon is held.
func set_charge(fraction: float) -> void:
	GSSimRigPicture.set_charge(self, fraction)


## Everything off, for a respawn or a switch.
func reset() -> void:
	visible = false
	if _drawn != null:
		_drawn.call(&"reset")  # perf-lint: allow dynamic_call optional native class, on a weapon change


## The weapon fired: a collapse already under way is a shot, not a fizzle.
func note_fired() -> void:
	set_process(true)
	if _drawn != null:
		_drawn.call(&"note_fired")  # perf-lint: allow dynamic_call optional native class, once per shot


## 0 to 1 as the ball is drawn now, for a suite.
func shown() -> float:
	return float(_drawn.call(&"shown")) if _drawn != null else 0.0  # perf-lint: allow dynamic_call optional native class, read by tests


func is_ready() -> bool:
	return _drawn != null and bool(_drawn.call(&"is_ready"))  # perf-lint: allow dynamic_call optional native class, read on an event


## Seconds a collapse lasts now (shorter for a fizzle), for a suite.
func collapse_time() -> float:
	return float(_drawn.call(&"collapse_time")) if _drawn != null else 0.0  # perf-lint: allow dynamic_call optional native class, read by tests


func is_fizzling() -> bool:
	return _drawn != null and bool(_drawn.call(&"is_fizzling"))  # perf-lint: allow dynamic_call optional native class, read on an event


func advance(delta: float) -> void:
	advance_charge(delta)


## Whether the whine is sounding, for a suite.
func whining() -> bool:
	return _voice != null and _voice.playing


## Builds the ball's nodes now, hidden, so the first charge creates nothing. For [AwFxPool].
func prewarm() -> void:
	_build()


func _build() -> void:
	ClassDB.class_call_static(&"GSSimRigHooks", &"aw_build_charge", self)


## Whether its light is drawn this frame.
func lit() -> bool:
	return _light != null and _light.visible
