extends Node3D

## Times each AwViewModel stepped-prewarm call for every weapon row, one spare view as the game uses, and prints the slow ones:
##   PREWARM_STEP <role> call <n> stage <s> <ms> ms
## then PREWARM_STEPS_MAX <ms> <role> <stage>. Headless it measures script work only (no GPU upload).
## godot --headless res://examples/aw_prewarm_steps.tscn [-- --over MS]

var over_ms := 10.0
var probe := false


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--over")
	if i >= 0 and i + 1 < args.size():
		over_ms = args[i + 1].to_float()
	probe = args.has("--probe")
	var view := AwViewModel.new()
	view.show_arms = false
	add_child(view)
	var rows := AwWeaponArt.weapon_rows("")
	var worst := 0.0
	var worst_at := ""
	for role: StringName in rows:
		var art := AwWeaponVisual.make(role)
		AwArtDress.apply(art, rows[role])
		var t := Time.get_ticks_usec()
		var began := view.prewarm_begin(art)
		var ms := (Time.get_ticks_usec() - t) / 1000.0
		_report(role, 0, -2, ms)
		if ms > worst:
			worst = ms
			worst_at = "%s begin" % role
		var call := 0
		while began:
			call += 1
			var stage := view._prewarm_stage
			var part: StringName = view._parts_left.front() if not view._parts_left.is_empty() else &""
			if stage == 2 and probe:
				_probe_fit(view, role)
			t = Time.get_ticks_usec()
			var more := view.prewarm_step()
			ms = (Time.get_ticks_usec() - t) / 1000.0
			_report(role, call, stage, ms, part)
			if ms > worst:
				worst = ms
				worst_at = "%s stage %d %s" % [role, stage, part]
			if not more:
				break
	print("PREWARM_STEPS_MAX %.1f %s" % [worst, worst_at])
	get_tree().quit(0)


## [param part] names the reload part a stage -1 call warms (empty for the others).
func _report(role: StringName, call: int, stage: int, ms: float, part: StringName = &"") -> void:
	if ms >= over_ms:
		print("PREWARM_STEP %s call %d stage %d %.1f ms %s" % [role, call, stage, ms, part])


## With --probe: the parts of the sight fit (stage 2) timed one by one, before the stage runs them again.
func _probe_fit(view: AwViewModel, role: StringName) -> void:
	var art := view._art
	var fit := AwViewModel.SightFit
	var t := Time.get_ticks_usec()
	var _rings := AwViewModel.Describe.find_rear_rings(view._weapon)
	var rings := (Time.get_ticks_usec() - t) / 1000.0
	t = Time.get_ticks_usec()
	var faces := fit.IronSight.faces_of(view._weapon, view._holder)
	var gather := (Time.get_ticks_usec() - t) / 1000.0
	t = Time.get_ticks_usec()
	var _marked := fit.marked_line(view._weapon, view._holder, art.model_forward)
	var marked := (Time.get_ticks_usec() - t) / 1000.0
	t = Time.get_ticks_usec()
	var _own := fit.OwnSight._profile(view._weapon, view._holder, art.model_forward.normalized()) if art.sight_own else {}
	var own := (Time.get_ticks_usec() - t) / 1000.0
	t = Time.get_ticks_usec()
	var _iron := fit.IronSight.measure(view._weapon, view._holder, art.model_forward) if art.iron_sight else {}
	var iron := (Time.get_ticks_usec() - t) / 1000.0
	print("PREWARM_FIT %s faces %d aim %s own %s iron %s scoped %s | rings %.1f gather %.1f marked %.1f own %.1f iron %.1f" % [role, faces.size() / 3,
		art.aim_enabled, art.sight_own, art.iron_sight, art.aim_scoped, rings, gather, marked, own, iron])
