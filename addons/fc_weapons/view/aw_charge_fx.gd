extends Node3D
## The energy ball a charging weapon builds at its muzzle: grows with the draw, pulses at 100%,
## collapses on release, fizzles on an early one. One node per model, built on first charge.

const READY := 0.98
const SWIRL := 6
const COLLAPSE := 0.22
## A fizzle is a short stutter and a snap out, not a slow shrink (it read as a lingering wedge).
const FIZZLE := 0.12

## Where the ball sits, in world space; read every frame.
var follow: Callable = Callable()
## False for a watcher's copy, which gets no light of its own.
var with_light := true
## The render layer (1-20) its meshes go on; 0 keeps the world layer. A held gun's ball goes on the view model's layer,
## or a scope's lens camera (which sees the world layers only) draws it blown up as a pale dome in the lens.
var view_layer := 0

var _charge := 0.0
var _shown := 0.0
var _peak := 0.0
var _time := 0.0
var _collapse := -1.0
var _fizzle := false
var _fired_ago := 99.0
var _ball: MeshInstance3D = null
var _halo: MeshInstance3D = null
var _light: OmniLight3D = null
var _voice: AudioStreamPlayer3D = null
## True while the light must stay off: a held gun's view model hands it `is_scoped`. Through a scope its blue light washes
## the matte housing steel-blue, a second ring round the lens.
var dark_when := Callable()
var _motes: Array[MeshInstance3D] = []
var _was_ready := false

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
	set_process(visible or _fired_ago <= 0.25)


## The weapon's draw, 0 to 1. Called every frame while the weapon is held.
func set_charge(fraction: float) -> void:
	var f := clampf(fraction, 0.0, 1.0)
	if f <= 0.0 and _charge > 0.02 and _collapse < 0.0:
		_collapse = 0.0
		_peak = _charge
		_fizzle = _fired_ago > 0.25
		if _fizzle:
			fizzled.emit()
	_charge = f
	if f > 0.0:
		_collapse = -1.0
		_fizzle = false
		_build()
		if not visible and follow.is_valid() and is_inside_tree():
			# Shown the first time at the muzzle, not at the origin until the next frame.
			global_position = (follow.call() as Transform3D).origin  # perf-lint: allow dynamic_call Callable.call, not a call by name
		visible = true
		set_process(true)
		_whine(f)
	else:
		_hush()


## Everything off, for a respawn or a switch.
func reset() -> void:
	_charge = 0.0
	_shown = 0.0
	_collapse = -1.0
	_was_ready = false
	visible = false
	_hush()


## The weapon fired: a collapse already under way is a shot, not a fizzle.
func note_fired() -> void:
	_fired_ago = 0.0
	set_process(true)
	if _collapse >= 0.0:
		_fizzle = false


## 0 to 1 as the ball is drawn now, for a suite.
func shown() -> float:
	return _shown


func is_ready() -> bool:
	return _charge >= READY


## Seconds a collapse lasts now (shorter for a fizzle), for a suite.
func collapse_time() -> float:
	return FIZZLE if _fizzle else COLLAPSE


func is_fizzling() -> bool:
	return _collapse >= 0.0 and _fizzle


func _process(delta: float) -> void:
	advance(delta)
	# Hidden and past the fizzle window it has nothing to count: sleep until the next draw or shot.
	# Every bot holding a charge gun kept one of these ticking.
	if not visible and _fired_ago > 0.25:
		set_process(false)


func advance(delta: float) -> void:
	_fired_ago += delta
	_time += delta
	if _voice != null and _voice.playing and not is_visible_in_tree():
		_voice.stop()
	if not visible:
		return

	if follow.is_valid():
		global_position = (follow.call() as Transform3D).origin  # perf-lint: allow dynamic_call Callable.call, not a call by name

	var level := _charge
	var punch := 1.0
	if _collapse >= 0.0:
		_collapse += delta
		var t := _collapse / (FIZZLE if _fizzle else COLLAPSE)
		if t >= 1.0:
			visible = false
			_collapse = -1.0
			_shown = 0.0
			_peak = 0.0
			return
		level = _peak * (1.0 - t)
		punch = 1.0 + (1.4 * sin(t * PI) if not _fizzle else 0.0)
		if _fizzle:
			## Flicker on and off at 40 Hz-ish, dimming; the ball never gets past its peak.
			level *= (1.0 - t) * (0.35 + 0.65 * absf(sin(_collapse * 150.0)))
			if level < 0.05:
				visible = false
				_collapse = -1.0
				_shown = 0.0
				_peak = 0.0
				return
	_shown = level

	var ready := _charge >= READY and _collapse < 0.0
	if ready and not _was_ready:
		became_ready.emit()
	_was_ready = ready
	var pulse := 1.0 + (0.18 * sin(_time * 22.0) if ready else 0.0)

	# A knot at the muzzle, not a disc: at 7.5 cm with a 3x halo it reads as a 24 cm flat ring beside the barrel.
	var radius := lerpf(0.005, 0.026, level) * punch * pulse
	_ball.scale = Vector3.ONE * radius
	_halo.scale = Vector3.ONE * radius * (1.5 + 0.5 * level)
	var mat := _ball.material_override as StandardMaterial3D
	mat.albedo_color = Color(0.6, 0.9, 1.0).lerp(Color(1, 1, 1), level)
	var halo := _halo.material_override as StandardMaterial3D
	halo.albedo_color = Color(0.25, 0.65, 1.0, 0.1 + 0.3 * level)

	if _light != null:
		_light.visible = with_light and not (dark_when.is_valid() and bool(dark_when.call()))  # perf-lint: allow dynamic_call Callable.call, not a call by name
		# The gun and the hands only: reaching 3.2 m it washed the floor pale blue.
		_light.light_energy = (0.15 + 1.2 * level) * punch * pulse
		_light.omni_range = 0.3 + 0.45 * level

	var spin := _time * (4.0 + 12.0 * level)
	for i in _motes.size():
		var a := spin + TAU * float(i) / float(SWIRL)
		var r := radius * (1.8 + 0.4 * sin(_time * 7.0 + i))
		var tilt := float(i % 3) * 0.9
		var local := Vector3(cos(a) * r, sin(a) * r * cos(tilt), sin(a) * r * sin(tilt))
		var mote := _motes[i]
		mote.position = local
		mote.scale = Vector3.ONE * radius * 0.15
		mote.visible = level > 0.12


## The charge-up whine: a loop that climbs in pitch and loudness with the draw.
func _whine(level: float) -> void:
	if _voice == null or not is_inside_tree():
		return
	_voice.pitch_scale = lerpf(0.7, 2.4, level)
	_voice.volume_db = lerpf(-18.0, -4.0, level)
	if not _voice.playing and is_visible_in_tree():
		_voice.play()


func _hush() -> void:
	if _voice != null and _voice.playing:
		_voice.stop()


## Whether the whine is sounding, for a suite.
func whining() -> bool:
	return _voice != null and _voice.playing


## Builds the ball's nodes now, hidden, so the first charge creates nothing. For [AwFxPool].
func prewarm() -> void:
	_build()


func _build() -> void:
	if _ball != null:
		return
	_voice = AudioStreamPlayer3D.new()
	_voice.name = "ChargeWhine"
	_voice.stream = AwWeaponSound.charge_whine()
	_voice.bus = &"SFX" if AudioServer.get_bus_index(&"SFX") >= 0 else &"Master"
	_voice.unit_size = 6.0
	_voice.max_distance = 60.0
	add_child(_voice)
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 12
	sphere.rings = 6
	_ball = _glow_mesh(sphere, Color(0.6, 0.9, 1.0), false)
	_halo = _glow_mesh(sphere, Color(0.25, 0.65, 1.0, 0.3), true)
	for i in SWIRL:
		var mote := _glow_mesh(sphere, Color(0.8, 0.95, 1.0), false)
		_motes.append(mote)
	_light = OmniLight3D.new()
	_light.light_color = Color(0.45, 0.8, 1.0)
	_light.shadow_enabled = false
	_light.visible = with_light
	# On the view model it lights the gun and hands only: with no mask it lit the floor under the barrel (judge round 3).
	if view_layer > 0:
		_light.light_cull_mask = 1 << (view_layer - 1)
		_light.layers = _light.light_cull_mask  # also lit in the wall-free pass, whose camera sees this layer alone
	add_child(_light)


## Whether its light is drawn this frame.
func lit() -> bool:
	return _light != null and _light.visible


func _glow_mesh(mesh: Mesh, colour: Color, soft: bool) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = colour
	if soft:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	node.material_override = m
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if view_layer > 0:
		node.layers = 1 << (view_layer - 1)
	add_child(node)
	return node
