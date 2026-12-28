extends RefCounted

## The handling-sound ratchet of aw_selftest.gd: the shared sets AwGunCues cuts from real recordings
## (tools/make_handling_sounds.py) are all there and listed, and every firearm reaches them. Reports through the suite.

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._begin("every firearm plays recorded handling cues")
	# The shared handling sets cut from real recordings: every file a set lists loads and is a real cut, none is unlisted.
	for set_name: StringName in AwGunCues.SETS:
		var listed: Dictionary = AwGunCues.SETS[set_name]
		for cue: StringName in listed:
			var real := 0
			for n in int(listed[cue]):
				var path := AwGunCues.cut_path(set_name, cue, n)
				var s: AudioStream = load(path) as AudioStream if ResourceLoader.exists(path) else null
				real += int(s != null and s.get_length() >= 0.04 and s.get_length() <= 1.5)
			suite._check("handling set %s's cue %s has its %d cuts" % [set_name, cue, int(listed[cue])], real == int(listed[cue]))
	var set_extra := 0
	for set_name in DirAccess.get_directories_at(AwGunCues.HANDLING):
		var listed: Dictionary = AwGunCues.SETS.get(StringName(set_name), {})
		var want := int(listed.values().reduce(func(a: int, b: int) -> int: return a + b, 0))
		var have := 0
		for file in DirAccess.get_files_at(AwGunCues.HANDLING + set_name):
			have += int(file.begins_with("cue_") and file.ends_with(".ogg"))
		set_extra += absi(have - want)
	suite._check("no handling set folder holds a cut its manifest does not list (%d)" % set_extra, set_extra == 0)
	# Every firearm plays a real dry click and the recorded core of its reload or cycle, never the synthesised stock.
	var needs := {
		&"pistol": [&"rack_back", &"mag_release"], &"machine_pistol": [&"rack_back", &"mag_out"], &"derringer": [&"draw"],
		&"revolver": [&"round_tick", &"cyl_twist"], &"smg": [&"mag_out", &"charge_back"], &"carbine": [&"mag_out", &"charge_back"],
		&"rifle": [&"mag_out", &"charge_back"], &"bullpup": [&"mag_out", &"charge_back"], &"battle_rifle": [&"mag_out", &"charge_back"],
		&"burst_rifle": [&"mag_out", &"charge_back"], &"marksman": [&"mag_out", &"bolt_back"], &"lmg": [&"charge_back"],
		&"minigun": [&"charge_back"], &"sniper": [&"bolt_back", &"bolt_fwd"], &"shotgun": [&"pump_back", &"pump_fwd"],
		&"drum_shotgun": [&"mag_out", &"mag_seat"],
	}
	for gun: StringName in needs:
		var missing: Array[String] = []
		for cue: StringName in [&"dry"] + needs[gun]:
			if AwGunCues.stream(StringName("aw_" + String(gun)), cue, 1) == null:
				missing.append(String(cue))
		suite._check("%s plays recorded handling cues (missing: %s)" % [gun, ", ".join(missing)], missing.is_empty())
	var mute := PackedStringArray()
	for folder in DirAccess.get_directories_at(AwShotLayers.GUN_SOUNDS):
		if folder != "handling" and folder != "breath" and AwGunCues.stream(StringName(folder), &"draw", 0) == null:
			mute.append(folder)
	suite._check("every gun is heard coming out with its own draw: %s" % ", ".join(mute), mute.is_empty())
	suite._check("the launchers and energy guns play their own reload cues", AwGunCues.stream(&"aw_launcher", &"shell_load", 1) != null and AwGunCues.stream(&"aw_beamer", &"cell_out", 1) != null)
	suite._end()
	preload("aw_selftest_sound_audit.gd").new(suite).run()
