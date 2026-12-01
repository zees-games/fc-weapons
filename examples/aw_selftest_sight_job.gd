extends RefCounted

## The stepped prewarm (loader-thread model read, sliced stages, warmed parts), the own-sight sweep job against the one-call
## sweep and the built sight's measure job (`cl_sight_job`) against the one-call measure; split out of aw_selftest_sight.gd for file size. Reports through the suite's `_check`.

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	stepped_prewarm()
	own_sight_job()
	iron_sight_job()


## A weapon prewarmed a stage at a time ends dropped again, in as many calls as it has stages.
func stepped_prewarm() -> void:
	var view := AwViewModel.new()
	view.show_arms = false
	suite.add_child(view)
	var rows := AwWeaponArt.weapon_rows("")
	var role: StringName = &""
	for r: StringName in rows:
		if rows[r]["motion"] == "gun":
			role = r
			break
	var art := AwWeaponVisual.make(role)
	AwArtDress.apply(art, rows[role])
	var spans: Dictionary = AwViewModel.HandReach._span_cache
	for key: String in spans.keys():
		if key.begins_with("%s|" % art.id):
			spans.erase(key)
	var before := spans.size()
	var ready := [0]
	view.model_ready.connect(func(_id: StringName, _node: Node3D) -> void: ready[0] += 1)
	var steps := 0
	var parts_cold := not AwViewModel._parts_warmed
	var part_steps := AwViewModel.WARM_KINDS.size() + AwViewModel.ReloadParts.part_names().size() if parts_cold else 0
	# Cold, so the model is read on a loader thread first (where they run beside the frame); the head runs in the step that finds it read.
	AwModelCache._scenes.erase(art.model_path)
	var began := view.prewarm_begin(art)
	var off_frame := view._prewarm_stage == AwViewModel.LOAD_STAGE and view.weapon_node() == null
	var polls := 0
	while began and view._prewarm_stage == AwViewModel.LOAD_STAGE and view.prewarm_step():
		polls += 1
	var weapon_loaded := view.weapon_node() != null
	suite._check("stepped prewarm reads a cold model on a loader thread, the head in a later step (%d polls)" % polls,
		off_frame == GSLoadBudget.loader_threads_usable() and AwModelCache._scenes.has(art.model_path) and weapon_loaded)
	while began and view.prewarm_step():
		steps += 1
	view.queue_free()
	suite._check("stepped prewarm loads the model, then runs %d stages and drops the weapon" % AwViewModel.EQUIP_STAGES, began and weapon_loaded and steps >= AwViewModel.EQUIP_STAGES - 1 + part_steps and view.weapon_node() == null)
	suite._check("stepped prewarm leaves every reload part warmed (one a step when cold: %d)" % part_steps, AwViewModel._parts_warmed and view._parts_left.is_empty() and view._kinds_held.is_empty())
	var warmed := spans.size()
	var hot := AwViewModel.new()
	hot.show_arms = false
	suite.add_child(hot)
	var _r := hot.equip(art)
	hot.queue_free()
	suite._check("stepped prewarm warms what equip reads, as prewarm does (model_ready %d, hand spans %d -> %d, equip adds %d)" % [ready[0], before, warmed, spans.size() - warmed], ready[0] == 1 and warmed > before and spans.size() == warmed)


## The own-sight sweep stepped in slices of a microsecond finds what the one-call sweep finds, on every own-sight model.
func own_sight_job() -> void:
	var own := AwViewModel.SightFit.OwnSight
	var rows := AwWeaponArt.weapon_rows("")
	var space := Node3D.new()
	suite.add_child(space)
	var models := 0
	var most := 0
	var differ: Array[StringName] = []
	for role: StringName in rows:
		var art := AwWeaponVisual.make(role)
		AwArtDress.apply(art, rows[role])
		if not art.sight_own or not art.has_model():
			continue
		var model := AwModelCache.instantiate(art.model_path)
		if model == null:
			continue
		space.add_child(model)
		var f := art.model_forward.normalized()
		var job: RefCounted = own.Job.new(own.IronSight.faces_of(model, space), f)
		var calls := 1
		while not job.step(1):
			calls += 1
		most = maxi(most, calls)
		if job.result != own._profile(model, space, f):
			differ.append(role)
		models += 1
		model.free()
	space.free()
	suite._check("own-sight sweep stepped (up to %d calls) equals the one-call sweep on %d models (differ: %s)" % [most, models, str(differ)],
		models > 0 and most > 1 and differ.is_empty())


## The built ring and post's line measured by the stepped job (`cl_sight_job` on, slices of a microsecond) fits the same line,
## aim hold and ring as the one-call measure (`cl_sight_job` off) on every iron-sight model, in one process.
func iron_sight_job() -> void:
	var fit := AwViewModel.SightFit
	if fit.GSWeaponApi.LEVEL < fit.IRON_JOB_LEVEL:
		suite._check("iron-sight job skipped: gs-weapon %d has no measure_job" % fit.GSWeaponApi.LEVEL, true)
		return
	var was: bool = fit.sight_job
	var rows := AwWeaponArt.weapon_rows("")
	var space := Node3D.new()
	suite.add_child(space)
	var roles := 0
	var jobs := 0
	var most := 0
	var differ: Array[StringName] = []
	for role: StringName in rows:
		var art := AwWeaponVisual.make(role)
		AwArtDress.apply(art, rows[role])
		if not art.iron_sight or not art.aim_enabled or art.aim_scoped or not art.has_model():
			continue
		var model := AwModelCache.instantiate(art.model_path)
		if model == null:
			continue
		space.add_child(model)
		roles += 1
		fit._lines.clear()
		fit.sight_job = false
		var once: Dictionary = fit.fit(art, model, space, {}, 0.1, 0.0)
		fit._lines.clear()
		fit.sight_job = true
		var job: RefCounted = fit.iron_job(art, model, space)
		if job != null:
			jobs += 1
			var calls := 1
			while not job.step(1):
				calls += 1
			most = maxi(most, calls)
			fit.iron_store(art, model, space, job)
		var stepped: Dictionary = fit.fit(art, model, space, {}, 0.1, 0.0)
		if once.get("line", {}) != stepped.get("line", {}) or once.get("aim", Transform3D()) != stepped.get("aim", Transform3D()) or (once.get("sight") == null) != (stepped.get("sight") == null):
			differ.append(role)
		for fitted: Dictionary in [once, stepped]:
			if fitted.get("sight") != null:
				(fitted.sight as Node).free()
		model.free()
	fit._lines.clear()
	fit.sight_job = was
	space.free()
	suite._check("iron-sight measure stepped (%d jobs, up to %d calls) fits the one-call line and aim on %d roles (differ: %s)" % [jobs, most, roles, str(differ)],
		roles > 0 and jobs > 0 and most > 1 and differ.is_empty())
