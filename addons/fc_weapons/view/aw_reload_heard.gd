extends GSSimAwHeardNode

## The reload of somebody else's gun, heard from the gun ([member AwWorldModel.reload_heard]). Rounds left are not
## replicated, so a magazine reload is voiced as one with a round still chambered.

const ReloadCues := preload("aw_reload_cues.gd")
const ReloadSequence := preload("aw_reload_sequence.gd")

## Cue plans by weapon id: composing a reload's phases is not free and they do not change.
static var _plans := {}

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
	GSSimRigHooks.aw_begin_audio(self, gun, id, art)


func _shot_fx() -> AwShotFx:
	return _gun.call(&"_shot_fx")


static func _plan_for(id: StringName, art: AwWeaponVisual, magazine: int, seconds: float) -> Array:
	return GSSimRigHooks.aw_audio_plan(id, art, magazine, seconds)


