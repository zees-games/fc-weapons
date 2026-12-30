extends Node

## The reload of somebody else's gun, heard from the gun ([member AwWorldModel.reload_heard]). Rounds left are not
## replicated, so a magazine reload is voiced as one with a round still chambered.

const ReloadCues := preload("aw_reload_cues.gd")
const ReloadSequence := preload("aw_reload_sequence.gd")

## Cue plans by weapon id: composing a reload's phases is not free and they do not change.
static var _plans := {}
static var _frame: Object = GSNativeHooks.make(&"GSSimShotFrame", "other people's reloads are silent")

var _gun: Node3D = null
var _id: StringName = &""
var _clock := 0.0
var _seconds := 0.0
var _plan: Array = []
var _next := 0
## A by-the-round reload's next shell and the time between them; a plan-less gun's magazine going back in.
var _shell_at := INF
var _shell_every := 0.0
var _in_at := INF


func begin(gun: Node3D, id: StringName, art: AwWeaponVisual) -> void:
	var def: GSWeaponDef = AwWeaponCatalogue.shared().get_def(id) if id != &"" else null
	_gun = gun
	_id = id
	_clock = 0.0
	_next = 0
	_plan = []
	_shell_at = INF
	_in_at = INF
	set_process(def != null and def.reload_ticks > 0)
	if not is_processing():
		return
	var rate := float(def.authored_tick_rate) if def.authored_tick_rate > 0 else float(AwWeaponCatalogue.TICK_RATE)
	_seconds = float(def.reload_ticks) / rate
	if def.reload_per_round:
		# The first round lands as the start ends, each further one a round time later.
		_shell_every = _seconds
		_shell_at = float(def.reload_start_ticks) / rate
		return
	_plan = _plan_for(id, art, def.magazine, _seconds)
	if _plan.is_empty():
		_shot_fx().play_reload(AwWeaponSound.RELOAD_OUT, _gun.global_position, _id)
		_in_at = _seconds * 0.9


# native-twin: GSSimShotFrame.reload
func _process(delta: float) -> void:
	_frame.reload(self, delta)


func _shot_fx() -> AwShotFx:
	return _gun.call(&"_shot_fx")


static func _plan_for(id: StringName, art: AwWeaponVisual, magazine: int, seconds: float) -> Array:
	if _plans.has(id):
		return _plans[id]
	var plan: Array = []
	if art != null and ReloadSequence.style_of(art) != &"generic":
		# Only the phases' times are read, so a stand-in gun's points will do.
		var seq := ReloadSequence.new()
		seq.compose(art, ReloadSequence.anchors_for(Vector3.ZERO, Vector3(0.0, 0.0, -0.3), Vector3(0.0, 0.0, -0.6), null,
			art.reload.get("anchors", {}), Transform3D.IDENTITY), magazine, 1, 0.0, seconds)
		plan = ReloadCues.plan(seq)
	_plans[id] = plan
	return plan
