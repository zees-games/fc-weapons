class_name AwShotLayers
extends GSSimAwLayersNode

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
	return ClassDB.class_call_static(&"GSSimRigHooks", &"aw_gun", weapon_id)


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
	return ClassDB.class_call_static(&"GSSimRigHooks", &"aw_has_gun_sound", weapon_id)


func _ready() -> void:
	_sleep_unless_following()


## Only a probe that steps itself is called each frame.
func _sleep_unless_following() -> void:
	set_process(follow_camera and _ready_ok)


func is_ready() -> bool:
	return _ready_ok


## Builds the manager, player and enclosure once. False when gs-audio is missing or a stock shot fails to register.
func setup(send_bus: StringName, own_gun := false) -> bool:
	return ClassDB.class_call_static(&"GSSimRigHooks", &"aw_setup_layers", self, send_bus, own_gun)


## [param gun]'s shot definition for a GSShotPlayer: its class's stock (room tails, suppressed set, gain) with the
## gun's own layers over it, registered as [method gun_shot_id]. Null when the gun has none or gs-audio is missing.
static func gun_shot(gun: StringName) -> Resource:
	return ClassDB.class_call_static(&"GSSimRigHooks", &"aw_gun_shot", gun)


## The id [method gun_shot] registers [param weapon_id]'s own shot under (a host's prefix stripped), or empty.
static func gun_shot_id(weapon_id: StringName) -> StringName:
	var gun := gun_of(weapon_id)
	return StringName(GUN_PREFIX + String(gun)) if gun != &"" else &""


func _register_gun(gun: StringName) -> void:
	ClassDB.class_call_static(&"GSSimRigHooks", &"aw_register_gun", self, gun)


## Measures the room around [param listener] for the tail; call every frame.
func probe(delta: float, listener: Vector3, space: PhysicsDirectSpaceState3D) -> void:
	if _ready_ok:
		enclosure.call(&"step", delta, listener, space)
