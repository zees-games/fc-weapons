class_name AwAttachmentPack
extends RefCounted

## The pack's attachments: each is its own item (`att_<id>`), drawn by its own model on a gun's `socket_<mount>`
## ([AwAttachmentSockets] says which guns have which mount). A host builds [method catalogue] once, validates a fitting
## against it on the server and applies it to the gun's def; the view reads [method art_of] through [AwAttachmentArt].

const SOURCE := &"fc_weapons"
const MODEL_DIR := "res://addons/fc_weapons/assets/attachments/"
const ITEM_PREFIX := "att_"
## A gun of another pack that carries this tag takes only the parts made for it, never these.
const TAG_OWN_PARTS := &"own_parts"
const Buckshot40 := preload("aw_buckshot_40mm.gd")
const GSWeaponApi := preload("res://addons/gs_weapon/gs_weapon_api.gd")
## The gs-weapon level that builds the behaviour an attachment names; an older one keeps the grenade.
const REFIT_LEVEL := 106
## What a `loud` part and a `subsonic` one do to the volume of the report.
const LOUD_SCALE := 1.4
const SUBSONIC_SCALE := 0.7

## id -> {name, mount, scale (def or tuning field -> multiplier), add, params, excludes, fits (tags; any), blocks,
## aim, zoom, zooms, sway, stand_in, true_size, overlap}. `zoom` is the field-of-view multiplier at full aim (0.33 is a 3x sight), `zooms`
## the steps a magnification toggle cycles; a sidearm takes no magnified optic. `stand_in` is the part drawn until
## `<id>.tscn` exists. Mount `ammo` is an ammunition type: numbers and params only, nothing drawn; none fitted is
## ball, 00 buck or HE. `true_size` draws a magazine part unscaled to the gun's well (a drum). Compatibility is by the weapon's class tags ([method class_tags]).
const ROWS := {
	&"red_dot": {"name": "Red Dot", "mount": &"optic", "aim": &"glass", "zoom": 0.83},
	&"holo": {"name": "Holographic Sight", "mount": &"optic", "aim": &"glass", "zoom": 0.75},
	&"holo_mag": {"name": "Holo + Magnifier", "mount": &"optic", "aim": &"glass", "zoom": 0.75, "zooms": [0.75, 0.33], "excludes": [&"sidearm"], "scale": {"deploy_ticks": 1.1}},
	&"prism_3x": {"name": "3x Prism", "mount": &"optic", "aim": &"glass", "zoom": 0.33, "excludes": [&"sidearm"]},
	&"prism_4x": {"name": "4x Prism", "mount": &"optic", "aim": &"glass", "zoom": 0.25, "excludes": [&"sidearm"]},
	&"lpvo_1_10": {"name": "1-10x LPVO", "mount": &"optic", "aim": &"scoped", "zoom": 0.83, "zooms": [0.83, 0.25, 0.1], "excludes": [&"sidearm"]},
	&"scope_6x": {"name": "6x Scope", "mount": &"optic", "aim": &"scoped", "zoom": 0.17, "excludes": [&"sidearm"]},
	&"scope_7_35": {"name": "7-35x Scope", "mount": &"optic", "aim": &"scoped", "zoom": 0.14, "zooms": [0.14, 0.06, 0.03], "excludes": [&"sidearm"]},
	&"thermal": {"name": "Thermal Sight", "mount": &"optic", "aim": &"scoped", "zoom": 0.33, "excludes": [&"sidearm"], "params": {"thermal": true}, "scale": {"deploy_ticks": 1.15}},
	&"canted_dot": {"name": "Canted Dot", "mount": &"canted", "aim": &"glass", "zoom": 0.83, "excludes": [&"sidearm"], "params": {"canted": true}},
	&"suppressor": {"name": "Suppressor", "mount": &"muzzle", "scale": {"damage": 0.92, "recoil_pitch": 0.9, "muzzle_velocity": 0.97}, "params": {"suppressed": true}},
	&"compensator": {"sway": 0.9, "name": "Compensator", "mount": &"muzzle", "scale": {"recoil_pitch": 0.75, "recoil_yaw": 0.8}},
	&"muzzle_brake": {"name": "Muzzle Brake", "mount": &"muzzle", "scale": {"recoil_pitch": 0.65, "recoil_yaw": 0.9}, "params": {"loud": true}, "excludes": [&"shotgun"]},
	&"flash_hider": {"name": "Flash Hider", "mount": &"muzzle", "scale": {"recoil_pitch": 0.95}, "params": {"muzzle_flash": "none"}, "excludes": [&"shotgun"]},
	&"breacher": {"name": "Breacher", "mount": &"muzzle", "params": {"breacher": true}, "fits": [&"shotgun"]},
	&"barrel_short": {"name": "Short Barrel", "art": false, "mount": &"barrel", "sway": 1.1, "scale": {"deploy_ticks": 0.85, "weight": 0.95, "recoil_pitch": 1.12, "falloff_start": 0.8, "muzzle_velocity": 0.9}, "excludes": [&"sidearm", &"shotgun"]},
	&"barrel_heavy": {"name": "Heavy Barrel", "mount": &"barrel", "sway": 0.85, "scale": {"deploy_ticks": 1.15, "weight": 1.08, "falloff_start": 1.2, "muzzle_velocity": 1.1}, "excludes": [&"sidearm", &"shotgun"]},
	# Integrally suppressed and locked to subsonic, so it takes the muzzle and the ammunition with it.
	&"barrel_suppressed": {"name": "Integral Suppressor", "mount": &"barrel", "blocks": [&"muzzle", &"ammo"], "scale": {"damage": 0.85, "recoil_pitch": 0.85, "muzzle_velocity": 0.4, "falloff_start": 0.7}, "add": {"tracer_interval": -1000}, "params": {"suppressed": true, "subsonic": true}, "excludes": [&"sidearm", &"shotgun"], "whole_barrel": true},
	&"barrel_fluted": {"name": "Fluted Barrel", "mount": &"barrel", "sway": 0.92, "scale": {"falloff_start": 1.08, "muzzle_velocity": 1.04, "weight": 0.98}, "excludes": [&"sidearm", &"shotgun"]},
	&"vertical_grip": {"sway": 0.65, "name": "Vertical Grip", "mount": &"underbarrel", "scale": {"recoil_pitch": 0.8}},
	&"angled_grip": {"sway": 0.75, "name": "Angled Grip", "mount": &"underbarrel", "scale": {"recoil_yaw": 0.7, "spread_moving": 0.85}},
	&"stubby_grip": {"sway": 0.85, "name": "Stubby Grip", "mount": &"underbarrel", "scale": {"deploy_ticks": 0.85, "spread_moving": 0.75}},
	&"bipod": {"name": "Bipod", "mount": &"underbarrel", "scale": {"weight": 1.06, "recoil_braced": 0.55}, "params": {"bipod": true}, "excludes": [&"sidearm", &"smg"]},
	&"gl_m320": {"name": "M320 Launcher", "mount": &"underbarrel", "scale": {"weight": 1.15, "deploy_ticks": 1.1}, "params": {"alt_fire": "gl_m320"}, "excludes": [&"sidearm", &"smg", &"shotgun", &"lmg", &"sniper"]},
	&"masterkey": {"name": "Masterkey Shotgun", "mount": &"underbarrel", "scale": {"weight": 1.12, "deploy_ticks": 1.1}, "params": {"alt_fire": "masterkey"}, "excludes": [&"sidearm", &"smg", &"shotgun", &"lmg", &"sniper"]},
	&"laser": {"sway": 0.85, "name": "Laser Sight", "mount": &"side", "beam": Vector3(0.018, 0.004, -0.0468), "scale": {"spread": 0.8, "spread_moving": 0.85}},
	# No beam: it shows only through night vision, which this game does not have.
	&"laser_ir": {"sway": 0.9, "name": "IR Laser", "mount": &"side", "scale": {"spread": 0.85, "spread_moving": 0.9}, "params": {"laser_ir": true}},
	&"flashlight": {"name": "Flashlight", "mount": &"side", "params": {"flashlight": true}},
	&"extended_mag": {"sway": 1.1, "name": "Extended Magazine", "mount": &"magazine", "scale": {"magazine": 1.5, "reload_ticks": 1.15}, "overlap": 0.018},
	&"drum_mag": {"sway": 1.2, "name": "Drum Magazine", "mount": &"magazine", "scale": {"magazine": 2.4, "reload_ticks": 1.45, "weight": 1.12}, "excludes": [&"sidearm", &"sniper"], "true_size": true},
	&"fast_mag": {"name": "Fast Magazine", "mount": &"magazine", "scale": {"reload_ticks": 0.75}},
	&"stock_skeleton": {"name": "Skeleton Stock", "mount": &"stock", "sway": 1.12, "scale": {"weight": 0.92, "deploy_ticks": 0.85, "recoil_pitch": 1.1}, "excludes": [&"sidearm"], "hides": [&"stock", &"stock_wrap"]},
	&"stock_precision": {"name": "Precision Stock", "mount": &"stock", "sway": 0.7, "scale": {"weight": 1.1, "deploy_ticks": 1.15, "recoil_pitch": 0.85}, "excludes": [&"sidearm"], "hides": [&"stock", &"stock_wrap"]},
	&"stock_none": {"name": "No Stock", "mount": &"stock", "sway": 1.3, "scale": {"weight": 0.85, "deploy_ticks": 0.75, "recoil_pitch": 1.4, "recoil_yaw": 1.3, "spread_moving": 0.8}, "excludes": [&"sidearm"], "hides": [&"stock", &"stock_wrap"]},
	&"grip_stippled": {"name": "Stippled Grip", "mount": &"grip", "scale": {"deploy_ticks": 0.88, "recoil_yaw": 0.88}},
	&"ammo_ap": {"name": "Armour-Piercing", "mount": &"ammo", "scale": {"damage": 0.92, "penetration": 1.8, "drag": 0.9}, "params": {"ammo": "ap"}, "excludes": [&"shotgun", &"launcher_40mm", &"recoilless"]},
	&"ammo_jhp": {"name": "Hollow Point", "mount": &"ammo", "scale": {"damage": 1.2, "penetration": 0.35, "drag": 1.15}, "params": {"ammo": "jhp"}, "excludes": [&"shotgun", &"lmg", &"launcher_40mm", &"recoilless"]},
	&"ammo_subsonic": {"name": "Subsonic", "mount": &"ammo", "scale": {"damage": 0.88, "muzzle_velocity": 0.4, "falloff_start": 0.75, "recoil_pitch": 0.9}, "add": {"tracer_interval": -1000}, "params": {"ammo": "subsonic", "subsonic": true}, "excludes": [&"shotgun", &"lmg", &"launcher_40mm", &"recoilless"]},
	# One ball in place of the pellets: scale to nothing and add one, whatever the gun's count.
	&"ammo_slug": {"name": "Slug", "mount": &"ammo", "scale": {"pellets": 0.001, "damage": 5.0, "spread": 0.2, "spread_moving": 0.4, "falloff_start": 2.5, "penetration": 1.5}, "add": {"pellets": 1}, "params": {"ammo": "slug"}, "fits": [&"shotgun"]},
	&"ammo_dragon": {"name": "Dragon's Breath", "mount": &"ammo", "scale": {"damage": 0.6, "falloff_start": 0.6, "max_range": 0.3, "penetration": 0.2}, "params": {"ammo": "dragon", "ignite": true}, "fits": [&"shotgun"]},
	&"ammo_flechette": {"name": "Flechette", "mount": &"ammo", "scale": {"damage": 0.8, "spread": 0.6, "spread_moving": 0.7, "penetration": 2.5, "drag": 0.6, "falloff_start": 1.4}, "params": {"ammo": "flechette"}, "fits": [&"shotgun"]},
	&"ammo_heat": {"name": "HEAT", "mount": &"ammo", "scale": {"damage": 1.6, "splash_radius": 0.6, "penetration": 3.0}, "params": {"ammo": "heat", "round": "heat"}, "fits": [&"recoilless"]},
	&"ammo_smoke": {"name": "Smoke", "mount": &"ammo", "scale": {"damage": 0.1, "splash_damage": 0.001}, "params": {"ammo": "smoke", "round": "smoke", "projectile_id": "smoke"}, "fits": [&"launcher_40mm", &"recoilless"]},
	&"ammo_illum": {"name": "Illumination", "mount": &"ammo", "scale": {"damage": 0.1, "splash_damage": 0.001}, "params": {"ammo": "illum", "round": "illum", "projectile_id": "illum_round"}, "fits": [&"launcher_40mm", &"recoilless"]},
	&"ammo_buck40": {"name": "40 mm Buckshot", "mount": &"ammo", "params": {"ammo": "buck40", "round": "buck40"}, "fits": [&"launcher_40mm"]},
	# Its damage cut is the sv_rocket_jump_damage_scale cvar, so [method attachments] sets it from the rules.
	&"rocketjump": {"name": "Rocketjump", "mount": &"warhead", "params": {"rocketjump": true}},
}

## Who made the models: rows as [method AwSpawnProvider.credits] returns.
const CREDITS: Array[Dictionary] = [
	{"id": "fc-weapons-attachments", "model": "attachments (red_dot, holo, prism_3x, scope_6x, suppressor, compensator, grips, laser, extended_mag, rocketjump)", "author": "FC Weapons (own work, tools/make_attachments.gd)", "licence": "CC0-1.0", "url": "https://github.com/zees-games/fc-weapons/blob/main/tools/make_attachments.gd"},
	{"id": "sketchfab-att-canted_dot", "model": "canted_dot", "author": "417000", "licence": "CC-BY-4.0", "url": "https://sketchfab.com/3d-models/trijicon-rmr-6aaefa669d9d4e65890f6d9f18abf0f3"},
	{"id": "sketchfab-att-holo_mag", "model": "holo_mag", "author": "raimeiyonke", "licence": "CC-BY-4.0", "url": "https://sketchfab.com/3d-models/eotech-g33sts-7dc1bbbd757a495f960e697752841da9"},
	{"id": "sketchfab-att-prism_4x", "model": "prism_4x", "author": "GC_3D_ART", "licence": "CC-BY-4.0", "url": "https://sketchfab.com/3d-models/acog-scope-286f48a9123c4f05be81147c85f8d0d7"},
	{"id": "sketchfab-att-lpvo_1_10", "model": "lpvo_1_10", "author": "max.zolot", "licence": "CC-BY-4.0", "url": "https://sketchfab.com/3d-models/lpvo-orion-scope-13ce4a2d4cc0463eb660f82d771f219e"},
	{"id": "sketchfab-att-scope_7_35", "model": "scope_7_35", "author": "Ebethrone", "licence": "CC-BY-4.0", "url": "https://sketchfab.com/3d-models/night-force-scope-8348839d996f4cf9a7443f92b92d10c8"},
	{"id": "sketchfab-att-thermal", "model": "thermal", "author": "Christoper_Null", "licence": "CC-BY-4.0", "url": "https://sketchfab.com/3d-models/sector-optics-riflescope-g1t3-thermal-imager-0669520d3be74a88a82176cdc00f8172"},
	{"id": "sketchfab-att-gl_m320", "model": "gl_m320", "author": "GoldbergR", "licence": "CC-BY-4.0", "url": "https://sketchfab.com/3d-models/m320-grenade-launcher-low-poly-7516454a891944b3bae3a5be293457b1"},
	{"id": "sketchfab-att-masterkey", "model": "masterkey", "author": "linx_567", "licence": "CC-BY-4.0", "url": "https://sketchfab.com/3d-models/kac-masterkey-efed8b5fa8714f9a88868c1348766a53"},
	{"id": "sketchfab-att-bipod", "model": "bipod", "author": "GoldbergR", "licence": "CC-BY-4.0", "url": "https://sketchfab.com/3d-models/harris-bipod-low-poly-daa7dd1e247e453496974a5d252396f4"},
	{"id": "sketchfab-att-muzzle_brake", "model": "muzzle_brake", "author": "DU1701", "licence": "CC-BY-4.0", "url": "https://sketchfab.com/3d-models/low-poly-muzzle-device-set-07f62ec5ca604446848d1a0238b11f1d"},
	{"id": "sketchfab-att-flash_hider", "model": "flash_hider", "author": "DU1701", "licence": "CC-BY-4.0", "url": "https://sketchfab.com/3d-models/low-poly-muzzle-device-set-07f62ec5ca604446848d1a0238b11f1d"},
	{"id": "sketchfab-att-laser_ir", "model": "laser_ir", "author": "martintruong", "licence": "CC-BY-4.0", "url": "https://sketchfab.com/3d-models/peq-15-10297c09417949e8ac10ea6ededee68b"},
	{"id": "sketchfab-att-flashlight", "model": "flashlight", "author": "mbvisuals1", "licence": "CC-BY-4.0", "url": "https://sketchfab.com/3d-models/surefire-m600df-game-ready-flashlight-c04c7a9b2f8346bd90c3938b0af8024a"},
	{"id": "sketchfab-att-drum_mag", "model": "drum_mag", "author": "notcplkerry", "licence": "CC-BY-4.0", "url": "https://sketchfab.com/3d-models/low-poly-308-drum-magazine-4acf799d7ec04383ae664937224d3537"},
	{"id": "fc-weapons-attachments-2", "model": "breacher, stubby_grip, fast_mag, barrel_heavy, barrel_fluted, barrel_suppressed, grip_stippled, stock_skeleton, stock_precision, stock_none", "author": "FC Weapons (own work, tools/build_sourced_attachments.py)", "licence": "CC0-1.0", "url": "https://github.com/zees-games/fc-weapons/blob/main/tools/build_sourced_attachments.py"},
]


## Every attachment, fresh each call; [param rocket_rules] (the server's `sv_rocket_*`) sets the Rocketjump's damage cut.
static func attachments(rocket_rules: AwRocketRules = null) -> Array[GSWeaponAttachment]:
	var rules := rocket_rules if rocket_rules != null else AwRocketRules.new()
	var out: Array[GSWeaponAttachment] = []
	for id: StringName in ROWS:
		var row: Dictionary = ROWS[id]
		var a: GSWeaponAttachment = Buckshot40.new() if id == &"ammo_buck40" and GSWeaponApi.LEVEL >= REFIT_LEVEL else GSWeaponAttachment.new()
		a.id = id
		a.display_name = str(row["name"])
		a.mount = row["mount"]
		a.item_id = StringName(ITEM_PREFIX + String(id))
		a.model = art_path(id)
		a.add = (row.get("add", {}) as Dictionary).duplicate()
		a.fits_tags.assign(row.get("fits", []))
		a.blocks.assign(row.get("blocks", []))
		a.scale = (row.get("scale", {}) as Dictionary).duplicate()
		a.params_set = (row.get("params", {}) as Dictionary).duplicate()
		if row.has("zoom"):
			a.params_set[GSWeaponAttachment.PARAM_ZOOM] = row["zoom"]
		a.excludes_tags.assign(row.get("excludes", []))
		a.excludes_tags.append(TAG_OWN_PARTS)
		if id == AwRocketJump.ID:
			a.scale = {"damage": rules.jump_damage_scale, "splash_damage": rules.jump_damage_scale}
		out.append(a)
	return out


## The attachments as a catalogue a host validates and applies fittings with; rebuild it when `sv_rocket_*` changes.
static func catalogue(rocket_rules: AwRocketRules = null) -> GSWeaponAttachments:
	var out := GSWeaponAttachments.new()
	for a in attachments(rocket_rules):
		out.add(a)
	return out


## The scene that draws [param id]: its own `<id>.tscn` once there is one, else its `stand_in`'s; empty for
## ammunition, a part that only changes numbers (`art` false) and for an id this pack does not have.
static func art_path(id: StringName) -> String:
	var row: Dictionary = ROWS.get(id, {})
	if row.is_empty() or row["mount"] == &"ammo" or not row.get("art", true):
		return ""
	var own := MODEL_DIR + String(id) + ".tscn"
	return own if ResourceLoader.exists(own) or not row.has("stand_in") else MODEL_DIR + String(row["stand_in"]) + ".tscn"


## [AwAttachmentArt]'s entry for [param id]: `{path, hides, aim, zoom}`, `zooms` for a magnification toggle and, for a laser, `beam` (its emitter's face in the part's space, from tools/make_attachments.gd), empty for an id this pack does not draw.
static func art_of(id: StringName) -> Dictionary:
	var path := art_path(id)
	if path == "":
		return {}
	var row: Dictionary = ROWS[id]
	var out := {"path": path, "hides": row.get("hides", []), "aim": row.get("aim", &""), "zoom": float(row.get("zoom", 0.0))}
	for key: String in ["beam", "zooms", "true_size", "overlap", "whole_barrel"]:
		if row.has(key):
			out[key] = row[key]
	return out


## Gives [param def] the class tags the parts' fit lists read (`shotgun`, `smg`, `lmg`, `sniper`). A weapon declaring
## `sidearm`, `launcher_40mm` or `recoilless` carries those itself.
static func class_tags(def: GSWeaponDef) -> void:
	var b := def.tuning as GSWeaponBallistics
	var id := def.id
	for pair: Array in [[&"shotgun", b != null and b.pellets > 1], [&"smg", id == &"smg"], [&"lmg", id == &"lmg"], [&"sniper", id == &"sniper" or id == &"marksman"]]:
		if pair[1] and not def.tags.has(pair[0]):
			def.tags.append(pair[0])


## Draws the pack's attachments; idempotent.
static func register_art() -> void:
	AwAttachmentArt.add_source(SOURCE, Callable(AwAttachmentPack, &"art_of"))
	AwAttachmentArt.add_models(SOURCE, Callable(AwAttachmentPack, &"model_paths"))


static func model_paths() -> Array[String]:
	var out: Array[String] = []
	for id: StringName in ROWS:
		var path := art_path(id)
		if path != "" and not out.has(path):
			out.append(path)
	return out


## Whether [param fitting] has a suppressing part on, this pack's or another's (its art entry says `suppressed`): the shot's effects then draw the small suppressed flash.
static func hides_flash(fitting: GSWeaponFitting) -> bool:
	if fitting == null:
		return false
	for id: StringName in fitting.ids():
		if String((ROWS.get(id, {}) as Dictionary).get("params", {}).get("muzzle_flash", "")) == "none":
			return true
	return false


static func suppresses(fitting: GSWeaponFitting) -> bool:
	if fitting == null:
		return false
	for part: StringName in fitting.ids():
		if bool((ROWS.get(part, {}) as Dictionary).get("params", {}).get(GSWeaponAttachment.PARAM_SUPPRESSED, false)) or bool(AwAttachmentArt.of(part).get("suppressed", false)):
			return true
	return false


## How loud [param fitting] makes the gun's report, 1 its own: louder with a `loud` part, quieter with a `subsonic` one.
static func report_scale_for(fitting: GSWeaponFitting) -> float:
	var scale := 1.0
	if fitting == null:
		return scale
	for part: StringName in fitting.ids():
		var params: Dictionary = (ROWS.get(part, {}) as Dictionary).get("params", {})
		if bool(params.get("loud", false)):
			scale *= LOUD_SCALE
		if bool(params.get("subsonic", false)):
			scale *= SUBSONIC_SCALE
	return scale


## The sound class a fitted gun fires with: [constant AwWeaponSound.SUPPRESSED] when its def says so, else [param base].
static func sound_class_for(def: GSWeaponDef, base: StringName) -> StringName:
	return AwWeaponSound.SUPPRESSED if def != null and bool(def.params.get(GSWeaponAttachment.PARAM_SUPPRESSED, false)) else base
