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

## id -> {name, mount, scale (def or tuning field -> multiplier), params, excludes, aim, zoom}. `zoom` is the field-of-view
## multiplier at full aim (0.33 is a 3x sight); a sidearm takes no magnified optic.
const ROWS := {
	&"red_dot": {"name": "Red Dot", "mount": &"optic", "aim": &"glass", "zoom": 0.83},
	&"holo": {"name": "Holographic Sight", "mount": &"optic", "aim": &"glass", "zoom": 0.75},
	&"prism_3x": {"name": "3x Prism", "mount": &"optic", "aim": &"glass", "zoom": 0.33, "excludes": [&"sidearm"]},
	&"scope_6x": {"name": "6x Scope", "mount": &"optic", "aim": &"scoped", "zoom": 0.17, "excludes": [&"sidearm"]},
	&"suppressor": {"name": "Suppressor", "mount": &"muzzle", "scale": {"damage": 0.92, "recoil_pitch": 0.9}, "params": {"suppressed": true}},
	&"compensator": {"sway": 0.9, "name": "Compensator", "mount": &"muzzle", "scale": {"recoil_pitch": 0.75, "recoil_yaw": 0.8}},
	&"vertical_grip": {"sway": 0.65, "name": "Vertical Grip", "mount": &"underbarrel", "scale": {"recoil_pitch": 0.8}},
	&"angled_grip": {"sway": 0.75, "name": "Angled Grip", "mount": &"underbarrel", "scale": {"recoil_yaw": 0.7, "spread_moving": 0.85}},
	&"laser": {"sway": 0.85, "name": "Laser Sight", "mount": &"side", "beam": Vector3(0.018, 0.004, -0.0468), "scale": {"spread": 0.8, "spread_moving": 0.85}},
	&"extended_mag": {"sway": 1.1, "name": "Extended Magazine", "mount": &"magazine", "scale": {"magazine": 1.5, "reload_ticks": 1.15}},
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
		a.model = MODEL_DIR + String(id) + ".tscn"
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


## [AwAttachmentArt]'s entry for [param id]: `{path, hides, aim, zoom}` and, for a laser, `beam` (its emitter's face in the part's space, from tools/make_attachments.gd), empty for an id this pack does not draw.
static func art_of(id: StringName) -> Dictionary:
	if not ROWS.has(id):
		return {}
	var row: Dictionary = ROWS[id]
	var out := {"path": MODEL_DIR + String(id) + ".tscn", "hides": [], "aim": row.get("aim", &""), "zoom": float(row.get("zoom", 0.0))}
	if row.has("beam"):
		out["beam"] = row["beam"]
	return out


## Draws the pack's attachments; idempotent.
static func register_art() -> void:
	AwAttachmentArt.add_source(SOURCE, Callable(AwAttachmentPack, &"art_of"))
	AwAttachmentArt.add_models(SOURCE, Callable(AwAttachmentPack, &"model_paths"))


static func model_paths() -> Array[String]:
	var out: Array[String] = []
	for id: StringName in ROWS:
		out.append(MODEL_DIR + String(id) + ".tscn")
	return out


## Whether [param fitting] has a suppressing part on, this pack's or another's (its art entry says `suppressed`): the shot's effects then draw the small suppressed flash.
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
