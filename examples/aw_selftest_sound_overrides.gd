extends RefCounted

## aw_selftest.gd's per-weapon sound overrides (level 96): each is heard when set and the pack's own without it.

const ID := &"zz_pack_gun"

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._begin("another pack's per-weapon sounds")
	var holder := Node3D.new()
	suite.add_child(holder)
	var fx := AwShotFx.new()
	holder.add_child(fx)
	var heard: Array[AudioStream] = []
	fx.heard.connect(func(s: AudioStream) -> void: heard.append(s))
	var own := {}
	for stage: StringName in [&"mag_out", &"pin_pull", &"shell_load", &"suppressed", &"hit"]:
		own[stage] = AudioStreamWAV.new()
		AwWeaponSound.set_stage_stream(ID, stage, own[stage])
	fx.play_cue(&"mag_out", Vector3.ZERO, 0.0, ID)
	suite._check("a reload cue is the pack's", heard.back() == own[&"mag_out"])
	fx.play_equip(Vector3.ZERO, true, ID)
	suite._check("the grenade pin is the pack's", heard.back() == own[&"pin_pull"])
	fx.play_reload_shell(Vector3.ZERO, ID)
	suite._check("a loaded shell is the pack's", heard.back() == own[&"shell_load"])
	fx._frame.report(fx, ID, GSWeaponOutcome.KIND_SHOT, Vector3.ZERO)
	suite._check("an unsuppressed shot is not the suppressed one", heard.back() != own[&"suppressed"])
	fx.suppressed = true
	fx._frame.report(fx, ID, GSWeaponOutcome.KIND_SHOT, Vector3.ZERO)
	suite._check("a suppressed shot is the pack's", heard.back() == own[&"suppressed"])
	fx._frame.report(fx, ID, GSWeaponOutcome.KIND_SWING, Vector3.ZERO)
	fx.play_body_hit(Vector3.ZERO)
	suite._check("a landed swing is the pack's", heard.back() == own[&"hit"])
	for stage: StringName in own:
		AwWeaponSound.set_stage_stream(ID, stage, null)
	suite._check("removed, nothing is left set", AwWeaponSound.override_for(ID, &"mag_out") == null)
	var stock := AwGrenadeSound.count(&"frag")
	var take := AudioStreamWAV.new()
	AwGrenadeSound.set_takes(ID, [take])
	suite._check("a pack's grenade detonates with its takes", AwGrenadeSound.count(ID) == 1 and AwGrenadeSound.stream(ID, 3) == take)
	suite._check("and the pack's own frag is unchanged", AwGrenadeSound.count(&"frag") == stock and AwGrenadeSound.stream(&"frag", 0) != take)
	AwGrenadeSound.set_takes(ID, [])
	suite._check("removed, it uses the host's explosion again", AwGrenadeSound.count(ID) == 0)
	suite._check("no fire loop without one", AwGrenadeFx._burn(holder, holder.get_tree(), ID, Vector3.ZERO, 0.1) == null)
	AwGrenadeSound.set_fire_loop(ID, take)
	var voice := AwGrenadeFx._burn(holder, holder.get_tree(), ID, Vector3.ZERO, 0.1)
	suite._check("a fire burns with the pack's loop", voice != null and voice.stream == take)
	AwGrenadeSound.set_fire_loop(ID, null)
	holder.free()
	suite._end()
