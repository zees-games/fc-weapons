extends RefCounted

## The reload checks of aw_selftest.gd, split out for file size: the cue plans and the magazine, bolt and pump motion.
## Reports through the suite's `_begin`, `_check` and `_end`.

const ReloadSequence := preload("../addons/fc_weapons/view/aw_reload_sequence.gd")
const ReloadParts := preload("res://addons/fc_weapons/view/aw_reload_parts.gd")
const ReloadCues := preload("../addons/fc_weapons/view/aw_reload_cues.gd")

var suite: Node


func _init(host: Node) -> void:
	suite = host


## Every gun's reload plays its handling sounds off the animation's own phases: each cue sits inside the phase that
## makes it, they run in order, and a reload that ticks through fires each exactly once, at most one tick late.
func cues() -> void:
	suite._begin("reload sounds follow the reload animation")
	var rows := AwWeaponArt.weapon_rows("")
	var planned := 0
	var unplanned: Array[StringName] = []
	var off_phase: Array[String] = []
	var unsorted: Array[StringName] = []
	var late: Array[String] = []
	var named: Array[StringName] = []
	var empty_drop := 0
	var empty_mags := 0
	for role: StringName in rows:
		var row: Dictionary = rows[role]
		if row["motion"] != "gun":
			continue
		var art := AwWeaponVisual.make(role)
		AwArtDress.apply(art, row)
		var style := ReloadSequence.style_of(art)
		if style == &"generic":
			continue
		for left in [30, 0]:
			var seq := ReloadSequence.new()
			var anchors := ReloadSequence.anchors_for(Vector3.ZERO, Vector3(0, 0, -0.3), Vector3(0, 0, -0.6), null, art.reload.get("anchors", {}), Transform3D.IDENTITY)
			seq.compose(art, anchors, 30, left, 0.0)
			var plan := ReloadCues.plan(seq)
			if plan.is_empty():
				# A tube with nothing to pump (a reload that only pushes shells in) has no handling sound of its own.
				if not (style == &"tube" and left > 0):
					unplanned.append(role)
				continue
			planned += 1
			if left == 30 and "--plans" in OS.get_cmdline_user_args():
				print("PLAN ", JSON.stringify({"role": role, "style": style, "plan": plan.map(func(c: Dictionary) -> Dictionary: return {"t": snappedf(float(c.t), 0.001), "cue": c.cue, "db": c.db})}))
			var last := -1.0
			for c: Dictionary in plan:
				var ph := {}
				for p: Dictionary in seq.phases:
					if p.name == c.phase:
						ph = p
				if ph.is_empty() or float(c.t) < float(ph.t0) - 0.0001 or float(c.t) > float(ph.t1) + 0.0001:
					off_phase.append("%s/%s" % [role, c.cue])
				if float(c.t) < last or float(c.t) < 0.0 or float(c.t) > 1.0:
					unsorted.append(role)
				last = float(c.t)
				if not named.has(c.cue):
					named.append(c.cue)
			if left == 0 and (style == &"magazine" or style == &"pistol"):
				empty_mags += 1
				if plan.any(func(c: Dictionary) -> bool: return c.cue == &"mag_drop"):
					empty_drop += 1
			# Tick through a 90-tick reload: each cue fires once, on the first tick at or after its moment.
			var ticks := 90
			var next := 0
			var fired := 0
			for k in range(1, ticks):
				var step := ReloadCues.due(plan, next, float(k) / float(ticks))
				next = int(step.next)
				for c: Dictionary in step.due:
					fired += 1
					if float(k) / float(ticks) - float(c.t) >= 1.0 / float(ticks):
						late.append("%s/%s" % [role, c.cue])
			if fired != plan.filter(func(c: Dictionary) -> bool: return float(c.t) < float(ticks - 1) / float(ticks)).size():
				late.append("%s count %d" % [role, fired])
	suite._check("%d reloads (full and empty) of every non-generic gun have a cue plan (%s)" % [planned, str(unplanned)], planned > 0 and unplanned.is_empty())
	suite._check("every cue lies inside the phase that makes it (%s)" % str(off_phase.slice(0, 5)), off_phase.is_empty())
	suite._check("cues run in order inside 0..1 (%s)" % str(unsorted), unsorted.is_empty())
	suite._check("ticking a reload fires each cue once, at most one tick late (%s)" % str(late.slice(0, 5)), late.is_empty())
	for check: Callable in [_sniper_rounds, _bolt_catch, _rocket_muzzle, _rear_tube]:
		check.call(rows)
	_grenade_launcher_swing(rows)
	_turn_rate(rows)
	_smooth_turn(rows[&"smg"])
	var have := 0
	for cue in ReloadCues.all_cues():
		if GSWeaponSound.count(StringName("cue_%s" % cue)) > 0:
			have += 1
	suite._check("an empty magazine's reload drops it (%d of %d); stock has %d of %d cues (0 when gs-audio is not linked)" % [empty_drop, empty_mags, have, ReloadCues.all_cues().size()],
		empty_drop == empty_mags and (have == 0 or have == ReloadCues.all_cues().size()))
	suite._end()


## Bolt clip cues must be keyed clip_0 on like its phases to play: an empty sniper reload plays one clip_in and one
## clip_press per round. The RPG loads at the muzzle in its own style: tube level (never skyward), support hand from pouch
## to muzzle, round in sight from fetch to end of seat, cues in that order.
func _rocket_muzzle(rows: Dictionary) -> void:
	var art := AwWeaponVisual.make(&"launcher")
	AwArtDress.apply(art, rows[&"launcher"])
	var seq := ReloadSequence.new()
	var anchors := ReloadSequence.anchors_for(Vector3.ZERO, Vector3(0, 0, -0.3), Vector3(0, 0, -0.9), null, art.reload.get("anchors", {}), Transform3D.IDENTITY)
	seq.compose(art, anchors, 1, 0, 0.0)
	var pitch := 0.0
	for k: Array in seq.gun_keys:
		pitch = maxf(pitch, absf((k[2] as Vector3).x))
	var muzzle: Vector3 = anchors[&"muzzle"]
	var nearest := INF
	var pouch := INF
	for k in range(0, 401):
		var at := seq.left_hand(float(k) / 400.0)
		nearest = minf(nearest, Vector2(at.x - muzzle.x, at.y - muzzle.y).length() + absf(at.z - (muzzle.z - 0.10)))
		pouch = minf(pouch, at.distance_to(anchors[&"pouch"]))
	var plan := ReloadCues.plan(seq)
	var names: Array = plan.map(func(c: Dictionary) -> StringName: return c.cue)
	var seen_round := false
	var shown_at_end := false
	for k in range(0, 401):
		for e: Dictionary in seq.props_at(float(k) / 400.0):
			if AwMissileArt.is_rocket(e.part) and e.shown:
				seen_round = true
				shown_at_end = k > 380
	suite._check("the RPG reloads from the muzzle, level, round carried from the pouch to the muzzle (style %s, pitch %.1f, muzzle reach %.3f, pouch reach %.3f, cues %s, round shown %s, gone at end %s)" % [seq.style, pitch, nearest, pouch, str(names), seen_round, not shown_at_end],
		seq.style == &"rocket_muzzle" and pitch <= 8.0 and nearest <= 0.06 and pouch <= 0.03 and names.find(&"pouch") >= 0 and names.find(&"pouch") < names.find(&"shell_load") and seen_round and not shown_at_end)

	# Its warhead points away from the shooter while it is carried, its nozzle never behind the muzzle until it is on the
	# bore, and the last pose is the loaded round's.
	var backwards := 0
	var last := {}
	var off_bore := 0.0
	for k in range(0, 401):
		for e: Dictionary in seq.props_at(float(k) / 400.0):
			if not AwMissileArt.is_rocket(e.part) or not e.shown:
				continue
			var nose := Basis.from_euler((e.turn as Vector3) * (PI / 180.0)) * Vector3.UP
			if nose.z > -0.9:
				backwards += 1
			var at: Vector3 = e.at
			if String(seq.phase_at(float(k) / 400.0)).begins_with("load") and at.z > muzzle.z:
				off_bore = maxf(off_bore, Vector2(at.x - muzzle.x, at.y - muzzle.y).length())
			last = e
	var home := muzzle + Vector3(0.0, 0.0, ReloadSequence.ROCKET_INSET * seq.prop_scale)
	var short: float = (last.at as Vector3).distance_to(home) if last.has("at") else INF
	suite._check("the RPG's round goes in booster first, along the bore, and ends where the loaded round is drawn (%d frames backwards, %.3f m off the bore, %.3f m short)" % [backwards, off_bore, short],
		backwards == 0 and off_bore <= 0.01 and short <= 0.01)

	var edges := [AwViewModel.seq_edge_weight(0.0), AwViewModel.seq_edge_weight(0.5), AwViewModel.seq_edge_weight(1.0)]
	suite._check("the support hand carries the idle in-view shift at both ends of a reload and none in its middle, so it does not jump when the reload starts or ends (%s)" % str(edges),
		edges[0] == 1.0 and edges[1] == 0.0 and edges[2] == 1.0)


## The quad launcher loads at the back of its tubes: its own style, the bores kept level, the support hand fetching from the pouch then
## reaching the tubes' rear, the round in sight from the fetch to the end of the seat, never the shared break-open.
func _rear_tube(rows: Dictionary) -> void:
	var art := AwWeaponVisual.make(&"quad_launcher")
	AwArtDress.apply(art, rows[&"quad_launcher"])
	var seq := ReloadSequence.new()
	var anchors := ReloadSequence.anchors_for(Vector3.ZERO, Vector3(0, 0, -0.3), Vector3(0, 0, -0.9), null, art.reload.get("anchors", {}), Transform3D.IDENTITY)
	seq.compose(art, anchors, 1, 0, 0.0)
	var pitch := 0.0
	for k: Array in seq.gun_keys:
		pitch = maxf(pitch, absf((k[2] as Vector3).x))
	var rear: Vector3 = anchors[&"rear"] if anchors.has(&"rear") else Vector3(INF, INF, INF)
	var nearest := INF
	var pouch := INF
	for k in range(0, 401):
		var at := seq.left_hand(float(k) / 400.0)
		nearest = minf(nearest, Vector2(at.x - rear.x, at.y - rear.y).length() + absf(at.z - (rear.z + 0.10)))
		pouch = minf(pouch, at.distance_to(anchors[&"pouch"]))
	var plan := ReloadCues.plan(seq)
	var names: Array = plan.map(func(c: Dictionary) -> StringName: return c.cue)
	var seen_round := false
	var shown_at_end := false
	for k in range(0, 401):
		for e: Dictionary in seq.props_at(float(k) / 400.0):
			if AwMissileArt.is_rocket(e.part) and e.shown:
				seen_round = true
				shown_at_end = k > 380
	suite._check("the quad launcher reloads at the rear, bores level, round carried from the pouch to the tubes' back (style %s, pitch %.1f, rear reach %.3f, pouch reach %.3f, cues %s, round shown %s, gone at end %s)" % [seq.style, pitch, nearest, pouch, str(names), seen_round, not shown_at_end],
		seq.style == &"rear_tube" and pitch <= 8.0 and nearest <= 0.06 and pouch <= 0.03 and names.find(&"pouch") >= 0 and names.find(&"pouch") < names.find(&"shell_load") and seen_round and not shown_at_end)


func _sniper_rounds(rows: Dictionary) -> void:
	var sniper := AwWeaponVisual.make(&"sniper")
	AwArtDress.apply(sniper, rows[&"sniper"])
	var bolt := ReloadSequence.new()
	bolt.compose(sniper, ReloadSequence.anchors_for(Vector3.ZERO, Vector3(0, 0, -0.3), Vector3(0, 0, -0.6), null, sniper.reload.get("anchors", {}), Transform3D.IDENTITY), 5, 0, 0.0)
	var bolt_plan := ReloadCues.plan(bolt)
	var ins := bolt_plan.filter(func(c: Dictionary) -> bool: return c.cue == &"clip_in").size()
	var presses := bolt_plan.filter(func(c: Dictionary) -> bool: return c.cue == &"clip_press").size()
	var rounds := bolt.props.filter(func(p: Dictionary) -> bool: return p.part == &"cartridge").size()
	suite._check("the sniper's empty reload loads 5 single rounds, each with a clip_in and a clip_press cue (%d rounds, %d in, %d press)" % [rounds, ins, presses],
		rounds == 5 and ins == 5 and presses == 5)


## A gun with a bolt catch ("release"): empty, the hand presses it (the bolt stays open until then) and no handle is
## pulled; with a round left there is no such press.
func _bolt_catch(rows: Dictionary) -> void:
	var bad: Array[String] = []
	var checked := 0
	for role: StringName in rows:
		var art := AwWeaponVisual.make(role)
		AwArtDress.apply(art, rows[role])
		if not art.reload.has("release"):
			continue
		checked += 1
		if not art.last_shot.get("hold_open", false):
			bad.append("%s/no hold_open" % role)
		for left in [30, 0]:
			var seq := ReloadSequence.new()
			seq.held_open = left == 0
			seq.compose(art, ReloadSequence.anchors_for(Vector3.ZERO, Vector3(0, 0, -0.3), Vector3(0, 0, -0.6), null, art.reload.get("anchors", {}), Transform3D.IDENTITY), 30, left, 0.0)
			var names := seq.phases.map(func(p: Dictionary) -> StringName: return p.name)
			if names.has(&"release") != (left == 0) or names.has(&"charge_back") or names.has(&"slide_back"):
				bad.append("%s/%d" % [role, left])
			elif left == 0 and not is_equal_approx(seq.seated_at(), seq._span(&"release").x):
				bad.append("%s/closes early" % role)
	suite._check("bolt-catch guns press the release on an empty reload only (%d guns, wrong: %s)" % [checked, bad], checked >= 18 and bad.is_empty())


## The grenade launcher is a drum gun: its reload swings the cylinder out level and loads by hand, not the shared break-open
## that pitched the muzzle straight up. No pose in it lifts the muzzle (positive pitch) more than 10 degrees.
func _grenade_launcher_swing(rows: Dictionary) -> void:
	var art := AwWeaponVisual.make(&"grenade_launcher")
	AwArtDress.apply(art, rows[&"grenade_launcher"])
	var seq := ReloadSequence.new()
	seq.compose(art, ReloadSequence.anchors_for(Vector3.ZERO, Vector3(0, 0, -0.3), Vector3(0, 0, -0.6), null, art.reload.get("anchors", {}), Transform3D.IDENTITY), 6, 0, 0.0)
	var worst := -999.0
	for p: Dictionary in seq.phases:
		worst = maxf(worst, float((ReloadSequence.GUN[p.gun] as Array)[1].x))
	var names := seq.phases.map(func(p: Dictionary) -> String: return String(p.name))
	suite._check("the grenade launcher reloads as a swing-out cylinder (style %s, %d phases, worst muzzle pitch %.0f deg)" % [seq.style, names.size(), worst],
		seq.style == &"cylinder" and worst <= 10.0 and names.has("eject") and names.has("close") and names.has("load_5"))


## With the reload's length handed in, every gun (top-up, three shells, full load) turns at most 12 degrees a 60 fps frame;
## without one the keys are the written ones. The gun's arrival at the magazine pose does not stutter: after peaking, its
## turn speed falls without rising again for the smg reload's first second (else a visible hitch).
const TURN_RISE_MAX := 0.05


func _smooth_turn(row: Dictionary) -> void:
	var Keys := preload("../addons/fc_weapons/view/aw_weapon_pose_keys.gd")
	var art := AwWeaponVisual.make(&"smg")
	AwArtDress.apply(art, row)
	var anchors := ReloadSequence.anchors_for(Vector3.ZERO, Vector3(0, 0, -0.3), Vector3(0, 0, -0.6), null, art.reload.get("anchors", {}), Transform3D.IDENTITY)
	var seq := ReloadSequence.new()
	seq.compose(art, anchors, 8, 0, 0.0, 2.5)
	var steps: Array[float] = []
	var prev := Quaternion.IDENTITY
	for f in 61:
		var q := Basis.from_euler(Keys.sample_field(seq.gun_keys, float(f) / 150.0, 2) * (PI / 180.0)).get_rotation_quaternion()
		if f > 0:
			steps.append(rad_to_deg(prev.angle_to(q)))
		prev = q
	var peak := steps.find(steps.max())
	var rise := 0.0
	var at := 0.0
	for f in range(peak + 1, steps.size()):
		if steps[f] - steps[f - 1] > rise:
			rise = steps[f] - steps[f - 1]
			at = float(f + 1) / 60.0
	suite._check("the smg's reload settles the gun into its pose without a kink: after the turn speed peaks it never rises again in the first 1.0 s by more than %.2f degrees a frame (worst %.3f at %.2f s)" % [TURN_RISE_MAX, rise, at],
		rise <= TURN_RISE_MAX)


func _turn_rate(rows: Dictionary) -> void:
	var Keys := preload("../addons/fc_weapons/view/aw_weapon_pose_keys.gd")
	var fast: Array[String] = []
	var runs := 0
	var unbounded := 0.0
	for role: StringName in rows:
		if rows[role]["motion"] != "gun":
			continue
		var art := AwWeaponVisual.make(role)
		AwArtDress.apply(art, rows[role])
		if ReloadSequence.style_of(art) == &"generic":
			continue
		var anchors := ReloadSequence.anchors_for(Vector3.ZERO, Vector3(0, 0, -0.3), Vector3(0, 0, -0.6), null, art.reload.get("anchors", {}), Transform3D.IDENTITY)
		var tube := ReloadSequence.style_of(art) == &"tube"
		# [left, start share, seconds]: by the round 0.3 s to the first shell, 0.42 s each after; a magazine 1.2 s and 2.5 s.
		var cases: Array = [[7, 1.0, 0.3], [5, 0.3 / 1.14, 1.14], [0, 0.3 / 3.24, 3.24]] if tube else [[7, 0.0, 1.2], [0, 0.0, 2.5]]
		for c: Array in cases:
			for bounded in [true, false]:
				var seq := ReloadSequence.new()
				seq.compose(art, anchors, 8, int(c[0]), float(c[1]), float(c[2]) if bounded else 0.0)
				var frames := maxi(1, roundi(float(c[2]) * 60.0))
				var worst := 0.0
				var prev := Quaternion.IDENTITY
				for f in frames + 1:
					var q := Basis.from_euler(Keys.sample_field(seq.gun_keys, float(f) / frames, 2) * (PI / 180.0)).get_rotation_quaternion()
					if f > 0:
						worst = maxf(worst, rad_to_deg(prev.angle_to(q)))
					prev = q
				if bounded:
					runs += 1
					if worst > 12.0:
						fast.append("%s left %d: %.1f" % [role, int(c[0]), worst])
				elif role == &"shotgun" and int(c[0]) == 7:
					unbounded = worst
	suite._check("%d reloads with their length turn the gun at most 12 degrees a 60 fps frame (%s); the shotgun's top-up unbounded turned %.1f" % [runs, str(fast.slice(0, 5)), unbounded],
		runs > 0 and fast.is_empty() and unbounded > 12.0)
	_shell_fetch(rows)


## Each shell is fetched from below the loading port, so it is seen going in: a hand that stayed at the port hid all
## of them inside the receiver for the whole reload.
func _shell_fetch(rows: Dictionary) -> void:
	var art := AwWeaponVisual.make(&"shotgun")
	AwArtDress.apply(art, rows[&"shotgun"])
	var anchors := ReloadSequence.anchors_for(Vector3.ZERO, Vector3(0, 0, -0.3), Vector3(0, 0, -0.6), null, art.reload.get("anchors", {}), Transform3D.IDENTITY)
	var seq := ReloadSequence.new()
	seq.compose(art, anchors, 8, 4, 0.3 / 1.98, 1.98)
	var least := INF
	for i in range(1, 4):
		var down := seq.left_hand(seq._t1(StringName("push_%d" % (i - 1)))).y - seq.left_hand(seq._t1(StringName("fetch_%d" % i))).y
		least = minf(least, down)
	suite._check("the shotgun's hand drops at least 7 cm below the port for each next shell (%.3f m)" % least, least >= 0.07)


## The first-person-hand check of a `show_turn` row: "" when the new magazine is held turned and unwound before the well, else what it measured.
func _show_turn_miss(seq: ReloadSequence, art: AwWeaponVisual) -> String:
	# A thin magazine is held turned while the hand brings it up, and turned back before it meets the well.
	var st: Array = art.reload.show_turn
	# The new magazine's first segment is the hand bringing it up: sample early in it and at its end.
	var own_props: Array = seq.props.filter(func(p: Dictionary) -> bool: return p.get("own", false))
	# Held turned through the rise and the show (the hand segments), unwound by the end of the last one, before the well.
	var segs: Array = own_props[1].segments
	var lift: Array = segs[0]
	var last: Array = lift
	for s: Array in segs:
		if str(s[2]) == "hand":
			last = s
	var t_rise := [lerpf(float(lift[0]), float(lift[1]), 0.1), float(last[1]) - 0.0005]
	var held: Vector3 = seq.props_at(t_rise[0]).filter(func(e: Dictionary) -> bool: return e.own)[1].turn
	var met: Vector3 = seq.props_at(t_rise[1]).filter(func(e: Dictionary) -> bool: return e.own)[1].turn
	if absf(held.y) < 0.5 * absf(float(st[1])) or absf(met.y) > 1.0:
		return "held %.1f met %.1f" % [held.y, met.y]
	return ""


## A row's `mag_node` names a node its model has; without it the reload shows the built stand-in (the bullpup's did).
func _own_magazines(rows: Dictionary) -> void:
	var missing: Array[String] = []
	for role: StringName in rows:
		var node := str(rows[role].get("mag_node", ""))
		if node == "" and role != &"bullpup":
			continue
		var art := AwWeaponVisual.make(role)
		AwArtDress.apply(art, rows[role])
		var model := AwModelCache.instantiate(art.model_path)
		if node == "" or model == null or model.find_child(node, true, false) == null:
			missing.append(str(role))
		if model != null:
			model.free()
	suite._check("every row's mag_node is a node of its model, the bullpup's magazine too (%s)" % str(missing), missing.is_empty())


## A reload's parts read as parts, not placeholders: the drum is one dark material (its rear cap in bare steel drew as a
## blank pale disc), and the belt's box is a can with more to it than a body, a lid and its rounds.
func _finished_parts(rows: Dictionary) -> void:
	var art := AwWeaponVisual.make(&"drum_shotgun")
	AwArtDress.apply(art, rows[&"drum_shotgun"])
	var model := AwModelCache.instantiate(art.model_path)
	var drum := model.find_child("drum_magazine", true, false) as MeshInstance3D
	var faces: Array[String] = []
	if drum != null:
		for surface in drum.mesh.get_surface_count():
			faces.append(drum.mesh.surface_get_material(surface).resource_name)
	suite._check("the drum magazine wears one dark material, no bare steel cap (%s)" % str(faces), not faces.is_empty() and faces.all(func(n: String) -> bool: return n == "aa12_polymer"))
	model.free()
	var can := ReloadParts.ammo_box()
	var colours := {}
	for node: Node in can.get_children():
		colours[((node as MeshInstance3D).mesh.surface_get_material(0) as StandardMaterial3D).albedo_color] = true
	suite._check("the belt's box is a dressed ammo can, not a bare block (%d pieces, %d colours)" % [can.get_child_count(), colours.size()], can.get_child_count() >= 30 and colours.size() >= 5)
	can.free()


## A magazine reload drops the old magazine on every reload by default (`cl_vm_reload_drop` 1) and works the action
## only when empty (`cl_vm_reload_charge` 0); both on, every reload does both; the new magazine ends in its well, unturned,
## and the old and the new are never in sight together.
func drop_charge() -> void:
	suite._begin("magazine reloads drop the old magazine, seat the new one and work the action")
	var rows := AwWeaponArt.weapon_rows("")
	var wrong_default: Array[String] = []
	var wrong_off: Array[String] = []
	var off_well: Array[String] = []
	var both: Array[String] = []
	var rocked: Array[String] = []
	var shown_turn: Array[String] = []
	var mags := 0
	for role: StringName in rows:
		if rows[role]["motion"] != "gun":
			continue
		var art := AwWeaponVisual.make(role)
		AwArtDress.apply(art, rows[role])
		var style := ReloadSequence.style_of(art)
		if style != &"magazine" and style != &"pistol":
			continue
		mags += 1
		var anchors := ReloadSequence.anchors_for(Vector3.ZERO, Vector3(0, 0, -0.3), Vector3(0, 0, -0.6), null, art.reload.get("anchors", {}), Transform3D.IDENTITY)
		var action := &"slide_back" if style == &"pistol" else &"charge_back"
		for always: bool in [true, false]:
			for left: int in [30, 0]:
				var seq := ReloadSequence.new()
				seq.drop_always = always
				seq.charge_always = always
				seq.compose(art, anchors, 30, left, 0.0)
				var names: Array = seq.describe().phases
				var want := always or left == 0
				var dropped := names.has("drop") and ReloadCues.plan(seq).any(func(c: Dictionary) -> bool: return c.cue == &"mag_drop")
				var charged := names.has(String(action))
				var thrown := seq.props.any(func(p: Dictionary) -> bool: return p.part == &"round")
				if dropped != want or charged != want or thrown != (want and left > 0):
					(wrong_default if always else wrong_off).append("%s/%d" % [role, left])
				var seat_end := 0.0
				for p: Dictionary in seq.phases:
					if p.name == &"seat":
						seat_end = float(p.t1)
				# The ejected round (a full reload) comes first among the props: the magazines are the own ones, old then new.
				var end: Dictionary = seq.props_at(seat_end - 0.0005).filter(func(e: Dictionary) -> bool: return e.own)[1]
				if not end.shown or (end.at as Vector3).distance_to(anchors[&"well"]) > 0.004 or (end.turn as Vector3).length() > 0.5:
					off_well.append("%s/%d %s" % [role, left, str(end.at)])
				for k in 400:
					var shown := 0
					for e: Dictionary in seq.props_at(float(k) / 400.0):
						shown += 1 if e.own and e.shown else 0
					if shown > 1:
						both.append("%s/%d at %.3f" % [role, left, float(k) / 400.0])
						break
				if art.reload.has("show_turn"):
					var miss := _show_turn_miss(seq, art)
					if miss != "":
						shown_turn.append("%s/%d %s" % [role, left, miss])
				if always and left == 30 and float(art.reload.get("rock", 0.0)) > 0.0:
					var out_end := 0.0
					for p: Dictionary in seq.phases:
						if p.name == &"mag_out":
							out_end = float(p.t1)
					var turn: Vector3 = seq.props_at(out_end - 0.0005).filter(func(e: Dictionary) -> bool: return e.own)[0].turn
					if absf(turn.x - float(art.reload.rock)) > 1.0:
						rocked.append("%s %.1f" % [role, turn.x])
	suite._check("%d magazine weapons: with both on every reload drops the magazine (mag_drop cue) and works the action, a full one throwing its round (%s)" % [mags, str(wrong_default.slice(0, 4))], mags > 0 and wrong_default.is_empty())
	suite._check("with both off (the charge default) only an empty reload drops and works the action (%s)" % str(wrong_off.slice(0, 4)), wrong_off.is_empty())
	suite._check("the new magazine ends seated in its well, unturned (%s)" % str(off_well.slice(0, 3)), off_well.is_empty())
	suite._check("the old and the new magazine are never in sight together, and a rocking magazine leaves the well rocked (%s %s)" % [str(both.slice(0, 3)), str(rocked)], both.is_empty() and rocked.is_empty())
	suite._check("a row's show_turn holds the new magazine turned in the hand and unwinds it before the well (%s)" % str(shown_turn.slice(0, 3)), shown_turn.is_empty())
	_own_magazines(rows)
	_finished_parts(rows)
	var feel := AwViewFeel.new()
	var defaults := feel.reload_drop == 1.0 and feel.reload_charge == 0.0
	var set_ok := feel.set_cvar(AwViewFeel.CVAR_RELOAD_DROP, "0") and feel.set_cvar(AwViewFeel.CVAR_RELOAD_CHARGE, "1")
	suite._check("cl_vm_reload_drop defaults to 1, cl_vm_reload_charge to 0 (a tactical reload keeps its round), and both set (%s %s)" % [defaults, set_ok],
		defaults and set_ok and feel.reload_drop == 0.0 and feel.reload_charge == 1.0)
	_reload_bolt(rows)
	_sniper_feed(rows)
	_shot_bolt(rows)
	_generic_hand()
	suite._end()


## A gun with no reload sequence: the support hand is gs-player-char's GSViewReload, down and away mid-change, under the
## well at the seat, home after.
func _generic_hand() -> void:
	var view := AwViewModel.new()
	view.show_arms = false
	suite.add_child(view)
	var art := AwWeaponVisual.make(&"rifle")
	AwArtDress.apply(art, AwWeaponArt.weapon_rows("")[&"rifle"])
	view.equip(art)
	view.advance(1.0 / 60.0)
	# A dressed row's model has no separate magazine, so the well is given: the hand's path is what is checked.
	view._seq = null
	view._has_well = true
	view._feeds = false
	view._well = view._fore_at + Vector3(0.0, -0.06, 0.12)
	var rest: Vector3 = view._support_hand()
	var hand_at := func(f: float) -> Vector3:
		view._reload_fraction = f
		return view._support_hand()
	var away: Vector3 = hand_at.call(0.4)
	var seat: Vector3 = hand_at.call(0.58)
	var home: Vector3 = hand_at.call(0.9)
	var well: Vector3 = view._well
	suite._check("the generic reload's hand fetches below the well, seats under it and returns (%s, %s)" % [away - well, seat - well],
		view._has_well and away.y < well.y - 0.15 and seat.distance_to(well + Vector3.DOWN * view.GENERIC_GRAB) < 0.01
		and home.distance_to(rest) < 0.0001)
	var holds := func(f: float) -> bool:
		view._reload_fraction = f
		return view.support_holds_magazine()
	suite._check("the generic reload's hand closes on the magazine while it carries it and not on the way there or back (%s %s %s %s)" % [holds.call(0.05), holds.call(0.4), holds.call(0.58), holds.call(0.95)],
		not holds.call(0.05) and holds.call(0.4) and holds.call(0.58) and not holds.call(0.95) and not holds.call(0.0))
	view.queue_free()
	var rows := AwWeaponArt.weapon_rows("")
	for id: StringName in [&"rifle", &"smg", &"pistol"]:
		var gun := AwWeaponVisual.make(id)
		AwArtDress.apply(gun, rows[id])
		var seq := ReloadSequence.new()
		seq.compose(gun, ReloadSequence.anchors_for(Vector3.ZERO, Vector3(0, 0, -0.3), Vector3(0, 0, -0.6), null, gun.reload.get("anchors", {}), Transform3D.IDENTITY), 30, 0, 0.0)
		var held := 0
		var before_grab := false
		var after_seat := false
		for k in range(1, 400):
			var f := float(k) / 400.0
			if seq.holds_magazine(f):
				held += 1
			elif seq.phase_at(f) in [&"tilt"]:
				before_grab = before_grab or seq.holds_magazine(f)
			elif seq.phase_at(f) in [&"return", &"rest"]:
				after_seat = after_seat or seq.holds_magazine(f)
		suite._check("the %s's sequenced reload has the hand closed on the magazine for a good part of it, open before the grab and after the seat (%d of 399 samples)" % [id, held],
			held >= 80 and not before_grab and not after_seat)


## The rifle's own bolt node rides back with the charging hand and is home again before the reload ends.
func _reload_bolt(rows: Dictionary) -> void:
	var rifle := AwWeaponVisual.make(&"rifle")
	AwArtDress.apply(rifle, rows[&"rifle"])
	var bolt_seq := ReloadSequence.new()
	bolt_seq.charge_always = true
	bolt_seq.compose(rifle, ReloadSequence.anchors_for(Vector3.ZERO, Vector3(0, 0, -0.3), Vector3(0, 0, -0.6), null, rifle.reload.get("anchors", {}), Transform3D.IDENTITY), 30, 30, 0.0)
	var peak := 0.0
	var start_back := bolt_seq.bolt_back(0.0)
	var end_back := bolt_seq.bolt_back(0.999)
	for k in 400:
		peak = maxf(peak, bolt_seq.bolt_back(float(k) / 400.0))
	var still := ReloadSequence.new()
	still.charge_always = false
	still.compose(rifle, ReloadSequence.anchors_for(Vector3.ZERO, Vector3(0, 0, -0.3), Vector3(0, 0, -0.6), null, rifle.reload.get("anchors", {}), Transform3D.IDENTITY), 30, 30, 0.0)
	var still_peak := 0.0
	for k in 400:
		still_peak = maxf(still_peak, still.bolt_back(float(k) / 400.0))
	var model := AwModelCache.instantiate(rifle.model_path) if ResourceLoader.exists(rifle.model_path) else null
	var has_bolt := model != null and model.find_child(String(rifle.bolt_node), true, false) != null and model.find_child(String(rifle.hide_during_reload), true, false) != null
	if model != null:
		model.free()
	suite._check("the rifle's bolt node (%s, %s) is drawn back with the charge and home at both ends (peak %.2f, start %.2f, end %.2f, uncharged %.2f)" % [rifle.bolt_node, has_bolt, peak, start_back, end_back, still_peak],
		has_bolt and rifle.bolt_travel > 0.0 and peak > 0.95 and start_back == 0.0 and end_back == 0.0 and still_peak == 0.0)
	# A magazine with its own surface is a node, never a box carved out of the stock round it.
	for id: StringName in [&"bullpup", &"marksman"]:
		var gun := AwWeaponVisual.make(id)
		AwArtDress.apply(gun, rows[id])
		var body := AwModelCache.instantiate(gun.model_path) if ResourceLoader.exists(gun.model_path) else null
		var own := body != null and body.find_child(String(gun.hide_during_reload), true, false) is MeshInstance3D
		if body != null:
			body.free()
		suite._check("%s's reload takes out the model's own magazine node" % id, own)


## The sniper's empty reload feeds round by round: the support hand travels up the receiver's side to the port, never above the
## sight line and never far in one sample, so no frame shows the hand jump from below the stock to over the scope.
func _sniper_feed(rows: Dictionary) -> void:
	var sniper := AwWeaponVisual.make(&"sniper")
	AwArtDress.apply(sniper, rows[&"sniper"])
	var seq := ReloadSequence.new()
	var anchors := ReloadSequence.anchors_for(Vector3.ZERO, Vector3(0, 0, -0.3), Vector3(0, 0, -0.6), null, sniper.reload.get("anchors", {}), Transform3D.IDENTITY)
	seq.compose(sniper, anchors, 5, 0, 0.0)
	var port: Vector3 = anchors[&"port"]
	var top := -INF
	var step := 0.0
	var last := seq.left_hand(0.0)
	for k in range(1, 601):
		var at := seq.left_hand(float(k) / 600.0)
		step = maxf(step, at.distance_to(last))
		top = maxf(top, at.y - port.y)
		last = at
	suite._check("the sniper's support hand feeds each round up the receiver's side, no higher than 0.05 m over the port and under 0.02 m per 1/600 of the reload (top %.3f m, largest step %.4f m)" % [top, step],
		top <= 0.05 and step < 0.02)


## The sniper cycles its bolt and the shotgun its pump after each shot: home at both ends, fully back between, the hand on the part
## through the stroke and off it at both ends, and only they do.
func _shot_bolt(rows: Dictionary) -> void:
	var sniper := AwWeaponVisual.make(&"sniper")
	AwArtDress.apply(sniper, rows[&"sniper"])
	var shotgun := AwWeaponVisual.make(&"shotgun")
	AwArtDress.apply(shotgun, rows[&"shotgun"])
	var rifle := AwWeaponVisual.make(&"rifle")
	AwArtDress.apply(rifle, rows[&"rifle"])
	var peak := 0.0
	for k in 201:
		peak = maxf(peak, AwViewModel.cycle_back(float(k) / 200.0))
	var ends := AwViewModel.cycle_back(0.0) == 0.0 and AwViewModel.cycle_back(1.0) == 0.0
	suite._check("the sniper's bolt cycles with a handle to reach and the rifle's only slides (%s %.2f s, peak %.2f, ends home %s, handle %s, rifle %s)" % [sniper.cycle_style, sniper.cycle_time, peak, ends, sniper.cycle_at, rifle.cycle_style],
		sniper.cycle_style == &"bolt" and sniper.cycle_time > 0.0 and sniper.bolt_node != &"" and sniper.bolt_travel > 0.0 and sniper.cycle_at != Vector3.ZERO and peak > 0.99 and ends and rifle.cycle_style == &"slide")
	# A pump is held back over the middle of its stroke, long enough that two quarter-second frames in a row see it racked.
	var held := 0
	for k in 201:
		held += 1 if AwViewModel.pump_back(float(k) / 200.0) > 0.95 else 0
	var held_s := float(held) / 200.0 * shotgun.cycle_time
	var pump_ends := AwViewModel.pump_back(0.0) == 0.0 and AwViewModel.pump_back(1.0) == 0.0
	suite._check("the shotgun's pump stays racked back for over a quarter second of its stroke and ends home (%.2f s back of %.2f s, ends home %s)" % [held_s, shotgun.cycle_time, pump_ends],
		shotgun.cycle_style == &"pump" and held_s > 0.25 and pump_ends)
	var pistol := AwWeaponVisual.make(&"pistol")
	AwArtDress.apply(pistol, rows[&"pistol"])
	var slide_peak := 0.0
	var slide_peak_at := 0.0
	for k in 201:
		var back := AwViewModel.slide_back(float(k) / 200.0)
		if back > slide_peak:
			slide_peak = back
			slide_peak_at = float(k) / 200.0
	var slide_ends := AwViewModel.slide_back(0.0) == 0.0 and AwViewModel.slide_back(1.0) == 0.0
	suite._check("the pistol's slide is blown back by the shot, early, and is home at both ends with no cue of its own (%s %.2f s, %.3f m, peak %.2f at %.2f, ends home %s)" % [pistol.cycle_style, pistol.cycle_time, pistol.bolt_travel, slide_peak, slide_peak_at, slide_ends],
		pistol.cycle_style == &"slide" and pistol.bolt_node == &"slide" and pistol.bolt_travel > 0.0 and pistol.cycle_time > 0.0 and pistol.cycle_time <= 0.15
		and slide_peak > 0.99 and slide_peak_at <= 0.3 and slide_ends and not AwViewModel.CYCLE_CUES.has(&"slide"))
	var reach := AwViewModel.cycle_reach(0.5, 0.3)
	suite._check("the shotgun's pump cycles after a shot and the hand is on it mid-stroke, off it at both ends (%s %.2f s, reach %.2f, before %.2f, after %.2f)" % [shotgun.cycle_style, shotgun.cycle_time, reach, AwViewModel.cycle_reach(-0.3, 0.3), AwViewModel.cycle_reach(1.0, 0.3)],
		shotgun.cycle_style == &"pump" and shotgun.cycle_time > 0.0 and shotgun.bolt_node != &"" and shotgun.bolt_travel > 0.0 and reach > 0.99 and AwViewModel.cycle_reach(-0.3, 0.3) == 0.0 and AwViewModel.cycle_reach(1.0, 0.3) == 0.0)


## The spent cases a reload throws are brass-sized, not dinner plates: each row's loose case, at the row's own prop scale
## (the length-derived scale times its `prop_scale`), stays under a real case's length.
func case_sizes() -> void:
	suite._begin("reload cases stay case-sized")
	var native := {&"casing": 0.026, &"shell": 0.07, &"grenade_case": 0.045}
	var limit := {&"casing": 0.05, &"shell": 0.09, &"grenade_case": 0.07}
	var rows := AwWeaponArt.weapon_rows("")
	var big: Array[String] = []
	var checked := 0
	for role: StringName in rows:
		var row: Dictionary = rows[role]
		if row["motion"] != "gun":
			continue
		var art := AwWeaponVisual.make(role)
		AwArtDress.apply(art, row)
		var style := ReloadSequence.style_of(art)
		if style == &"generic" or str(art.reload.get("eject", "spent")) == "none":
			continue
		var kind := StringName(str(art.reload.get("case", "")))
		if kind == &"" and ReloadSequence.PART.get(style) == &"shell":
			kind = &"shell"
		if not native.has(kind):
			continue
		var seq := ReloadSequence.new()
		seq.compose(art, ReloadSequence.anchors_for(Vector3.ZERO, Vector3(0, 0, -0.3), Vector3(0, 0, -0.6), null, art.reload.get("anchors", {}), Transform3D.IDENTITY), 6, 0, 0.0)
		checked += 1
		var size: float = float(native[kind]) * seq.prop_scale
		if size > float(limit[kind]):
			big.append("%s %s %.3f m (scale %.2f)" % [role, kind, size, seq.prop_scale])
	suite._check("a reload's loose case is at most a real case long (%d checked, too big: %s)" % [checked, ", ".join(big)], checked >= 2 and big.is_empty())

	suite._end()
