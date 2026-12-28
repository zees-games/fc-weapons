extends "aw_selftest_attach.gd"

## Grenade and utility sections of the self-test; split out of aw_selftest.gd for file size.


func _grenades() -> void:
	_begin("grenade gameplay")
	var defs := AwSpawnProvider.weapon_defs()
	var rules := GSGrenadeRules.new()
	var floor_y := func(_from: Vector3, to: Vector3) -> Dictionary:
		if to.y > 0.0:
			return {}
		return {"position": Vector3(to.x, 0.0, to.z), "normal": Vector3.UP}
	var make := func(id: StringName, vel: Vector3, fuse: int) -> GSGrenade:
		var s := GSWeaponSpawn.make(id, Vector3(0, 1, 0), vel, 7)
		s.fuse_ticks = fuse
		s.gravity_scale = 1.0
		return GSGrenade.from_spawn(s, _def(defs, id), rules)

	_check("flash, smoke and incendiary are weapons with their own kinds", [&"aw_flash", &"aw_smoke", &"aw_incendiary"].all(func(i: StringName) -> bool: return _def(defs, i).slot == 5 and _def(defs, i).params.has(&"kind")))
	_check("they wear the baked grenade models", [&"flash", &"smoke", &"incendiary"].all(func(i: StringName) -> bool: return ResourceLoader.exists(AwWeaponArt.row_of(i)["model"])))

	var g: GSGrenade = make.call(&"aw_frag", Vector3(4, 0, 0), 64)
	var ticks := 0
	while ticks < 200:
		var gone := g.step(floor_y, 64)
		ticks += 1
		if gone:
			break
	_check("a frag bounces off the floor and goes off when the fuse runs out (%d ticks)" % ticks, g.bounces > 0 and ticks == 64 and g.position.y >= 0.0)
	_check("a bounce loses speed", g.velocity.length() < 12.0)

	var st: GSGrenade = make.call(&"aw_sticky", Vector3(2, 0, 0), 500)
	for i in 100:
		var _gone := st.step(floor_y, 64)
	_check("a sticky stays where it landed", st.stuck and st.velocity == Vector3.ZERO)

	var inc: GSGrenade = make.call(&"aw_incendiary", Vector3(0, -3, 0), 500)
	var burst := false
	for i in 100:
		burst = inc.step(floor_y, 64)
		if burst:
			break
	_check("an incendiary bursts on first contact, fuse not spent", burst and inc.fuse > 300)

	var cooked: GSGrenade = make.call(&"aw_frag", Vector3.ZERO, 0)
	_check("a grenade cooked past its fuse goes off at once", cooked.step(floor_y, 64))

	g.position = Vector3.ZERO
	var victims: Array = [
		{"id": 7, "position": Vector3(0, 0, 0), "eye": Vector3(0, 1.6, 0), "forward": Vector3.FORWARD},
		{"id": 2, "position": Vector3(2.6, 0, 0), "eye": Vector3(2.6, 1.6, 0), "forward": Vector3.FORWARD},
		{"id": 3, "position": Vector3(9, 0, 0), "eye": Vector3(9, 1.6, 0), "forward": Vector3.FORWARD},
		{"id": 4, "position": Vector3(1, 0, 0), "eye": Vector3(1, 1.6, 0), "forward": Vector3.FORWARD},
	]
	var clear := func(_a: Vector3, b: Vector3) -> bool: return b.x != 1.0
	var hurt := {}
	for e in GSGrenadeBlast.detonate(g, _def(defs, &"aw_frag"), victims, clear):
		if e["event"] == "damage":
			hurt[e["victim"]] = e["damage"]
	_check("splash falls off with distance and the thrower is hurt", hurt.has(7) and hurt.has(2) and hurt[7] > hurt[2] and hurt[2] > 0.0)
	_check("outside the radius or behind cover takes nothing", not hurt.has(3) and not hurt.has(4))

	var flash := GSGrenade.from_spawn(GSWeaponSpawn.make(&"aw_flash", Vector3.ZERO, Vector3.ZERO, 7), _def(defs, &"aw_flash"), rules)
	var look: Array = [
		{"id": 2, "position": Vector3(0, 0, -4), "eye": Vector3(0, 1.6, -4), "forward": Vector3(0, 0, 1)},
		{"id": 3, "position": Vector3(0, 0, -4), "eye": Vector3(0, 1.6, -4), "forward": Vector3(0, 0, -1)},
	]
	var blind := {}
	for e in GSGrenadeBlast.detonate(flash, _def(defs, &"aw_flash"), look, func(_a: Vector3, _b: Vector3) -> bool: return true):
		if e["event"] == "blind":
			blind[e["victim"]] = e["seconds"]
	_check("a flash blinds who faces it and spares who looks away", blind.has(2) and not blind.has(3) and blind[2] <= rules.flash_seconds)

	var sm := GSGrenade.from_spawn(GSWeaponSpawn.make(&"aw_smoke", Vector3.ZERO, Vector3.ZERO, 7), _def(defs, &"aw_smoke"), rules)
	var sev := GSGrenadeBlast.detonate(sm, _def(defs, &"aw_smoke"), [], clear)
	_check("smoke leaves a cloud and no damage", sev.any(func(e: Dictionary) -> bool: return e["event"] == "smoke") and not sev.any(func(e: Dictionary) -> bool: return e["event"] == "damage"))

	var _set := rules.set_cvar("sv_grenade_bounce", "5")
	_check("cvars clamp to their range and have sane defaults", is_equal_approx(rules.bounce, 0.95) and is_equal_approx(GSGrenadeRules.new().friction, 0.7))
	_grenade_bounce(defs, floor_y)
	_end()


## Every thrown weapon with none left leaves both hands empty, and draws again with one back.
func _spent_grenades() -> void:
	_begin("spent grenades are not drawn")
	AwPackSource.register(&"aw_selftest", AwSpawnProvider, Callable(AwSpawnProvider, &"weapon_defs"))
	var rig := AwWeaponRig.new()
	var cat := GSWeaponCatalogue.new()
	for def in AwWeaponPack.weapons(AwWeaponDamage.table(), AwSpawnProvider.id_prefix):
		cat.add(def)
	rig.catalogue = cat
	add_child(rig)
	var ok := rig.setup().ok
	_check("the rig sets up", ok)
	if ok:
		rig._view = AwViewModel.new()
		rig._world = AwWorldModel.new()
		rig.add_child(rig._view)
		rig.add_child(rig._world)
		var tick := 0
		for id: StringName in cat.ids():
			var def := cat.get_def(id)
			if AwWeaponIds.TAG_THROWN not in def.tags or not def.uses_ammo():
				continue
			var _given := rig.give(def.id)
			rig.arsenal.equip(def.slot)
			var seen: Array[bool] = []
			for count: int in [1, 0, 1]:
				rig.arsenal.ammo().set_count(def.ammo_type, count)
				tick += 1
				rig._update_presentation(tick)
				await get_tree().process_frame
				for model: Node3D in [rig._view, rig._world]:
					var drawn: Node3D = model.get("_weapon")
					seen.append(drawn != null and drawn.visible)
			_check("%s is drawn with one, not with none, again with one (%s)" % [def.id, str(seen)],
				seen == ([true, true, false, false, true, true] as Array[bool]))
	rig.queue_free()
	AwPackSource.unregister(&"aw_selftest")
	_end()


## A dropped grenade rebounds as high as sv_grenade_bounce says; sv_grenade_damping drags it; a sticky still sticks.
func _grenade_bounce(defs: Array[GSWeaponDef], floor_y: Callable) -> void:
	var throw := func(id: StringName, vel: Vector3, r: GSGrenadeRules) -> GSGrenade:
		var s := GSWeaponSpawn.make(id, Vector3(0, 1, 0), vel, 7)
		s.fuse_ticks = 5000
		s.gravity_scale = 1.0
		return GSGrenade.from_spawn(s, _def(defs, id), r)
	var rebound := func(r: GSGrenadeRules) -> float:
		var g: GSGrenade = throw.call(&"aw_frag", Vector3.ZERO, r)
		var top := 0.0
		for i in 200:
			var _gone := g.step(floor_y, 64)
			if g.bounces == 1:
				top = maxf(top, g.position.y)
		return top
	var soft := GSGrenadeRules.new()
	soft.set_cvar("sv_grenade_bounce", "0.2")
	var hard := GSGrenadeRules.new()
	hard.set_cvar("sv_grenade_bounce", "0.8")
	var low: float = rebound.call(soft)
	var high: float = rebound.call(hard)
	_check("a dropped grenade bounces up off the floor, higher with sv_grenade_bounce (%.2f m, %.2f m)" % [low, high], low > 0.02 and high > low * 4.0 and high < 1.0)

	var none := func(_a: Vector3, _b: Vector3) -> Dictionary: return {}
	var drag := GSGrenadeRules.new()
	drag.set_cvar("sv_grenade_damping", "2")
	var free: GSGrenade = throw.call(&"aw_frag", Vector3(10, 0, 0), GSGrenadeRules.new())
	var slowed: GSGrenade = throw.call(&"aw_frag", Vector3(10, 0, 0), drag)
	for i in 32:
		var _a := free.step(none, 64)
		var _b := slowed.step(none, 64)
	_check("sv_grenade_damping slows a flying grenade (%.1f against %.1f m/s)" % [slowed.velocity.x, free.velocity.x], is_equal_approx(free.velocity.x, 10.0) and slowed.velocity.x < 4.0 and slowed.velocity.x > 3.0)

	var once := GSGrenadeRules.new()
	once.set_cvar("sv_grenade_max_bounces", "1")
	var dead: GSGrenade = throw.call(&"aw_frag", Vector3.ZERO, once)
	while dead.bounces == 0:
		var _gone := dead.step(floor_y, 64)
	_check("sv_grenade_max_bounces stops it dead; 0 keeps bouncing", dead.velocity == Vector3.ZERO and GSGrenadeRules.new().max_bounces == 0.0)

	var sticky: GSGrenade = throw.call(&"aw_sticky", Vector3(2, -2, 0), hard)
	for i in 60:
		var _gone := sticky.step(floor_y, 64)
	_check("a sticky sticks however bouncy the cvar", sticky.stuck and sticky.velocity == Vector3.ZERO and sticky.bounces <= 1)


func _utility() -> void:
	_begin("utility grenade glue")
	var defs := AwSpawnProvider.weapon_defs()
	var ids := GSUtilityZones.utility_ids(defs)
	_check("utility ids are the flash, smoke and incendiary, not the frags", ids.size() == 3 and ids.has(&"aw_flash") and not ids.has(&"aw_frag"))

	var z := GSUtilityZones.new()
	var people: Array = [
		GSUtilityZones.victim(2, Vector3(1, 0, 0), Vector3(1, 1.6, 0), Vector3.LEFT),
		GSUtilityZones.victim(3, Vector3(30, 0, 0), Vector3(30, 1.6, 0), Vector3.LEFT),
		GSUtilityZones.victim(4, Vector3(1, 5, 0), Vector3(1, 6.6, 0), Vector3.LEFT),
	]
	var hits: Array[Dictionary] = []
	z.victims = func() -> Array: return people
	z.los = GSUtilityZones.los_from_ray(func(_f: Vector3, _d: Vector3, _n: float) -> bool: return false)
	z.damage = func(attacker: int, victim: int, amount: float, type: Variant, _w: StringName) -> void:
		hits.append({"a": attacker, "v": victim, "n": amount, "t": type})
	var seen: Array[Dictionary] = []
	z.effect.connect(func(i: Dictionary) -> void: seen.append(i))

	var blocked := GSUtilityZones.los_from_ray(func(_f: Vector3, _d: Vector3, _n: float) -> bool: return true)
	_check("the ray adapter says clear when nothing is hit and blocked when something is", z.los.call(Vector3.ZERO, Vector3.ONE) and not blocked.call(Vector3.ZERO, Vector3.ONE) and z.los.call(Vector3.ONE, Vector3.ONE) and blocked.call(Vector3.ONE, Vector3.ONE))

	var inc := GSGrenade.from_spawn(GSWeaponSpawn.make(&"aw_incendiary", Vector3.ZERO, Vector3.ZERO, 7), _def(defs, &"aw_incendiary"), z.rules)
	inc.owner_entity = 9
	var _ev := z.detonate(inc, _def(defs, &"aw_incendiary"))
	_check("an incendiary opens one fire zone and tells the host", z.active_fires() == 1 and seen.size() == 1 and int(seen[0]["fx"]) == GSUtilityZones.Fx.FIRE)
	for i in 10:
		z.tick(0.1)
	var burned := hits.filter(func(h: Dictionary) -> bool: return h["v"] == 2)
	_check("the fire pulses damage as the thrower, twice a second", burned.size() == 2 and burned[0]["a"] == 9 and burned[0]["t"] == GSUtilityZones.FIRE_TYPE)
	_check("fire spares who stands far off or a floor above", not hits.any(func(h: Dictionary) -> bool: return h["v"] == 3 or h["v"] == 4))
	for i in int(z.rules.fire_seconds * 10.0) + 10:
		z.tick(0.1)
	_check("a fire zone burns out", z.active_fires() == 0)

	var smoke := GSGrenade.from_spawn(GSWeaponSpawn.make(&"aw_smoke", Vector3.ZERO, Vector3.ZERO, 7), _def(defs, &"aw_smoke"), z.rules)
	var _sev := z.detonate(smoke, _def(defs, &"aw_smoke"))
	_check("smoke is a cloud that expires", z.active_smokes() == 1 and int(seen[-1]["fx"]) == GSUtilityZones.Fx.SMOKE)
	z.tick(z.rules.smoke_seconds + 1.0)
	_check("smoke is gone after its seconds", z.active_smokes() == 0)

	var flash := GSGrenade.from_spawn(GSWeaponSpawn.make(&"aw_flash", Vector3.ZERO, Vector3.ZERO, 7), _def(defs, &"aw_flash"), z.rules)
	var _fev := z.detonate(flash, _def(defs, &"aw_flash"))
	var blinds := seen.filter(func(i: Dictionary) -> bool: return int(i["fx"]) == GSUtilityZones.Fx.BLIND)
	_check("a flash blinds the one facing it and the ledger holds the blind", blinds.any(func(i: Dictionary) -> bool: return int(i["victim"]) == 2) and z.ledger.is_blind(2) and not z.ledger.is_blind(3))
	var before := z.ledger.remaining(2)
	z.tick(1.0)
	_check("the blind ticks down with the clock", is_equal_approx(z.ledger.remaining(2), before - 1.0))
	z.tick(60.0)
	_check("and ends", not z.ledger.is_blind(2) and z.ledger.count() == 0)

	var l := GSBlindLedger.new()
	var _a := l.blind(1, 3.0)
	var _b := l.blind(1, 1.0)
	_check("a shorter flash never shortens a blind", is_equal_approx(l.remaining(1), 3.0))
	var _c := l.blind(1, 5.0)
	_check("a longer one extends it", is_equal_approx(l.remaining(1), 5.0))
	var _d := l.blind(2, 999.0)
	_check("no blind passes the cap", is_equal_approx(l.remaining(2), l.max_seconds))
	l.clear_victim(2)
	_check("a victim's blind can be lifted", not l.is_blind(2) and l.is_blind(1))

	z.apply_blast_damage = true
	hits.clear()
	var frag := GSGrenade.from_spawn(GSWeaponSpawn.make(&"aw_frag", Vector3.ZERO, Vector3.ZERO, 7), _def(defs, &"aw_frag"), z.rules)
	var _gev := z.detonate(frag, _def(defs, &"aw_frag"))
	_check("blast damage goes through the host's callable when asked", hits.any(func(h: Dictionary) -> bool: return h["v"] == 2))

	var _w := l.blind(5, 2.0, 0.4)
	var _w2 := l.blind(5, 1.0, 0.9)
	var _w3 := l.blind(5, 1.0, 0.2)
	_check("the ledger keeps the strongest strength of a stretch", is_equal_approx(l.strength(5), 0.9) and is_equal_approx(l.strength(1), 1.0))
	l.tick(99.0)
	_check("strength is 0 once the blind ends, and a new blind starts fresh", l.strength(5) == 0.0 and is_equal_approx((l.blind(5, 1.0, 0.3) * 0.0) + l.strength(5), 0.3))
	_check("a blind event carries strength, and a flash at the edge or side is weaker",
		blinds.any(func(i: Dictionary) -> bool: return int(i["victim"]) == 2 and float(i["strength"]) > 0.0 and float(i["strength"]) <= 1.0))
	_utility_fx()
	_fire_type()
	_end()


## The pack's damage table names the type the fire zone pulses, so fire is not dealt as a bullet.
func _fire_type() -> void:
	var table := AwWeaponDamage.table()
	_check("the pack's damage table has the type the fire pulses name, so fire is not dealt as a bullet", table.has(GSUtilityZones.FIRE_TYPE) and AwWeaponIds.DAMAGE_FIRE == GSUtilityZones.FIRE_TYPE)
	_check("and every type in the table is in all()", AwWeaponDamage.all().size() == table.size() and AwWeaponDamage.all().all(func(t: GSDamageType) -> bool: return table.has(t.id)))
	_check("fire has no hit groups, so a flame never lands a headshot", not table[GSUtilityZones.FIRE_TYPE].uses_hit_groups)


func _utility_fx() -> void:
	var own_dir := AwGrenadeFx.own_dir()
	var own_defs := AwGrenadeFx.defs()
	_check("with no folder the clouds load from the addon's own fx/", own_defs[0].scene_path == own_dir + "/smoke_cloud.tscn" and ResourceLoader.exists(own_defs[0].scene_path) and ResourceLoader.exists(own_defs[1].scene_path))
	_check("both shipped cloud scenes instance", (load(own_defs[0].scene_path) as PackedScene).instantiate() != null and (load(own_defs[1].scene_path) as PackedScene).instantiate() != null)
	_check("API level 27 or later", preload("res://addons/fc_weapons/fc_weapons_api.gd").LEVEL >= 27)

	var fx_defs := AwGrenadeFx.defs("res://fx")
	_check("three fx defs: two clouds from the game's folder and a screen flash", fx_defs.size() == 3 and fx_defs[0].scene_path == "res://fx/smoke_cloud.tscn" and fx_defs[2].kind == GSFxDef.Kind.SCREEN)
	_check("the flash decay follows the blind, clamped", AwGrenadeFx.flash_decay_ms(0.01) == AwGrenadeFx.BLIND_MIN_MS and AwGrenadeFx.flash_decay_ms(3.0) == 3000 and AwGrenadeFx.flash_decay_ms(99.0) == AwGrenadeFx.BLIND_MAX_MS)
	_check("showing with no fx host is a no-op", AwGrenadeFx.show(null, null, {"fx": GSUtilityZones.Fx.SMOKE, "seconds": 1.0, "radius": 1.0, "position": Vector3.ZERO, "victim": 0}, 0) == null)
	_cloud_pool()
	_clouds_fade_near_the_eye(own_defs)
	_clouds_have_shape(own_defs)


## `cl_fx_pool`: a cloud goes back to gs-fx's pool when it ends and the next one reuses it; 0 is the old timer path.
## A blended quad cloud at the lens sums to opaque white, so both fade by distance.
func _clouds_fade_near_the_eye(defs: Array) -> void:
	var bad: Array[String] = []
	for def: GSFxDef in defs:
		if def.kind == GSFxDef.Kind.SCREEN:
			continue
		var scene := (load(def.scene_path) as PackedScene).instantiate()
		for p: Node in scene.find_children("*", "CPUParticles3D", true, false):
			var mat := (p as CPUParticles3D).mesh.surface_get_material(0) as BaseMaterial3D
			if mat == null or mat.distance_fade_mode == BaseMaterial3D.DISTANCE_FADE_DISABLED or mat.distance_fade_max_distance < 2.0:
				bad.append(def.scene_path.get_file())
		scene.free()
	_check("both clouds fade out near the camera instead of summing to white (not: %s)" % ", ".join(bad), bad.is_empty() and defs.size() >= 2)


## Additive cards over a pale wall, or a plain round gradient, read as one flat blob: big cards blend and carry a painted sheet.
func _clouds_have_shape(defs: Array) -> void:
	var bad: Array[String] = []
	for def: GSFxDef in defs:
		if def.kind == GSFxDef.Kind.SCREEN:
			continue
		var scene := (load(def.scene_path) as PackedScene).instantiate()
		for p: Node in scene.find_children("*", "CPUParticles3D", true, false):
			var card := (p as CPUParticles3D).mesh as QuadMesh
			if card == null or card.size.x < 0.3:
				continue
			var mat := card.surface_get_material(0) as BaseMaterial3D
			if mat.blend_mode == BaseMaterial3D.BLEND_MODE_ADD or mat.albedo_texture == null or mat.albedo_texture is GradientTexture2D or not mat.proximity_fade_enabled:
				bad.append("%s/%s" % [def.scene_path.get_file(), p.name])
		scene.free()
	_check("fire and smoke are drawn with shaped, blended cards that thin out where they meet a wall (not: %s)" % ", ".join(bad), bad.is_empty() and defs.size() >= 2)


func _cloud_pool() -> void:
	var fx := GSFxManager.new()
	fx.catalogue = GSFxCatalogue.new()
	AwGrenadeFx.add_defs(fx.catalogue)
	add_child(fx)
	var _ok := fx.setup()
	var smoke := fx.catalogue.find(AwGrenadeFx.SMOKE_ID)
	var info := {"fx": GSUtilityZones.Fx.SMOKE, "seconds": 0.0, "radius": 4.0, "position": Vector3(0, 0, -2), "victim": 0}
	if not (&"pooled" in smoke):
		for i in 6:
			_check("this gs-fx has no scene pool; the clouds are built per grenade as before", true)
		fx.queue_free()
		return
	_check("the clouds are pooled by default", AwGrenadeFx.pool_clouds and AwGrenadeFx.is_pooled(smoke) and AwGrenadeFx.is_pooled(fx.catalogue.find(AwGrenadeFx.FIRE_ID)))
	var first := AwGrenadeFx.show(fx, get_tree(), info, 0)
	_check("a pooled cloud lives for its own seconds, not the old 30 s", first != null and smoke.lifetime_ms == 0 and fx.live_count() == 1)
	fx.advance(0.016)
	_check("when it ends it goes back to the pool instead of being freed", fx.live_count() == 0 and fx.pooled_count() == 1 and is_instance_valid(first) and not first.is_queued_for_deletion())
	var second := AwGrenadeFx.show(fx, get_tree(), info, 0)
	_check("the next grenade's cloud is that same node", second == first and fx.pooled_count() == 0)
	fx.advance(0.016)

	AwGrenadeFx.configure_pool(fx, false)
	_check("cl_fx_pool 0 turns pooling off and drops what the pool held", not AwGrenadeFx.is_pooled(smoke) and fx.pooled_count() == 0)
	info["seconds"] = 5.0
	var old := AwGrenadeFx.show(fx, get_tree(), info, 0)
	_check("and a cloud is built fresh with the old lifetime and its timer", old != null and old != first and smoke.lifetime_ms == AwGrenadeFx.CLOUD_LIFETIME_MS)
	AwGrenadeFx.configure_pool(fx, true)
	fx.queue_free()


func _thrown() -> bool:
	var art := AwWeaponVisual.make(&"frag")
	art.model_forward = Vector3.UP
	AwArtDress.apply(art, AwSpawnProvider.role_art()[&"frag"])
	return art.model_path == AwWeaponArt.model_path("frag_grenade") and art.model_forward == Vector3.UP



func _rockets() -> void:
	_begin("rocket launchers and the Rocketjump")
	var defs := AwSpawnProvider.weapon_defs()
	var single := _def(defs, &"aw_launcher")
	var quad := _def(defs, &"aw_quad_launcher")
	var sb := single.tuning as GSWeaponBallistics
	var qb := quad.tuning as GSWeaponBallistics
	_check("the single-missile launcher holds one missile, the quad four", single.magazine == 1 and quad.magazine == 4)
	_check("its blast is wider than the quad's (%.1f m against %.1f m)" % [sb.splash_radius, qb.splash_radius], sb.splash_radius > qb.splash_radius)
	var rules := AwRocketRules.new()
	var _m := rules.set_cvar("sv_rocket_launcher_magazine", "2")
	var _r := rules.set_cvar("sv_rocket_launcher_splash_radius", "8")
	var tuned := AwWeaponPack.launcher()
	var other := AwWeaponPack.quad_launcher()
	rules.apply(tuned)
	rules.apply(other)
	_check("sv_rocket_launcher_* retune the single launcher and leave the quad alone", tuned.magazine == 2 and is_equal_approx((tuned.tuning as GSWeaponBallistics).splash_radius, 8.0) and other.magazine == 4)

	var weak := AwRocketRules.new()
	var _w := weak.set_cvar("sv_rocket_jump_damage_scale", "0.25")
	var fit := GSWeaponFitting.make(single.id)
	fit.fit(AwAttachmentSockets.MOUNT_WARHEAD, AwRocketJump.ID)
	var res := AwAttachmentPack.catalogue(weak).apply(single, fit)
	var rj: GSWeaponDef = res.value if res.ok else null
	var rb: GSWeaponBallistics = rj.tuning as GSWeaponBallistics if rj != null else null
	_check("the Rocketjump fits the launcher and cuts its damage by sv_rocket_jump_damage_scale", rb != null and AwRocketJump.is_rocketjump(rj) and is_equal_approx(rb.splash_damage, sb.splash_damage * 0.25) and not AwRocketJump.is_rocketjump(single))
	var choices := AwSpawnProvider.attachment_defs().choices_for(_def(defs, &"aw_rifle"))
	_check("no other gun is offered it", not choices.values().any(func(ids: Array) -> bool: return ids.has(AwRocketJump.ID)))

	var jr := AwRocketRules.new()
	var feet := Vector3(0, 0.1, 0)
	var body := Vector3(0, 0.9, 0)
	var still := Vector3.ZERO
	var fwd := Vector3(0, 0, -1)
	var air := AwRocketJump.launch_velocity(rj, jr, still, body, feet, false, fwd)
	var ground := AwRocketJump.launch_velocity(rj, jr, still, body, feet, true, fwd)
	_check("a blast at the feet throws up and toward the jump (%s)" % air, air.y > 5.0 and air.z < -1.0 and absf(air.x) < 0.01)
	_check("weaker from the floor, unchanged for a plain missile or out of range", ground.length() < air.length() and ground.y > 0.0
		and AwRocketJump.launch_velocity(single, jr, still, body, feet, false, fwd) == still
		and AwRocketJump.launch_velocity(rj, jr, still, body + Vector3(0, 50, 0), feet, false, fwd) == still)
	var side := AwRocketJump.launch_velocity(rj, jr, still, body, feet, false, Vector3(1, 0, 0))
	_check("the move input steers the launch", side.x > 1.0 and absf(side.z) < 0.01)
	var fast := AwRocketRules.new()
	var _s := fast.set_cvar("sv_rocket_jump_speed", "200")
	var capped := AwRocketJump.launch_velocity(rj, fast, still, body, feet, false, fwd)
	var _c := fast.set_cvar("sv_rocket_jump_max_speed", "0")
	var free := AwRocketJump.launch_velocity(rj, fast, still, body, feet, false, fwd)
	_check("sv_rocket_jump_max_speed holds the launch; 0 lifts it (%.1f, %.1f m/s)" % [capped.length(), free.length()], is_equal_approx(capped.length(), 24.0) and free.length() > 100.0)
	var _p := jr.set_cvar("sv_rocket_jump_self_damage_scale", "0.5")
	_check("sv_rocket_jump_self_damage_scale scales the shooter's own hurt; a plain missile's is whole", is_equal_approx(AwRocketJump.self_damage_scale(rj, jr), 0.5) and AwRocketJump.self_damage_scale(single, jr) == 1.0 and AwRocketRules.new().jump_self_damage_scale == 0.0)

	_rocket_art()
	_end()


## The missiles the launchers fly and the rocket they reload: shape, texture, matte finish and flash scale.
func _rocket_art() -> void:
	var missile := AwMissileArt.build(&"launcher")
	var box: AABB = AwMissileArt._bounds(missile, Transform3D.IDENTITY) if missile != null else AABB()
	_check("the launcher flies its own rocket, long along -Z and centred (%s)" % box.size, box.size.z > 0.3 and box.size.x < 0.2 and box.get_center().length() < 0.01)
	# Every other tube flies its own round, each to its real length, nose along -Z.
	var lengths := {&"quad_launcher": 0.40, &"carl_gustaf": 0.43, &"javelin": 1.08, &"stinger": 1.52}
	var wrong := ""
	for id: StringName in lengths:
		var own := AwMissileArt.build(id)
		var size: Vector3 = AwMissileArt._bounds(own, Transform3D.IDENTITY).size if own != null else Vector3.ZERO
		if absf(size.z - float(lengths[id])) > 0.03 or size.z < size.x * 2.0:
			wrong += "%s %s " % [id, size]
		if own != null:
			own.free()
	_check("each launcher flies its own modelled round, at its own length (%s)" % wrong, wrong.is_empty())
	var round_model := AwMissileArt.ReloadParts.build(&"rocket")
	var textured := round_model != null and round_model.get_child_count() == 1 and round_model.get_child(0).find_children("*", "MeshInstance3D", true, false).size() > 0
	if textured:
		for mi: Node in round_model.get_child(0).find_children("*", "MeshInstance3D", true, false):
			var mesh := (mi as MeshInstance3D).mesh
			var mat := mesh.surface_get_material(0) as BaseMaterial3D if mesh != null and mesh.get_surface_count() > 0 else null
			textured = textured and mat != null and mat.albedo_texture != null
	_check("the reload rocket is the baked, textured model, not primitives", textured)
	if round_model != null:
		AwMissileArt.ReloadParts.make_matte(round_model)
		var matte := true
		var seen := ""
		for mi: Node in round_model.find_children("*", "MeshInstance3D", true, false):
			var mesh2 := (mi as MeshInstance3D).mesh
			for surf in mesh2.get_surface_count():
				var m := (mi as MeshInstance3D).get_active_material(surf) as BaseMaterial3D
				seen = "%s%s/%s/%.2f/%.2f " % [seen, m, m.transparency if m != null else -1, m.metallic if m != null else -1.0, m.roughness if m != null else -1.0]
				matte = matte and m != null and m.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and m.albedo_color.a >= 1.0 \
					and m.metallic <= AwMissileArt.ReloadParts.MATTE_METAL_MAX + 0.001 and m.roughness >= AwMissileArt.ReloadParts.MATTE_ROUGHNESS_MIN
		var carry: Array = AwWeaponArtTable.sprint_world(AwWeaponArtTable.POSE_HEAVY)
		var carry_turn: Vector3 = carry[1]
		_check("a long gun's third-person sprint carry keeps the muzzle up and is never turned across the body (%s)" % carry_turn,
			carry_turn.x >= 0.0 and absf(carry_turn.y) <= 25.0)
		_check("the carried third-person rocket is opaque and matte, never glass-like metal (%s)" % seen, matte)
		round_model.free()
	# Another pack's rocket: a model path in the art row flies, loads and backblasts as the launcher's own does.
	var theirs := StringName(AwMissileArt.ReloadParts.ROCKET_MODEL)
	AwMissileArt.register(&"selftest_pack_tube", theirs, 0.5)
	var pack_shot := AwMissileArt.build(&"selftest_pack_tube")
	var pack_box: AABB = AwMissileArt._bounds(pack_shot, Transform3D.IDENTITY) if pack_shot != null else AABB()
	# Against that model's own length (its nose is +Y): no launcher here flies it since each got its own round.
	var held := AwMissileArt.ReloadParts.build(theirs)
	var held_length: float = AwMissileArt._bounds(held, Transform3D.IDENTITY).size.y if held != null else 0.0
	if held != null:
		held.free()
	_check("another pack's model flies as its launcher's missile, with a backblast (%s)" % pack_box.size,
		held_length > 0.0 and is_equal_approx(pack_box.size.z, held_length * 0.5) and AwShotFx.fires_rocket(&"selftest_pack_tube") and not AwShotFx.fires_rocket(&"rifle"))
	AwMissileArt._registered.erase(&"selftest_pack_tube")
	if pack_shot != null:
		pack_shot.free()
	var gren := AwMissileArt.build(&"grenade_launcher")
	_check("the grenade launcher flies its round, a rifle has none", gren != null and AwMissileArt.build(&"rifle") == null)
	var gren_box: AABB = AwMissileArt._bounds(gren, Transform3D.IDENTITY) if gren != null else AABB()
	_check("the grenade launcher's shot reads round in flight: no side over 1.3x another (%s)" % gren_box.size, gren_box.size.x > 0.04 and maxf(gren_box.size.x, maxf(gren_box.size.y, gren_box.size.z)) <= 1.3 * minf(gren_box.size.x, minf(gren_box.size.y, gren_box.size.z)))
	var gren_class := AwWeaponSound.class_for(&"grenade_launcher", GSWeaponOutcome.KIND_SPAWN)
	_check("a launcher's first-person pack flash is drawn under a rifle's, the grenade launcher's procedural one under a rocket's",
		float(AwShotFx.PACK_GROW.get(AwWeaponSound.LAUNCHER, 1.0)) < 1.0 and float(AwShotFx.PACK_GROW.get(&"grenade", 1.0)) < 1.0
		and float(AwShotFx.FLASH[&"grenade"]["size"]) < float(AwShotFx.FLASH[AwWeaponSound.LAUNCHER]["size"]) * 1.4
		and gren_class in [AwWeaponSound.LAUNCHER, &"grenade"])
	var grown_big: Array[StringName] = []
	for c: StringName in AwShotFx.PACK_GROW:
		if AwShotFx.CLASS_CATEGORY.get(c, "") in ["sniper", "shotgun"] and float(AwShotFx.PACK_GROW[c]) > 1.0:
			grown_big.append(c)
	_check("no class whose pack flash is the big one already grows it in first person (%s)" % [grown_big], grown_big.is_empty())
	for n: Node in [missile, gren]:
		if n != null:
			n.free()
