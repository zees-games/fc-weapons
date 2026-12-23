extends Node

## Every weapon as sold, at the hip and aimed: the two views agree about the optic. A collimated sight (red dot window, dot, lens,
## housing) is shown only when an optic attachment is fitted; without one, aiming looks along the gun's own irons, their line on
## the screen centre. A gun with its own scope is a scope in both views.
## Run: godot --headless --path . res://examples/aw_selftest_optic_views.tscn

const SETTLE := 90
const STEP := 0.02
## The most the sight line's rear and front points may sit off the view axis, degrees.
const LINE_OFF := 0.25
## Guns whose model carries no iron sights at all (the M134 has none): aimed along the written hold, still with no optic.
const NO_SIGHTS := ["minigun"]

var _checks := 0
var _failures := 0


func _ready() -> void:
	print("fc-weapons hip/aim optic self-test")
	AwWeaponPose.breathing = false
	AwAttachmentPack.register_art()
	var rows := AwSpawnProvider.art_rows()
	var camera := Camera3D.new()
	camera.fov = 75.0
	add_child(camera)
	var phantom := PackedStringArray()
	var off := PackedStringArray()
	var guns := 0
	for def in AwSpawnProvider.weapon_defs():
		if not rows.has(def.id):
			continue
		var short := String(def.id).trim_prefix(AwSpawnProvider.id_prefix)
		var art := AwWeaponVisual.make(def.id)
		AwArtDress.apply(art, rows[def.id])
		var view := AwViewModel.new()
		view.show_arms = true
		camera.add_child(view)
		view.equip(art)
		for _i in SETTLE:
			view.advance(STEP)
		await get_tree().process_frame
		var hip := _optic_shown(view)
		view.aim(true)
		for _i in SETTLE:
			view.advance(STEP)
		await get_tree().process_frame
		var aimed := _optic_shown(view)
		guns += 1
		if not hip.is_empty() or not aimed.is_empty() or art.sight_red_dot:
			phantom.append("%s: hip [%s], aimed [%s], built-in red dot %s" % [short, " ".join(hip), " ".join(aimed), art.sight_red_dot])
		var how := "scope" if art.aim_scoped else ("off" if not art.aim_enabled else "irons")
		if art.aim_enabled and not art.aim_scoped and str(rows[def.id].get("motion", "")) not in ["melee", "throw"] and short not in NO_SIGHTS:
			var points := view.sight_points()
			if points.is_empty():
				off.append("%s: no sight line (aims at a written hold)" % short)
				how = "written hold"
			else:
				var worst := maxf(_off_axis(points.rear), _off_axis(points.front))
				how = "irons %.3f deg%s" % [worst, " built" if view._sight != null and view._sight.name != &"OwnSight" else " own"]
				if worst > LINE_OFF:
					off.append("%s: %.2f deg off the screen centre" % [short, worst])
		print("    %s: %s" % [short, how])
		view.free()
	_check("every weapon was equipped (%d)" % guns, guns >= 25)
	_check("no gun shows an optic it does not carry, at the hip or aimed (%d bad)" % phantom.size(), phantom.is_empty(), phantom)
	_check("every unscoped gun's sight line is on the screen centre aimed (%d bad)" % off.size(), off.is_empty(), off)
	print("")
	print("%d checks, %d failed" % [_checks, _failures])
	print("RESULT: %s" % ("PASS" if _failures == 0 else "FAIL"))
	get_tree().quit(0 if _failures == 0 else 1)


## The names of the collimated-sight pieces drawn now.
static func _optic_shown(view: AwViewModel) -> PackedStringArray:
	var shown := PackedStringArray()
	var red := AwViewModel.SightFit.red_of(view._sight) if view._sight != null else null
	if red == null:
		return shown
	for piece: Node in red.get_children():
		if piece is Node3D and (piece as Node3D).is_visible_in_tree():
			shown.append(piece.name)
	return shown


static func _off_axis(point: Vector3) -> float:
	return rad_to_deg(point.angle_to(Vector3.FORWARD))


func _check(label: String, ok: bool, lines: PackedStringArray = PackedStringArray()) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("  %s %s" % ["ok  " if ok else "FAIL", label])
	for line in lines:
		print("      " + line)
