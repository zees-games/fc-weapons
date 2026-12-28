extends RefCounted

## The fire-sound ratchet of aw_selftest.gd: every gun in AwWeaponPack.SOUND_CLASSES has its own layered shot, each
## file loads and is not trivially short, and no two guns share a file. Clipping, DC offset and spectra are measured by
## tools/audit_fire_sounds.py (it decodes; this suite only checks presence and uniqueness). Reports through the suite.

const MIN_BYTES := 2000
const MIN_SECONDS := 0.03
## The guns that must out-weigh the rifle, near (body) and far: gun -> (dB louder, dB more under 150 Hz) over their
## loudest 200 ms. The whole near mix is held by tools/audit_fire_sounds.py.
const OVER_RIFLE: Dictionary[StringName, Vector2] = {&"sniper": Vector2(5.0, 12.0), &"shotgun": Vector2(4.0, 10.0),
	&"marksman": Vector2(3.0, 8.0), &"drum_shotgun": Vector2(3.0, 8.0)}
const WEIGHT_WINDOW := 0.2
const LOW_HZ := 150.0

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._begin("every gun has its own fire sound")
	var owner_of := {}
	var missing: Array[String] = []
	var short: Array[String] = []
	var shared: Array[String] = []
	var guns := 0
	for gun: StringName in AwWeaponPack.SOUND_CLASSES:
		guns += 1
		for layer: StringName in AwShotLayers.GUN_LAYERS:
			var n := 0
			while FileAccess.file_exists("%s%s/%s_%d.ogg" % [AwShotLayers.GUN_SOUNDS, gun, layer, n]):
				var path := "%s%s/%s_%d.ogg" % [AwShotLayers.GUN_SOUNDS, gun, layer, n]
				var stream := load(path) as AudioStream
				if stream == null or stream.get_length() < MIN_SECONDS or FileAccess.get_file_as_bytes(path).size() < MIN_BYTES:
					short.append(path)
				var sha := FileAccess.get_sha256(path)
				if owner_of.has(sha) and owner_of[sha] != gun:
					shared.append("%s = %s" % [path, owner_of[sha]])
				owner_of[sha] = gun
				n += 1
			if n == 0:
				missing.append("%s/%s" % [gun, layer])
	suite._check("every gun has all four layers %s" % [missing], guns >= 21 and missing.is_empty())
	suite._check("every layer loads and is not near-empty %s" % [short], short.is_empty())
	suite._check("no two guns share a fire sample %s" % [shared], shared.is_empty())
	suite._end()
	_modern_guns()
	_heavy_guns()
	_other_pack()
	_audit()


## Each modern gun is heard as itself, not as the gun whose art it borrows: its own layers, suppressed pairs
## and handling cues (tools/make_modern_sounds.py).
func _modern_guns() -> void:
	suite._begin("every modern gun has its own sounds")
	var owner_of := {}
	var borrowed: Array[String] = []
	var incomplete: Array[String] = []
	var shared: Array[String] = []
	var uncued: Array[String] = []
	for gun: StringName in AwWeaponPack.Modern.ids():
		if AwShotLayers.gun_of(gun) != gun or AwShotLayers.gun_of(StringName("fc_" + String(gun))) != gun:
			borrowed.append(String(gun))
		var dir := AwShotLayers.GUN_SOUNDS + String(gun) + "/"
		for layer: StringName in AwShotLayers.GUN_LAYERS:
			var path := "%s%s_0.ogg" % [dir, layer]
			if not ResourceLoader.exists(path) or load(path) == null:
				incomplete.append("%s/%s" % [gun, layer])
				continue
			var sha := FileAccess.get_sha256(path)
			if owner_of.has(sha):
				shared.append("%s = %s" % [path, owner_of[sha]])
			owner_of[sha] = gun
		if ResourceLoader.exists(dir + "suppressed_body_0.ogg") != ResourceLoader.exists(dir + "suppressed_far_0.ogg"):
			incomplete.append("%s/suppressed" % gun)
		var cues: Dictionary = AwShotLayers.ModernCues.CUES.get(gun, {})
		if not cues.has(&"draw"):
			uncued.append("%s/draw" % gun)
		for cue: StringName in cues:
			for i in int(cues[cue]):
				if not ResourceLoader.exists(AwGunCues.path_of(gun, "cue_%s_%d" % [cue, i])):
					uncued.append("%s/%s_%d" % [gun, cue, i])
	suite._check("no modern gun borrows its stand-in's sounds %s" % [borrowed], borrowed.is_empty())
	suite._check("every modern gun has all four layers, and suppressed ones in pairs %s" % [incomplete], incomplete.is_empty())
	suite._check("no two modern guns share a fire sample %s" % [shared], shared.is_empty())
	suite._check("every modern gun's handling cues exist %s" % [uncued], uncued.is_empty())
	suite._end()


## The big guns' reports carry real low end and play over the rifle's: the shot's lift moves the level ceiling too, as
## gain alone does nothing near the listener.
func _heavy_guns() -> void:
	suite._begin("the big guns out-weigh the rifle")
	for layer: StringName in [&"body", &"far"]:
		var rifle := _weight(&"rifle", layer)
		var light: Array[String] = []
		for gun: StringName in OVER_RIFLE:
			var over := _weight(gun, layer) - rifle
			var least := OVER_RIFLE[gun]
			if over.x < least.x or over.y < least.y:
				light.append("%s %.1f/%.1f dB" % [gun, over.x, over.y])
		suite._check("%s: louder than the rifle with more under 150 Hz %s (rifle %.1f/%.1f)" % [layer, light, rifle.x, rifle.y], rifle.x > -60.0 and light.is_empty())
	var flat: Array[String] = []
	if AwShotLayers.available():
		var rifle_shot := AwShotLayers.gun_shot(&"rifle")
		var lifts := rifle_shot.get(&"lift_db") != null  # a gs-audio before API level 36 has no lift
		if lifts and float(rifle_shot.get(&"lift_db")) != 0.0:
			flat.append("rifle lifted")
		for gun: StringName in OVER_RIFLE:
			var lift: float = AwShotLayers.LOUDER.get(gun, AwShotLayers.LOUDER.get(AwWeaponPack.SOUND_CLASSES[gun], 0.0))
			if lift <= 0.0 or (lifts and not is_equal_approx(float(AwShotLayers.gun_shot(gun).get(&"lift_db")), lift)):
				flat.append(String(gun))
	suite._check("their shots are lifted over the rifle's %s" % [flat], flat.is_empty())
	if AwShotLayers.available() and AwShotLayers.gun_shot(&"rifle").get(&"lift_db") != null:
		var lifts_by: Array[float] = []
		for own_gun: bool in [false, true]:
			var layers := AwShotLayers.new()
			suite.add_child(layers)
			layers.setup(&"Master", own_gun)
			var shots: Dictionary = layers.player.get(&"_shots")
			lifts_by.append(float(shots[GSAudioShotStock.id_of(&"rifle")].get(&"lift_db")))
			layers.free()
		suite._check("your own gun is lifted over the same gun in other hands (%.1f over %.1f)" % [lifts_by[1], lifts_by[0]], lifts_by[1] >= lifts_by[0] + 4.0)
	suite._end()


## The level and the level under [constant LOW_HZ] of the loudest [constant WEIGHT_WINDOW] of a gun's layer, in dB.
func _weight(gun: StringName, layer: StringName) -> Vector2:
	var stream := load("%s%s/%s_0.ogg" % [AwShotLayers.GUN_SOUNDS, gun, layer]) as AudioStream
	if stream == null:
		return Vector2(-100.0, -100.0)
	var playback := stream.instantiate_playback()
	playback.start(0.0)
	var rate := AudioServer.get_mix_rate()
	var frames := playback.mix_audio(1.0, int(stream.get_length() * rate))
	var step := int(rate * WEIGHT_WINDOW / 4.0)
	var k := 1.0 - exp(-TAU * LOW_HZ / rate)
	var a := 0.0
	var b := 0.0
	var all := PackedFloat64Array()
	var low := PackedFloat64Array()
	var all_sum := 0.0
	var low_sum := 0.0
	for i in frames.size():
		var x := frames[i].x
		a += k * (x - a)
		b += k * (a - b)
		all_sum += x * x
		low_sum += b * b
		if (i + 1) % step == 0:
			all.append(all_sum)
			low.append(low_sum)
	var best := Vector2.ZERO
	for i in range(4, all.size()):
		best.x = maxf(best.x, all[i] - all[i - 4])
		best.y = maxf(best.y, low[i] - low[i - 4])
	return Vector2(10.0 * log(maxf(best.x / (step * 4), 1e-10)) / log(10.0), 10.0 * log(maxf(best.y / (step * 4), 1e-10)) / log(10.0))


## A gun another pack registers plays its own layers, and takes none of this pack's attachments.
func _other_pack() -> void:
	suite._begin("a gun of another pack")
	suite._check("an unknown gun has no shot of its own", not AwShotLayers.has_gun_sound(&"suite_other_gun"))
	AwShotLayers.PackGuns.add(&"suite_other_gun", AwShotLayers.GUN_SOUNDS + "battle_rifle", &"battle")
	suite._check("a registered gun has one", AwShotLayers.has_gun_sound(&"suite_other_gun"))
	var shot := AwShotLayers.gun_shot(&"suite_other_gun")  # null without gs-audio
	suite._check("its shot carries its own layers", not AwShotLayers.available() or (shot != null
		and shot.get(&"id") == AwShotLayers.gun_shot_id(&"suite_other_gun") and (shot.get(&"attack") as PackedStringArray).size() == 2))
	var gun := GSWeaponDef.new()
	gun.id = &"suite_other_gun"
	gun.mounts.assign([&"optic", &"muzzle"])
	suite._check("without the own_parts tag it takes this pack's optics", not AwAttachmentPack.catalogue().choices_for(gun).get(&"optic", []).is_empty())
	gun.tags.assign([AwAttachmentPack.TAG_OWN_PARTS])
	suite._check("with it, none", AwAttachmentPack.catalogue().choices_for(gun).values().all(func(ids: Array) -> bool: return ids.is_empty()))
	AwShotLayers.PackGuns.remove(&"suite_other_gun")
	var fitting := GSWeaponFitting.new()
	fitting.fit(&"muzzle", &"suite_other_can")
	suite._check("an unknown part suppresses nothing", not AwAttachmentPack.suppresses(fitting))
	AwAttachmentArt.add_source(&"suite_other_pack", Callable(get_script(), &"_other_can"))
	suite._check("another pack's suppressor draws the suppressed flash", AwAttachmentPack.suppresses(fitting))
	var heard := GSWeaponFitting.new()
	suite._check("a bare gun is as loud as itself", AwAttachmentPack.report_scale_for(heard) == 1.0 and AwAttachmentPack.report_scale_for(null) == 1.0)
	heard.fit(&"muzzle", &"muzzle_brake")
	suite._check("a muzzle brake is louder", AwAttachmentPack.report_scale_for(heard) > 1.0)
	heard.remove(&"muzzle")
	heard.fit(&"ammo", &"ammo_subsonic")
	suite._check("subsonic rounds are quieter", AwAttachmentPack.report_scale_for(heard) < 1.0)
	AwAttachmentArt.remove_source(&"suite_other_pack")
	suite._end()


static func _other_can(id: StringName) -> Dictionary:
	return {"path": "", "suppressed": true} if id == &"suite_other_can" else {}


## What a player hears and feels from every gun, resolved through the runtime rather than the files: its layered
## shot (every layer filled), the single-sound fallback, the dry click, both reload stages, a bullet climb and a drawn kick (the held beam excepted from the kick).
func _audit() -> void:
	suite._begin("every gun sounds and kicks")
	var defs := AwSpawnProvider.weapon_defs()
	var silent: Array[String] = []
	var unlayered: Array[String] = []
	var still: Array[String] = []
	for gun: StringName in AwWeaponPack.SOUND_CLASSES:
		if AwWeaponSound.stream_for(gun, GSWeaponOutcome.KIND_SHOT) == null:
			silent.append("%s/shot" % gun)
		if AwWeaponSound.dry_stream(gun) == null:
			silent.append("%s/dry" % gun)
		for stage: StringName in [AwWeaponSound.RELOAD_OUT, AwWeaponSound.RELOAD_IN]:
			if AwWeaponSound.reload_stream(gun, stage) == null:
				silent.append("%s/%s" % [gun, stage])
		if AwShotLayers.available():
			var shot := AwShotLayers.gun_shot(gun)
			if shot == null or AwShotLayers.GUN_LAYERS.any(func(layer: StringName) -> bool: return (shot.get(layer) as PackedStringArray).is_empty()):
				unlayered.append(String(gun))
		var def := suite._def(defs, StringName("aw_" + String(gun))) as GSWeaponDef
		var b := def.tuning as GSWeaponBallistics if def != null else null
		if def != null and def.behaviour_path == AwWeaponPack.BEAM:
			continue  # a held beam has no shots to kick: it ramps instead, and any climb would drag its tracking off target
		if b == null or b.recoil_pitch <= 0.0:
			still.append("%s climb" % gun)
			continue
		var kick: Array[float] = suite._kick_trace(def.params, Vector2(b.recoil_pitch, b.recoil_yaw), float(def.use_interval_ticks) / float(AwWeaponPack.TICK_RATE))
		if kick[0] <= 0.0 or kick[1] <= 0.0:
			still.append("%s drawn %.2f/%.2f" % [gun, kick[0], kick[1]])
	suite._check("every gun has a shot, a dry click and both reload sounds %s" % [silent], silent.is_empty())
	suite._check("every gun's layered shot fills all four layers %s (layered player %s)" % [unlayered, AwShotLayers.available()], unlayered.is_empty())
	suite._check("every gun climbs the bullets and kicks the camera and the drawn gun %s" % [still], still.is_empty())
	suite._end()
