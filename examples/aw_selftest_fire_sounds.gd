extends RefCounted

## The fire-sound ratchet of aw_selftest.gd: every gun in AwWeaponPack.SOUND_CLASSES has its own layered shot, each
## file loads and is not trivially short, and no two guns share a file. Clipping, DC offset and spectra are measured by
## tools/audit_fire_sounds.py (it decodes; this suite only checks presence and uniqueness). Reports through the suite.

const MIN_BYTES := 2000
const MIN_SECONDS := 0.03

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
	_other_pack()
	_audit()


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
