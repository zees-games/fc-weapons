class_name AwShotLayers
extends Node

## gs-audio's layered, room-aware shot (GSShotPlayer) for AwShotFx. Duck-typed by script path so a project without gs-audio, or a class with no stock shot, falls back to AwShotFx's single sound.

const PackGuns := preload("res://addons/fc_weapons/content/aw_pack_guns.gd")
## The modern guns ship sounds under their own ids, though their art is a stand-in's.
const ModernCues := preload("res://addons/fc_weapons/view/aw_modern_cues.gd")
const CHANNEL := "aw.shot_layers"
const ROOT := "res://addons/gs_audio/"
const PLAYER := ROOT + "runtime/gs_shot_player.gd"
const MANAGER := ROOT + "runtime/gs_audio_manager.gd"
const ENCLOSURE := ROOT + "runtime/gs_audio_enclosure.gd"
const CATALOGUE := ROOT + "core/gs_audio_catalogue.gd"
const SHOT_STOCK := ROOT + "core/gs_audio_shot_stock.gd"

## Weapon classes with a stock shot; the suppressed class plays the light set, suppressed.
const STOCK_CLASSES: Array[StringName] = [&"light", &"magnum", &"smg", &"rifle", &"heavy", &"sniper", &"shotgun", &"launcher", &"minigun", &"beam", &"charge", &"swing", &"throw"]

## Each gun's own layers (tools/make_fire_sounds.py): attack, body, open-air tail and far, two variants each.
const GUN_SOUNDS := "res://addons/fc_weapons/assets/sounds/"
const GUN_LAYERS: Array[StringName] = [&"attack", &"body", &"tail_outdoor", &"far"]
## A suppressed gun's own report, where it ships one; else the set of its class's stock stays.
const SUPPRESSED_LAYERS: Array[StringName] = [&"suppressed_body", &"suppressed_far"]
const GUN_PREFIX := "aw_gun_"
## Decibels a gun class's shot stands over the others at every distance. Goes to GSShotDef.lift_db
## (gain and level ceiling; not the suppressed layers). Read once, when the shot is registered.
const LOUDER: Dictionary[StringName, float] = {&"sniper": 5.0, &"shotgun": 4.0, &"marksman": 2.5, &"autoshot": 2.5, &"axmc": 9.0}
## Decibels the local player's own gun stands over everybody else's, on top of [constant LOUDER] (GSShotDef.lift_db:
## right at the muzzle every near shot sits on the level ceiling, so only the ceiling can tell yours apart).
const OWN_LIFT_DB := 5.0

## Whose stock room tails and suppressed set a gun class without a stock shot borrows.
const ROOM_FROM := {&"mpistol": &"smg", &"derringer": &"light", &"carbine": &"rifle", &"battle": &"heavy",
	&"marksman": &"heavy", &"lmg": &"rifle", &"autoshot": &"shotgun", &"grenade": &"launcher", &"rail": &"charge"}

## Steps the room probe itself from the viewport's camera, for one shared by many shooters ([AwFxPool]); off, the owner calls [method probe].
var follow_camera: bool = false:
	set(on):
		follow_camera = on
		_sleep_unless_following()

var player: Node = null
var enclosure: Node = null
var manager: Node = null

var _stock: GDScript = null
var _ready_ok := false
## Gun names (unprefixed) whose own shot registered.
var _guns: Dictionary = {}


## True when gs-audio's shot player and stock are linked in this project.
static func available() -> bool:
	for path in [PLAYER, MANAGER, ENCLOSURE, CATALOGUE, SHOT_STOCK]:
		if not ResourceLoader.exists(path):
			return false
	return true


## The stock shot class for a AwWeaponSound class, or empty for a class with none.
static func shot_class(weapon_class: StringName) -> StringName:
	if weapon_class == AwWeaponSound.SUPPRESSED:
		return &"light"
	return weapon_class if STOCK_CLASSES.has(weapon_class) else &""


## The pack gun [param weapon_id] names, a host's prefix stripped (the longest name it ends in), or empty.
static func gun_of(weapon_id: StringName) -> StringName:
	if AwWeaponPack.SOUND_CLASSES.has(weapon_id) or PackGuns.dirs.has(weapon_id) or ModernCues.CUES.has(weapon_id):
		return weapon_id
	# A host's "fc_ak12" is the modern ak12; looked up before the stand-in, whose sounds it no longer borrows.
	var best := &""
	for gun: StringName in ModernCues.CUES:
		if String(weapon_id).ends_with("_" + String(gun)) and String(gun).length() > String(best).length():
			best = gun
	if best != &"":
		return best
	# A gun with no sounds of its own fires its stand-in's.
	weapon_id = AwWeaponPack.Modern.resolve(weapon_id)
	if AwWeaponPack.SOUND_CLASSES.has(weapon_id):
		return weapon_id
	for gun: StringName in AwWeaponPack.SOUND_CLASSES:
		if String(weapon_id).ends_with("_" + String(gun)) and String(gun).length() > String(best).length():
			best = gun
	return best


## True when [param gun] (a [method gun_of] name) is registered at its first report rather than at setup.
static func registers_late(gun: StringName) -> bool:
	return PackGuns.dirs.has(gun) or ModernCues.CUES.has(gun)


## True when [param weapon_id]'s gun ships its own suppressed report.
# hot-script: hook a host's shot-sound override asks whether to play the gun's own set
static func has_suppressed_sound(weapon_id: StringName) -> bool:
	var gun := gun_of(weapon_id)
	var dir: String = PackGuns.dirs.get(gun, GUN_SOUNDS.path_join(gun))
	return gun != &"" and ResourceLoader.exists(dir.path_join("suppressed_body_0.ogg"))


## True when [param weapon_id]'s gun ships its own layered shot.
static func has_gun_sound(weapon_id: StringName) -> bool:
	var gun := gun_of(weapon_id)
	return gun != &"" and ResourceLoader.exists(PackGuns.dirs.get(gun, GUN_SOUNDS + String(gun) + "/") + "attack_0.ogg")


func _ready() -> void:
	_sleep_unless_following()


## Only a probe that steps itself is called each frame.
func _sleep_unless_following() -> void:
	set_process(follow_camera and _ready_ok)


func is_ready() -> bool:
	return _ready_ok


## Builds the manager, player and enclosure once. False when gs-audio is missing or a stock shot fails to register.
func setup(send_bus: StringName, own_gun := false) -> bool:
	if _ready_ok:
		return true
	if not available():
		return false
	_stock = load(SHOT_STOCK)
	manager = (load(MANAGER) as GDScript).new()
	manager.set(&"catalogue", (load(CATALOGUE) as GDScript).new())
	manager.set(&"register_as_service", false)
	manager.set(&"apply_mixer_to_buses", false)
	manager.set(&"limit_master", false)
	add_child(manager)
	var made: GSResult = manager.call(&"setup")
	if not made.ok:
		GSLog.warn(CHANNEL, "the audio manager did not start", {"cause": str(made)})
		return false
	enclosure = (load(ENCLOSURE) as GDScript).new()
	enclosure.set(&"send_bus", send_bus)
	add_child(enclosure)
	player = (load(PLAYER) as GDScript).new()
	player.set(&"manager", manager)
	player.set(&"min_lift_db", OWN_LIFT_DB if own_gun else 0.0)  # the local gun over everybody else's
	player.set(&"enclosure", enclosure)
	add_child(player)
	for weapon_class in STOCK_CLASSES:
		var res: GSResult = player.call(&"register", _stock.call(&"shot", weapon_class))
		if not res.ok:
			GSLog.warn(CHANNEL, "a stock shot did not register", {"class": weapon_class, "cause": str(res)})
			return false
	for gun: StringName in AwWeaponPack.SOUND_CLASSES:
		_register_gun(gun)
	for gun: StringName in PackGuns.dirs:
		_register_gun(gun)
	_ready_ok = true
	_sleep_unless_following()
	return true


## [param gun]'s shot definition for a GSShotPlayer: its class's stock (room tails, suppressed set, gain) with the
## gun's own layers over it, registered as [method gun_shot_id]. Null when the gun has none or gs-audio is missing.
static func gun_shot(gun: StringName) -> Resource:
	var weapon_class: StringName = PackGuns.classes.get(gun,
			AwWeaponPack.SOUND_CLASSES.get(AwWeaponPack.Modern.resolve(gun) if ModernCues.CUES.has(gun) else gun, &""))
	if weapon_class == &"" or not has_gun_sound(gun) or not available():
		return null
	var base: Resource = (load(SHOT_STOCK) as GDScript).call(&"shot", ROOM_FROM.get(weapon_class, shot_class(weapon_class)))
	if base == null:
		return null
	var def := base.duplicate()
	def.set(&"id", StringName(GUN_PREFIX + String(gun)))
	var dir: String = PackGuns.dirs.get(gun, GUN_SOUNDS + String(gun) + "/")
	for layer in GUN_LAYERS + SUPPRESSED_LAYERS:
		var paths := PackedStringArray()
		while ResourceLoader.exists("%s%s_%d.ogg" % [dir, layer, paths.size()]):
			paths.append("%s%s_%d.ogg" % [dir, layer, paths.size()])
		if not paths.is_empty():
			def.set(layer, paths)
	def.set(&"lift_db", LOUDER.get(gun, LOUDER.get(weapon_class, 0.0)))  # nothing on a gs-audio under API level 36
	return def


## The id [method gun_shot] registers [param weapon_id]'s own shot under (a host's prefix stripped), or empty.
static func gun_shot_id(weapon_id: StringName) -> StringName:
	var gun := gun_of(weapon_id)
	return StringName(GUN_PREFIX + String(gun)) if gun != &"" else &""


func _register_gun(gun: StringName) -> void:
	var def := gun_shot(gun)
	if def == null:
		return
	var res: GSResult = player.call(&"register", def)
	if res.ok:
		_guns[gun] = true
	else:
		GSLog.warn(CHANNEL, "a gun's own shot did not register", {"gun": gun, "cause": str(res)})


## True when [param weapon_id]'s own shot is registered here.
func plays_gun(weapon_id: StringName) -> bool:
	return _guns.has(gun_of(weapon_id))


## Plays a shot of [param weapon_class] at [param at], heard from [param listener]: [param weapon_id]'s own when it has
## one, else the class's stock, [param volume_scale] times as loud. False when it could not, and the caller plays its
## single sound.
func fire(weapon_class: StringName, at: Vector3, listener: Vector3, weapon_id: StringName = &"", volume_scale: float = 1.0) -> bool:
	var stock_class := shot_class(weapon_class)
	var own := gun_of(weapon_id)
	if _ready_ok and registers_late(own) and not _guns.has(own):
		_register_gun(own)
	var has_own := plays_gun(weapon_id)
	if (stock_class == &"" and not has_own) or not _ready_ok:
		return false
	manager.set(&"listener_position", listener)
	var id: StringName = gun_shot_id(weapon_id) if has_own else _stock.call(&"id_of", stock_class)
	var res: GSResult = player.call(&"fire", id, at, weapon_class == AwWeaponSound.SUPPRESSED, volume_scale)
	return res.ok and int(res.value_or(0)) > 0


func _process(delta: float) -> void:
	if not follow_camera or not _ready_ok:
		return
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		probe(delta, camera.global_position, camera.get_world_3d().direct_space_state)


## Measures the room around [param listener] for the tail; call every frame.
func probe(delta: float, listener: Vector3, space: PhysicsDirectSpaceState3D) -> void:
	if _ready_ok:
		enclosure.call(&"step", delta, listener, space)
