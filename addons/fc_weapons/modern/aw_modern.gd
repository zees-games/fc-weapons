extends RefCounted

## The modern weapons: the per-class rows in this folder, built into defs. Loaded by preload (no class_name, so a
## content pack can mount it). Each row borrows its `stand` gun's model, art and sounds until it has its own.

const FILES: Array[GDScript] = [
	preload("aw_modern_rifles.gd"), preload("aw_modern_battle.gd"), preload("aw_modern_smgs.gd"),
	preload("aw_modern_mgs.gd"), preload("aw_modern_snipers.gd"), preload("aw_modern_shotguns.gd"),
	preload("aw_modern_pistols.gd"), preload("aw_modern_launchers.gd"),
]

## Mounts a gun takes with no socket on the model: they change figures, not what is drawn.
const BARE_MOUNTS: Array[StringName] = [&"canted", &"barrel", &"stock", &"grip", &"ammo", &"warhead"]

## Handling by kind: spread [still, moving, airborne, crouched], bloom [per shot, most, recovery per second],
## deploy and holster seconds, range in metres, tags, reload class.
const KINDS: Dictionary[StringName, Dictionary] = {
	&"rifle": {"spread": [0.45, 2.1, 4.6, 0.5], "bloom": [0.27, 4.4, 8.8], "deploy": 0.32, "holster": 0.24, "range": 180.0, "tags": [&"primary"]},
	&"battle": {"spread": [0.28, 2.7, 5.0, 0.4], "bloom": [0.6, 4.4, 7.0], "deploy": 0.38, "holster": 0.28, "range": 220.0, "tags": [&"primary"]},
	&"dmr": {"spread": [0.1, 4.0, 7.0, 0.25], "bloom": [1.0, 5.0, 6.0], "deploy": 0.45, "holster": 0.3, "range": 400.0, "tags": [&"primary", &"scoped"]},
	&"smg": {"spread": [0.7, 2.3, 5.0, 0.6], "bloom": [0.25, 4.5, 9.0], "deploy": 0.26, "holster": 0.2, "range": 80.0, "tags": [&"primary", &"smg"], "reload_class": "smg"},
	&"lmg": {"spread": [0.9, 3.8, 6.5, 0.6], "bloom": [0.18, 3.6, 6.0], "deploy": 0.7, "holster": 0.5, "range": 200.0, "tags": [&"primary", &"lmg"], "reload_class": "heavy"},
	&"sniper": {"spread": [0.0, 8.0, 14.0, 0.0], "bloom": [0.0, 0.0, -1.0], "deploy": 0.7, "holster": 0.5, "range": 1000.0, "tags": [&"heavy", &"scoped", &"sniper"], "reload_class": "bolt"},
	&"shotgun": {"spread": [4.2, 0.5, 4.2, 4.2], "bloom": [0.0, 0.0, -1.0], "deploy": 0.38, "holster": 0.28, "range": 26.0, "tags": [&"primary", &"shotgun"]},
	&"pistol": {"spread": [0.35, 1.5, 4.0, 0.5], "bloom": [0.3, 2.6, -1.0], "deploy": 0.22, "holster": 0.16, "range": 120.0, "tags": [&"sidearm"]},
}

static var _rows: Dictionary[StringName, Dictionary] = {}


## Every modern id to its row (with its file's `kind` where the row names none), in roster order.
static func rows() -> Dictionary[StringName, Dictionary]:
	if _rows.is_empty():
		for file in FILES:
			var guns: Dictionary = file.get_script_constant_map()["GUNS"]
			var kind: StringName = file.get_script_constant_map()["KIND"]
			for id: StringName in guns:
				var row: Dictionary = (guns[id] as Dictionary).duplicate()
				row.get_or_add("kind", kind)
				_rows[id] = row
	return _rows


static func ids() -> Array[StringName]:
	return rows().keys()


static func has(id: StringName) -> bool:
	return rows().has(id)


## The gun whose art and sounds [param id] borrows; a host's prefix stripped. Any other id comes back unchanged.
static func resolve(id: StringName) -> StringName:
	if rows().has(id):
		return rows()[id]["stand"]
	var text := String(id)
	var at := text.find("_")
	while at >= 0:
		var rest := StringName(text.substr(at + 1))
		if rows().has(rest):
			return rows()[rest]["stand"]
		at = text.find("_", at + 1)
	return id


## [param table] (an id -> row table holding every stand-in) with a copy of the stand-in's row for each modern id.
static func with_stand_ins(table: Dictionary) -> Dictionary:
	var out := table.duplicate()
	for id: StringName in rows():
		if table.has(id):
			continue  # The gun has its own art row: it wins over the stand's.
		var row: Dictionary = rows()[id]
		var art: Dictionary = table[row["stand"]]
		# A self-loading gun on a hand-worked stand-in must not work a bolt or pump after each shot.
		var style := String(art.get("cycle_style", ""))
		var by_hand := row.get("cycles", true) as bool
		if style == "bolt":
			by_hand = row["kind"] == &"sniper" and row.get("bolt", true)
		if not style.is_empty() and not by_hand:
			art = art.duplicate()
			for key: String in ["cycle_style", "cycle_time", "cycle_at", "bolt_lift", "bolt_hand_turn"]:
				art.erase(key)
		out[id] = art
	return out


static func ammo_pools() -> Array[StringName]:
	var out: Array[StringName] = []
	for id: StringName in rows():
		var pool: StringName = rows()[id]["ammo"]
		if pool != AwWeaponPack.AMMO_SHELL and not out.has(pool):
			out.append(pool)
	return out


## The mounts [param id] allows that its model has a socket for, or that need none.
static func mounts(id: StringName, model_mounts: Array[StringName]) -> Array[StringName]:
	var out: Array[StringName] = []
	for mount: StringName in rows()[id]["mounts"]:
		if BARE_MOUNTS.has(mount) or model_mounts.has(mount):
			out.append(mount)
	return out


static func build(t: Dictionary, id: StringName) -> GSWeaponDef:
	var row: Dictionary = rows()[id]
	var kind: StringName = row["kind"]
	var interval := AwWeaponPack.rpm_ticks(float(row["rpm"]))
	var def: GSWeaponDef
	if kind == &"launcher":
		def = _launcher(t, id, row, interval)
	elif kind == &"mine":
		def = _mine(t, id, row)
	else:
		def = _bullet_gun(t, id, row, interval)
	def.ammo_type = row["ammo"]
	def.weight = float(row["kg"])
	# The stand-in's kick, so a single-shot gun moves like the model that draws it.
	if def.params.has(&"view_kick_pitch"):
		def.params.merge(AwWeaponPack.VIEW_FEEL.get(row["stand"], {}), true)
		def.params.merge(AwWeaponPack.VIEW_FEEL.get(id, {}), true)  # a gun's own row over its stand's
	# A long gun drawn by a sidearm's model climbs like a long gun.
	if row["fire"] == &"auto" and kind != &"pistol" and def.params.has(&"view_kick_max"):
		def.params[&"view_kick_max"] = minf(float(def.params[&"view_kick_max"]), AwWeaponPack.AUTO_KICK_MAX)
	return def


static func _bullet_gun(t: Dictionary, id: StringName, row: Dictionary, interval: int) -> GSWeaponDef:
	var kind: StringName = row["kind"]
	var how: Dictionary = KINDS[kind]
	var auto: bool = row["fire"] == &"auto"
	var tags: Array = (how["tags"] as Array).duplicate()
	if auto:
		tags.append(&"automatic")
	var slot := AwWeaponPack.SLOT_PRIMARY
	if kind == &"pistol":
		slot = AwWeaponPack.SLOT_SIDEARM
	elif kind == &"sniper":
		slot = AwWeaponIds.big_gun_slot()
	var fire := GSWeaponDef.Fire.AUTO if auto else GSWeaponDef.Fire.SEMI
	var def := AwWeaponPack._gun(id, row["name"], slot, fire, interval, tags, row["ammo"], int(row["mag"]), int(row["reserve"]), float(row["reload"]))
	if row.has("burst"):
		def.fire_modes = GSWeaponDef.selector_modes(fire, true)
		def.burst_count = int(row["burst"])
		def.burst_interval_ticks = interval
	def.deploy_ticks = AwWeaponPack.sec_ticks(float(how["deploy"]))
	def.holster_ticks = AwWeaponPack.sec_ticks(float(how["holster"]))
	var reload_class: String = row.get("reload_class", how.get("reload_class", ""))
	if row["stand"] == &"revolver":
		reload_class = "revolver"
		def.params["muzzle_flash"] = "small"
	if row.get("tube", false):
		reload_class = "tube"
		def.reload_per_round = true
		def.reload_start_ticks = AwWeaponPack.sec_ticks(0.3)
	if not reload_class.is_empty():
		AwWeaponPack._art(def, reload_class)
	if kind == &"sniper" and row.get("bolt", true):
		def.params[AwWeaponPack.BOLT_ACTION] = true
	var b := AwWeaponPack._ballistics(t, float(row["damage"]))
	if kind == &"shotgun":
		b.pellets = 9
		b.fixed_pattern = true
		def.params[AwWeaponPack.DEATH_POWER] = 0.6
	var spread: Array = how["spread"]
	AwWeaponPack._spread(b, spread[0], spread[1], spread[2], spread[3])
	var bloom: Array = how["bloom"]
	if bloom[0] > 0.0:
		AwWeaponPack._bloom(b, bloom[0], bloom[1], bloom[2])
	AwWeaponPack._recoil(b, row["recoil"][0], row["recoil"][1])
	b.max_range = float(row.get("range", how["range"]))
	def.tuning = b
	if kind == &"sniper":
		def.params[AwWeaponPack.DEATH_REACTION] = &"power_launch"
		def.params[AwWeaponPack.DEATH_POWER] = 1.0
	return def


## The rocket shape. No lock-on or top attack yet: the Javelin and the Stinger fly straight.
static func _launcher(t: Dictionary, id: StringName, row: Dictionary, interval: int) -> GSWeaponDef:
	var def := AwWeaponPack._rocket(t, id, row["name"], interval, int(row["mag"]), int(row["reserve"]), float(row["reload"]))
	def.tags.append_array(row.get("tags", []))
	if row.has("reload_class"):
		AwWeaponPack._art(def, row["reload_class"])
	else:
		def.params[&"rocket_tube"] = "single"
	var b := def.tuning as GSWeaponBallistics
	b.damage = float(row["damage"])
	b.speed = float(row["speed"])
	b.min_speed = b.speed
	b.gravity_scale = float(row.get("gravity", b.gravity_scale))
	b.splash_radius = float(row.get("splash", b.splash_radius))
	b.splash_damage = float(row.get("splash_damage", b.splash_damage))
	AwWeaponPack._recoil(b, row["recoil"][0], row["recoil"][1])
	return def


## Seconds a set mine lies before it goes off by itself.
const MINE_LIES_SECONDS := 86400.0

## Set down short, where it lies until a game trips or clears it: the arc and the trip are the game's.
static func _mine(t: Dictionary, id: StringName, row: Dictionary) -> GSWeaponDef:
	var def := AwWeaponPack._thrown(t, id, row["name"], 3.0)
	def.reserve = int(row["reserve"])
	var b := def.tuning as GSWeaponBallistics
	b.speed = 3.0
	b.min_speed = 3.0
	b.life_ticks = AwWeaponPack.sec_ticks(MINE_LIES_SECONDS)
	def.params[&"fuse_ticks"] = b.life_ticks
	b.gravity_scale = 1.0
	b.splash_radius = float(row["splash"])
	b.splash_damage = float(row["splash_damage"])
	def.params[&"sticks"] = true
	def.params[&"kind"] = &"frag"
	return def
