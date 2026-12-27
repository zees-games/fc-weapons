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

## id -> {name, mount, scale (def or tuning field -> multiplier), add, params, excludes, fits (tags; any), blocks,
## aim, zoom, zooms, sway, stand_in}. `zoom` is the field-of-view multiplier at full aim (0.33 is a 3x sight), `zooms`
## the steps a magnification toggle cycles; a sidearm takes no magnified optic. `stand_in` is the part drawn until
## `<id>.tscn` exists. Mount `ammo` is an ammunition type: numbers and params only, nothing drawn; none fitted is
## ball, 00 buck or HE. Compatibility is by the weapon's class tags ([method class_tags]).
const ROWS := {
	&"red_dot": {"name": "Red Dot", "mount": &"optic", "aim": &"glass", "zoom": 0.83},
	&"holo": {"name": "Holographic Sight", "mount": &"optic", "aim": &"glass", "zoom": 0.75},
	&"holo_mag": {"name": "Holo + Magnifier", "mount": &"optic", "aim": &"glass", "zoom": 0.75, "zooms": [0.75, 0.33], "excludes": [&"sidearm"], "stand_in": &"holo", "scale": {"deploy_ticks": 1.1}},
	&"prism_3x": {"name": "3x Prism", "mount": &"optic", "aim": &"glass", "zoom": 0.33, "excludes": [&"sidearm"]},
	&"prism_4x": {"name": "4x Prism", "mount": &"optic", "aim": &"glass", "zoom": 0.25, "excludes": [&"sidearm"], "stand_in": &"prism_3x"},
	&"lpvo_1_10": {"name": "1-10x LPVO", "mount": &"optic", "aim": &"scoped", "zoom": 0.83, "zooms": [0.83, 0.25, 0.1], "excludes": [&"sidearm"], "stand_in": &"scope_6x"},
	&"scope_6x": {"name": "6x Scope", "mount": &"optic", "aim": &"scoped", "zoom": 0.17, "excludes": [&"sidearm"]},
	&"scope_7_35": {"name": "7-35x Scope", "mount": &"optic", "aim": &"scoped", "zoom": 0.14, "zooms": [0.14, 0.06, 0.03], "excludes": [&"sidearm"], "stand_in": &"scope_6x"},
	&"thermal": {"name": "Thermal Sight", "mount": &"optic", "aim": &"scoped", "zoom": 0.33, "excludes": [&"sidearm"], "stand_in": &"scope_6x", "params": {"thermal": true}, "scale": {"deploy_ticks": 1.15}},
	&"canted_dot": {"name": "Canted Dot", "mount": &"canted", "aim": &"glass", "zoom": 0.83, "excludes": [&"sidearm"], "stand_in": &"red_dot", "params": {"canted": true}},
	&"suppressor": {"name": "Suppressor", "mount": &"muzzle", "scale": {"damage": 0.92, "recoil_pitch": 0.9, "muzzle_velocity": 0.97}, "params": {"suppressed": true}},
	&"compensator": {"sway": 0.9, "name": "Compensator", "mount": &"muzzle", "scale": {"recoil_pitch": 0.75, "recoil_yaw": 0.8}},
	&"muzzle_brake": {"name": "Muzzle Brake", "mount": &"muzzle", "scale": {"recoil_pitch": 0.65, "recoil_yaw": 0.9}, "params": {"loud": true}, "excludes": [&"shotgun"], "stand_in": &"compensator"},
	&"flash_hider": {"name": "Flash Hider", "mount": &"muzzle", "scale": {"recoil_pitch": 0.95}, "params": {"muzzle_flash": "none"}, "excludes": [&"shotgun"], "stand_in": &"compensator"},
	&"breacher": {"name": "Breacher", "mount": &"muzzle", "params": {"breacher": true}, "fits": [&"shotgun"], "stand_in": &"compensator"},
	&"barrel_short": {"name": "Short Barrel", "mount": &"barrel", "sway": 1.1, "scale": {"deploy_ticks": 0.85, "weight": 0.95, "recoil_pitch": 1.12, "falloff_start": 0.8, "muzzle_velocity": 0.9}, "excludes": [&"sidearm", &"shotgun"], "stand_in": &"compensator"},
	&"barrel_heavy": {"name": "Heavy Barrel", "mount": &"barrel", "sway": 0.85, "scale": {"deploy_ticks": 1.15, "weight": 1.08, "falloff_start": 1.2, "muzzle_velocity": 1.1}, "excludes": [&"sidearm", &"shotgun"], "stand_in": &"compensator"},
	# Integrally suppressed and locked to subsonic, so it takes the muzzle and the ammunition with it.
	&"barrel_suppressed": {"name": "Integral Suppressor", "mount": &"barrel", "blocks": [&"muzzle", &"ammo"], "scale": {"damage": 0.85, "recoil_pitch": 0.85, "muzzle_velocity": 0.4, "falloff_start": 0.7}, "add": {"tracer_interval": -1000}, "params": {"suppressed": true, "subsonic": true}, "excludes": [&"sidearm", &"shotgun"], "stand_in": &"suppressor"},
	&"barrel_fluted": {"name": "Fluted Barrel", "mount": &"barrel", "sway": 0.92, "scale": {"falloff_start": 1.08, "muzzle_velocity": 1.04, "weight": 0.98}, "excludes": [&"sidearm", &"shotgun"], "stand_in": &"compensator"},
	&"vertical_grip": {"sway": 0.65, "name": "Vertical Grip", "mount": &"underbarrel", "scale": {"recoil_pitch": 0.8}},
	&"angled_grip": {"sway": 0.75, "name": "Angled Grip", "mount": &"underbarrel", "scale": {"recoil_yaw": 0.7, "spread_moving": 0.85}},
	&"stubby_grip": {"sway": 0.85, "name": "Stubby Grip", "mount": &"underbarrel", "scale": {"deploy_ticks": 0.85, "spread_moving": 0.75}, "stand_in": &"vertical_grip"},
	&"bipod": {"name": "Bipod", "mount": &"underbarrel", "scale": {"weight": 1.06, "recoil_braced": 0.55}, "params": {"bipod": true}, "excludes": [&"sidearm", &"smg"], "stand_in": &"vertical_grip"},
	&"gl_m320": {"name": "M320 Launcher", "mount": &"underbarrel", "scale": {"weight": 1.15, "deploy_ticks": 1.1}, "params": {"alt_fire": "gl_m320"}, "excludes": [&"sidearm", &"smg", &"shotgun", &"lmg", &"sniper"], "stand_in": &"vertical_grip"},
	&"masterkey": {"name": "Masterkey Shotgun", "mount": &"underbarrel", "scale": {"weight": 1.12, "deploy_ticks": 1.1}, "params": {"alt_fire": "masterkey"}, "excludes": [&"sidearm", &"smg", &"shotgun", &"lmg", &"sniper"], "stand_in": &"vertical_grip"},
	&"laser": {"sway": 0.85, "name": "Laser Sight", "mount": &"side", "beam": Vector3(0.018, 0.004, -0.0468), "scale": {"spread": 0.8, "spread_moving": 0.85}},
	# No beam: it shows only through night vision, which this game does not have.
	&"laser_ir": {"sway": 0.9, "name": "IR Laser", "mount": &"side", "scale": {"spread": 0.85, "spread_moving": 0.9}, "params": {"laser_ir": true}, "stand_in": &"laser"},
	&"flashlight": {"name": "Flashlight", "mount": &"side", "params": {"flashlight": true}, "stand_in": &"laser"},
	&"extended_mag": {"sway": 1.1, "name": "Extended Magazine", "mount": &"magazine", "scale": {"magazine": 1.5, "reload_ticks": 1.15}},
	&"drum_mag": {"sway": 1.2, "name": "Drum Magazine", "mount": &"magazine", "scale": {"magazine": 2.4, "reload_ticks": 1.45, "weight": 1.12}, "excludes": [&"sidearm", &"sniper"], "stand_in": &"extended_mag"},
	&"fast_mag": {"name": "Fast Magazine", "mount": &"magazine", "scale": {"reload_ticks": 0.75}, "stand_in": &"extended_mag"},
	&"stock_skeleton": {"name": "Skeleton Stock", "mount": &"stock", "sway": 1.12, "scale": {"weight": 0.92, "deploy_ticks": 0.85, "recoil_pitch": 1.1}, "excludes": [&"sidearm"], "stand_in": &"angled_grip"},
	&"stock_precision": {"name": "Precision Stock", "mount": &"stock", "sway": 0.7, "scale": {"weight": 1.1, "deploy_ticks": 1.15, "recoil_pitch": 0.85}, "excludes": [&"sidearm"], "stand_in": &"angled_grip"},
	&"stock_none": {"name": "No Stock", "mount": &"stock", "sway": 1.3, "scale": {"weight": 0.85, "deploy_ticks": 0.75, "recoil_pitch": 1.4, "recoil_yaw": 1.3, "spread_moving": 0.8}, "excludes": [&"sidearm"], "stand_in": &"angled_grip"},
	&"grip_stippled": {"name": "Stippled Grip", "mount": &"grip", "scale": {"deploy_ticks": 0.88, "recoil_yaw": 0.88}, "stand_in": &"angled_grip"},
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
]


## Every attachment, fresh each call; [param rocket_rules] (the server's `sv_rocket_*`) sets the Rocketjump's damage cut.
static func attachments(rocket_rules: AwRocketRules = null) -> Array[GSWeaponAttachment]:
	var rules := rocket_rules if rocket_rules != null else AwRocketRules.new()
	var out: Array[GSWeaponAttachment] = []
	for id: StringName in ROWS:
		var row: Dictionary = ROWS[id]
		var a := GSWeaponAttachment.new()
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
## ammunition and for an id this pack does not have.
static func art_path(id: StringName) -> String:
	var row: Dictionary = ROWS.get(id, {})
	if row.is_empty() or row["mount"] == &"ammo":
		return ""
	var own := MODEL_DIR + String(id) + ".tscn"
	return own if ResourceLoader.exists(own) or not row.has("stand_in") else MODEL_DIR + String(row["stand_in"]) + ".tscn"


## [AwAttachmentArt]'s entry for [param id]: `{path, hides, aim, zoom}`, `zooms` for a magnification toggle and, for a laser, `beam` (its emitter's face in the part's space, from tools/make_attachments.gd), empty for an id this pack does not draw.
static func art_of(id: StringName) -> Dictionary:
	var path := art_path(id)
	if path == "":
		return {}
	var row: Dictionary = ROWS[id]
	var out := {"path": path, "hides": [], "aim": row.get("aim", &""), "zoom": float(row.get("zoom", 0.0))}
	for key: String in ["beam", "zooms"]:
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


## The sound class a fitted gun fires with: [constant AwWeaponSound.SUPPRESSED] when its def says so, else [param base].
static func sound_class_for(def: GSWeaponDef, base: StringName) -> StringName:
	return AwWeaponSound.SUPPRESSED if def != null and bool(def.params.get(GSWeaponAttachment.PARAM_SUPPRESSED, false)) else base
