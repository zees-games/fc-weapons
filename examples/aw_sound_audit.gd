extends RefCounted

## What every weapon of the pack plays for each moment, resolved the way play resolves it. The committed table
## (docs/sound-audit.tsv) is [method table]; examples/aw_selftest_sound_audit.gd fails on a [constant MISSING] cell and on a stale table.
## A cell: [code]own[/code] the gun's own recording; [code]standin[/code] its own file, cut from another calibre's recording;
## [code]family[/code] a handling set several guns share; [code]stock[/code] GameSpice Audio's shared recording;
## [code]synth[/code] generated, not a recording; [code]MISSING[/code] nothing plays; [code]-[/code] the weapon has no such moment.
## Reload and cycle cells list each cue once: [code]cue=source[/code].

const ReloadCues := preload("res://addons/fc_weapons/view/aw_reload_cues.gd")
const ReloadSequence := preload("res://addons/fc_weapons/view/aw_reload_sequence.gd")

const MISSING := "MISSING"
const COLUMNS: Array[String] = ["id", "fire", "distant", "suppressed", "reload", "draw", "dry", "cycle", "projectile", "explosion"]
## Own report files that are generated (tools/make_fire_sounds.py MADE: rail, plasma, tube pop).
const SYNTH_FIRE: Array[StringName] = [&"beamer", &"charge_rifle"]
## Modern guns whose report is cut from a neighbouring calibre (tools/make_modern_sounds.py FIRE, real = False).
const STANDIN_FIRE: Array[StringName] = [&"ak12", &"m7", &"rfb", &"scar_h", &"g28", &"mk14_ebr", &"vss", &"sr25", &"m250",
	&"negev_ng7", &"five_seven", &"rhino60", &"p90", &"mp7a2", &"axmc", &"mrad", &"dvl10", &"m2010", &"carl_gustaf", &"javelin",
	&"stinger", &"revolver"]
## Built-in suppressor: the report itself is the suppressed one.
const INTEGRAL: Array[StringName] = [&"vss", &"dvl10"]
const NO_SUPPRESSOR_CLASSES: Array[StringName] = [&"launcher", &"grenade", &"beam", &"rail", &"minigun"]
const PROJECTILE_CLASSES: Array[StringName] = [&"launcher", &"grenade"]


static func table() -> String:
	var lines := PackedStringArray(["\t".join(PackedStringArray(COLUMNS))])
	for id: StringName in AwWeaponPack.IDS:
		var cells := row(id)
		var out := PackedStringArray()
		for column: String in COLUMNS:
			out.append(str(cells.get(column, "-")))
		lines.append("\t".join(out))
	return "\n".join(lines) + "\n"


static func row(id: StringName) -> Dictionary:
	var out := {"id": String(id)}
	if id == &"knife":
		out["fire"] = _stock(&"swing")
		out["draw"] = _source(GSWeaponSound.pick_feel(&"light", &"equip"))
		return out
	if AwGrenadeSound.STEMS.has(id):
		out["fire"] = _stock(&"throw")
		out["draw"] = _stock(&"pin_pull")
		out["explosion"] = "own" if AwGrenadeSound.count(id) > 0 else MISSING
		return out
	if id == &"claymore":
		out["draw"] = _cue(id, &"draw")
		out["explosion"] = _stock(&"explosion")
		return out
	var gun := AwShotLayers.gun_of(id)
	var voice := AwWeaponPack.Modern.resolve(id)
	var sound_class: StringName = AwWeaponPack.SOUND_CLASSES.get(voice, &"")
	var dir: String = AwShotLayers.GUN_SOUNDS.path_join(gun)
	var has := func(file: String) -> bool: return gun != &"" and ResourceLoader.exists(dir.path_join(file))
	var own_kind := "standin" if STANDIN_FIRE.has(gun) else "own"
	out["fire"] = ("synth" if SYNTH_FIRE.has(gun) else own_kind) if has.call("attack_0.ogg") else _source(GSWeaponSound.pick_class(sound_class))
	out["distant"] = ("synth" if SYNTH_FIRE.has(gun) else own_kind) if has.call("far_0.ogg") else _source(GSWeaponSound.pick_far(sound_class))
	if INTEGRAL.has(gun):
		out["suppressed"] = out["fire"]
	elif not NO_SUPPRESSOR_CLASSES.has(sound_class) and id != &"ksg" and id != &"rhino60":
		out["suppressed"] = own_kind if has.call("suppressed_body_0.ogg") else _source(AwWeaponSound.stream_for(id, AwWeaponSound.SUPPRESSED))
	var art := AwWeaponVisual.make(id)
	AwArtDress.apply(art, AwWeaponArt.row_of(id))
	out["draw"] = _cue(id, &"draw", GSWeaponSound.pick_feel(sound_class, &"equip"))
	out["dry"] = _cue(id, &"dry", AwWeaponSound.dry_stream(id))
	var cues: Array[StringName] = []
	var style := ReloadSequence.style_of(art)
	if style != &"generic":
		for left: int in [1, 0]:
			var seq := ReloadSequence.new()
			seq.compose(art, ReloadSequence.anchors_for(Vector3.ZERO, Vector3(0.0, 0.0, -0.3), Vector3(0.0, 0.0, -0.6), null,
				art.reload.get("anchors", {}), Transform3D.IDENTITY), 30, left)
			for planned: Dictionary in ReloadCues.plan(seq):
				if not cues.has(planned.cue):
					cues.append(planned.cue)
	if not cues.is_empty():
		out["reload"] = _cue_list(id, cues)
	else:
		# No sequenced reload: the class's two magazine sounds play.
		out["reload"] = "out=%s in=%s" % [_source(GSWeaponSound.pick_reload(sound_class, &"out")), _source(GSWeaponSound.pick_reload(sound_class, &"in"))]
	var cycle := String(AwWeaponArt.row_of(id).get("cycle_style", ""))
	if AwViewModel.CYCLE_CUES.has(StringName(cycle)):
		var strokes: Array[StringName] = []
		strokes.assign(AwViewModel.CYCLE_CUES[StringName(cycle)])
		out["cycle"] = _cue_list(id, strokes)
	if PROJECTILE_CLASSES.has(sound_class):
		out["projectile"] = MISSING  # nothing plays on a round in flight: fc-weapons and the game have no path for it
		out["explosion"] = _stock(&"explosion")
	return out


static func _cue_list(id: StringName, cues: Array[StringName]) -> String:
	var parts := PackedStringArray()
	for cue: StringName in cues:
		parts.append("%s=%s" % [cue, _cue(id, cue)])
	return " ".join(parts)


## What [method AwShotFx.play_cue] would play for [param cue]; [param otherwise] is that moment's own fallback.
static func _cue(id: StringName, cue: StringName, otherwise: AudioStream = null) -> String:
	var s := AwGunCues.stream(id, cue, 0)
	if s == null:
		s = otherwise if otherwise != null else GSWeaponSound.pick(StringName("cue_%s" % cue), 0)
	return _source(s)


static func _stock(name: StringName) -> String:
	return _source(GSWeaponSound.pick(name, 0))


static func _source(s: AudioStream) -> String:
	if s == null:
		return MISSING
	var path := s.resource_path
	if path.is_empty():
		return "synth"  # baked from a recipe
	if path.contains("/sounds/handling/"):
		return "family"
	if path.contains("/fc_weapons/"):
		return "own"
	# GameSpice Audio's cue_* files are synthesised (tools/make_reload_cues.py); the rest are CC0 / CC-BY recordings.
	return "synth" if path.get_file().begins_with("cue_") else "stock"
