extends RefCounted

## The suite's hands-lens and sprint-exit section (fc-fp-gun-scale-1, fc-sprint-exit-pop-1); split out of aw_selftest.gd for file size.
## Reports through the suite's `_begin`, `_check` and `_end`.

const STEP := 1.0 / 60.0
## The most a wall response may move the gun in one 60 fps frame when the body is stopped dead: the pop it replaced was 0.08 m.
const MAX_STEP_M := 0.02
## How much nearer the centre the margin draws the launcher's hand: the hand seats on the fore-end's own section now, which
## leaves the margin 0.009 m of lateral room where the whole-gun half width left 0.02 (vm-hands, FC footage 2026-12-17).
const GL_MARGIN_SHIFT := 0.008

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._begin("a hands lens keeps moves on screen and a stop does not pop the gun")
	_menu_lens()
	_move_share()
	_turn()
	_sprint_share()
	_stop_dead()
	_support_in_view()
	suite._end()


## The menu's default viewmodel_fov draws the holds at the rules' hands lens (the reference hip lens, 51 degrees vertical),
## wider settings wider; rules with `hands_fov` 0 give back the 90-degree lens the poses were first written under, and new
## rules re-derive a lens taken from the menu. Read as a real 42-degree lens with the hip place written for 90 it magnified
## every gun about twice, grip and hand off screen (fc-vm-lens-fov-1); the hip place is now fitted under the lens drawn.
func _menu_lens() -> void:
	var view := AwViewModel.new()
	view.set_hands_fov_at_4_3(AwViewModel.SETTING_AUTHORED)
	var tuned := view.hands_fov
	view.set_hands_fov_at_4_3(68.0)
	var wide := view.hands_fov
	view.set_hands_fov_at_4_3(40.0)
	var narrow := view.hands_fov
	view.set_hands_fov_at_4_3(AwViewModel.SETTING_AUTHORED)
	var old := AwAdsRules.new()
	var _set := old.set_value(&"", "hands_fov", 0.0)
	view.ads_rules = old
	var reference := view.hands_fov
	view.free()
	suite._check("menu lens: default setting draws at the rules' hands lens (%.2f, want %.2f), 68 wider (%.2f), 40 narrower (%.2f), hands_fov 0 rules at the reference lens (%.2f)" % [tuned, AwAdsRules.default_hands_fov(), wide, narrow, reference],
		absf(tuned - AwAdsRules.default_hands_fov()) < 0.01 and absf(AwAdsRules.default_hands_fov() - 51.0) < 0.01 and wide > tuned + 5.0 and narrow < tuned - 5.0 and absf(reference - AwViewModel.REFERENCE_FOV) < 0.01)


## Full depth compensation keeps every move; drawn near under a 54-degree (4:3) viewmodel lens a move is cut by the lens's size.
func _move_share() -> void:
	var cam := Camera3D.new()
	cam.fov = 75.0
	var view := AwViewModel.new()
	cam.add_child(view)
	view.hands_fov = GSViewLens.vertical_from_horizontal_4_3(54.0)
	view.hands_depth_comp = 1.0
	var full := view.lens_move_share()
	view.hands_depth_comp = 0.0
	var near := view.lens_move_share()
	var size := GSViewLens.lens_scale(AwViewModel.REFERENCE_FOV, view.hands_fov)
	view.hands_fov = 90.0
	var plain := view.lens_move_share()
	cam.free()
	suite._check("move share: 1 with full depth comp (%.3f), 1/size drawn near (%.3f, size %.2f), 1 at the reference lens (%.3f)" % [full, near, size, plain],
		is_equal_approx(full, 1.0) and absf(near - 1.0 / size) < 0.001 and is_equal_approx(plain, 1.0))


func _turn() -> void:
	var a := deg_to_rad(30.0)
	var kept := AwWeaponPose.lens_turn(a, 1.0)
	var cut := AwWeaponPose.lens_turn(a, 0.4)
	suite._check("a turn under a 2.5x lens keeps its on-screen swing (sin %.3f = 0.4 * %.3f), none under no lens" % [sin(cut), sin(a)],
		is_equal_approx(kept, a) and absf(sin(cut) - 0.4 * sin(a)) < 0.0001)


## A full sprint under share 0.4 moves the gun 0.4 as far on every axis, as full depth compensation drew it.
func _sprint_share() -> void:
	var pose := AwWeaponPose.make()
	pose.tunables.sprint_offset = Vector3(0.2, -0.1, 0.05)
	pose.set_sprint(1.0)
	var whole := pose.offset().origin
	pose.lens_share = 0.4
	var cut := pose.offset().origin
	suite._check("a sprint under share 0.4 moves %s against %s whole" % [str(cut), str(whole)],
		cut.is_equal_approx(0.4 * whole) and not whole.is_zero_approx())


## Sprinting into a body that stops the carrier dead (7 m/s to 0 in one tick) eases the response from push-back to nudge.
func _stop_dead() -> void:
	var wall := AwWallSlam.new()
	var prev := Vector3.ZERO
	var worst := 0.0
	var worst_at := -1
	for i in 90:
		wall.aim_at(Vector3(0.0, 0.0, 1.0), 7.0 if i < 45 else 0.0)
		wall.step(0.12, STEP)
		var now := wall.offset(1.0, 1.0).origin
		if i > 0 and i >= 30:
			var moved := (now - prev).length()
			if moved > worst:
				worst = moved
				worst_at = i
		prev = now
	suite._check("stopped dead against a wall the gun moves at most %.3f m a frame (%.4f at frame %d)" % [MAX_STEP_M, worst, worst_at], worst <= MAX_STEP_M)


## At the hip the support hand's target is drawn above the screen's bottom by `support_screen_margin`, and on a gun wider than a
## hand wraps it sits on the flank facing the camera: the grenade launcher's fore-end hold under its drum was hidden and cut by
## the frame, and only the grip hand showed (FC judge). Margin 0 is the old placement; a narrow rifle keeps its hold. The launcher is
## measured at that old hold under its drum ([constant UNDER_DRUM]): its row now holds the foregrip, in view without the margin.
func _support_in_view() -> void:
	var at := {}
	for id: StringName in [&"grenade_launcher", &"rifle"]:
		for margin: float in [0.0, 0.18]:
			at["%s@%.2f" % [id, margin]] = _support_on_screen(id, margin, 75.0, {}, {}, UNDER_DRUM if id == &"grenade_launcher" else {})
	var gl_old: Vector2 = at["grenade_launcher@0.00"]
	var gl_new: Vector2 = at["grenade_launcher@0.18"]
	var rifle_old: Vector2 = at["rifle@0.00"]
	var rifle_new: Vector2 = at["rifle@0.18"]
	suite._check("the hip support hand is drawn in view, on a wide gun's camera-facing flank (%s: want y <= 0.821, the grenade launcher's %.3f nearer the centre than its old hold, the rifle's unchanged)" % [at, GL_MARGIN_SHIFT],
		gl_new.y <= 0.821 and gl_new.x <= gl_old.x - GL_MARGIN_SHIFT and gl_old.y > 0.821 and rifle_new.y <= 0.821 and rifle_new.distance_to(rifle_old) < 0.002)
	_support_in_game_lens()
	_support_long_guns()
	_launcher_fill()
	_launcher_tone()
	_launcher_support()
	_launcher_flash()


## Under the game's own camera (83.6 degrees vertical) and the row's hip place, the grenade launcher's support target is
## in frame unlifted and its grip hand above the screen's bottom: fitted at the long guns' place, its short body was drawn
## so near that the grip hand was cut by the frame and the drum and fore-end hand sat at its edge (FC judge, every map).
func _support_in_game_lens() -> void:
	var fore := _support_on_screen(&"grenade_launcher", 0.0, GAME_FOV, {}, AwWeaponArt.wall_row(&"grenade_launcher"))
	var grip := _last_grip
	suite._check("grenade launcher at the hip under the game's %.1f-degree camera: support target %s unlifted (want y <= 0.8), grip hand %s (want y <= 0.95: the palm in frame)" % [GAME_FOV, fore, grip],
		fore.y <= 0.8 and grip.y <= 0.95 and fore.x < 1.0 and grip.x < 1.0)


## Under the game's camera the rifle, LMG and SMG support hands land on screen with room for the hand round them (FC judge
## refill B: "no support hand" on all three). The hand's occlusion behind the handguard is people_selftest's check.
func _support_long_guns() -> void:
	var at := {}
	var ok := true
	for id: StringName in [&"rifle", &"lmg", &"smg"]:
		var p := _support_on_screen(id, 0.18, GAME_FOV)
		at[id] = p
		ok = ok and p.x > 0.05 and p.x < 0.95 and p.y > 0.05 and p.y < 0.9
	suite._check("rifle, LMG and SMG support hands are drawn on screen at the hip under the game's camera (%s: want 0.05 to 0.95 across, 0.05 to 0.9 down)" % [at], ok)


## The game's camera: 100 degrees across at 4:3.
const GAME_FOV := 83.6
## The grip hand's target from the last [method _support_on_screen], on the same screen.
var _last_grip := Vector2.ZERO


## The support hand's target drawn on a 4:3 screen (0 to 1, from the top left) for [param id] at the hip under a [param fov]-degree camera,
## its view row merged with [param view_over] and drawn under rules holding [param ads_over] as its def row (none: no rules).
func _support_on_screen(id: StringName, margin: float, fov := 75.0, view_over := {}, ads_over := {}, row_over := {}) -> Vector2:
	var cam := Camera3D.new()
	cam.fov = fov
	suite.add_child(cam)
	var view := AwViewModel.new()
	view.show_arms = false
	view.support_screen_margin = margin
	cam.add_child(view)
	var art := AwWeaponVisual.make(id)
	var row: Dictionary = (AwWeaponArt.weapon_rows("")[id] as Dictionary).duplicate(true)
	(row["view"] as Dictionary).merge(view_over, true)
	row.merge(row_over, true)
	AwArtDress.apply(art, row)
	if not ads_over.is_empty():
		var rules := AwAdsRules.new()
		rules.set_def_row(id, ads_over)
		view.ads_rules = rules
	view.equip(art)
	var seen := [Vector3.INF, Vector3.INF]
	view.hands_reached.connect(func(_a: Node3D, g: Vector3, fore: Vector3, _p: StringName) -> void:
		seen[0] = fore
		seen[1] = g)
	for _i in 30:
		view.advance(STEP)
	var p: Vector3 = view.transform * view._animated.transform * (seen[0] as Vector3)
	var t := tan(deg_to_rad(cam.fov) * 0.5)
	var depth := maxf(-p.z, 0.001)
	var gp: Vector3 = view.transform * view._animated.transform * (seen[1] as Vector3)
	var gd := maxf(-gp.z, 0.001)
	_last_grip = Vector2(0.5 + 0.5 * gp.x / gd / (t * 4.0 / 3.0), 0.5 - 0.5 * gp.y / gd / t)
	cam.queue_free()
	return Vector2(0.5 + 0.5 * p.x / depth / (t * 4.0 / 3.0), 0.5 - 0.5 * p.y / depth / t)


## The grenade launcher's hip box through the hands' lens the rules name, as the hip band measures it: its drum and side box
## run off the right edge, so its drawn width is the screen it covers (at the old place 0.43 wide and 0.27 of the screen).
func _launcher_fill() -> void:
	var HB := preload("aw_selftest_hip_band.gd")
	var rules := AwAdsRules.new()
	rules.set_def_row(&"grenade_launcher", AwWeaponArt.wall_row(&"grenade_launcher"))
	var fov := rules.hands_fov()
	var depth := -maxf((tan(deg_to_rad(90.0) * 0.5) / tan(deg_to_rad(fov) * 0.5) - 1.0) * 0.55, -0.1)
	var art := AwWeaponVisual.make(&"grenade_launcher")
	AwArtDress.apply(art, AwWeaponArt.row_of(&"grenade_launcher"))
	var sized: AwWeaponVisual = preload("res://addons/fc_weapons/view/aw_hip_hold.gd").sized(art, rules, depth, fov)
	var rect: Rect2 = HB.screen_box(sized, AwModelCache.bounds(art.model_path), fov, depth)
	suite._check("grenade launcher at the hip covers at most %.2f of the screen's width and %.2f of its area (got %.3f wide, %.3f of the area)" % [LAUNCHER_WIDE, LAUNCHER_AREA, rect.size.x, rect.get_area()],
		rect.size.x <= LAUNCHER_WIDE and rect.get_area() <= LAUNCHER_AREA)


## The grenade launcher's old support socket, under its drum: the hold the margin above was made for.
const UNDER_DRUM := {"support_grip": Vector3(0.0, -0.06, -0.2)}
const LAUNCHER_WIDE := 0.37
const LAUNCHER_AREA := 0.2


## The launcher's receiver atlas is dark and even: baked at 0.33 mean with a 0.14 spread over a metallic map, it reflected the sky
## as a pale blue checker, read as placeholder art (judge 2026-12-11). The park colour the art was built for is 0.10.
func _launcher_tone() -> void:
	var image := Image.load_from_file(ProjectSettings.globalize_path(LAUNCHER_ATLAS))
	var sum := 0.0
	var sq := 0.0
	var count := 0
	if image != null and not image.is_empty():
		for y in range(0, image.get_height(), 4):
			for x in range(0, image.get_width(), 4):
				var lum := image.get_pixel(x, y).get_luminance()
				sum += lum
				sq += lum * lum
				count += 1
	var mean := sum / maxf(1.0, count)
	var spread := sqrt(maxf(0.0, sq / maxf(1.0, count) - mean * mean))
	suite._check("grenade launcher receiver atlas is dark and even (mean %.3f <= %.2f, spread %.3f <= %.2f)" % [mean, LAUNCHER_TONE, spread, LAUNCHER_SPREAD],
		count > 0 and mean <= LAUNCHER_TONE and spread <= LAUNCHER_SPREAD)


## A launcher's first-person flash is drawn no bigger than a shotgun's: its four petals were 14 cm wide half a metre from the eye
## and its light 5.5, a cream disc over the sight that blew the receiver out (judge 2026-12-11).
func _launcher_flash() -> void:
	var fx := AwShotFx.new()
	fx.first_person = true
	fx.sounds = false
	fx.binbun_flash = false
	suite.add_child(fx)
	fx._flash(Transform3D(Basis(), Vector3(0.0, 1.0, -0.5)), 1.4, AwWeaponSound.LAUNCHER, &"grenade_launcher", true)
	var wide := 0.0
	var energy := 0.0
	for one: Dictionary in fx._live:
		var node := AwShotFx._node_of(one)
		if one.get("kind") == &"petal" and node != null:
			wide = maxf(wide, node.global_transform.basis.x.length())
		energy = maxf(energy, float(one.get("energy", 0.0)))
	suite._check("a launcher's first-person flash petals are no wider than a shotgun's and its light no stronger (%.3f m, %.2f)" % [wide, energy],
		wide > 0.0 and wide <= 0.0801 and energy > 0.0 and energy <= 3.301)
	fx.queue_free()


## The launcher's support hand holds its fore-end, ahead of the cylinder: under the drum it held a turning part with its fingers open
## round nothing (judge 2026-12-11). The socket sits in the barrel group's bounds (handguard and foregrip), past the drum's front face.
func _launcher_support() -> void:
	var art := AwWeaponVisual.make(&"grenade_launcher")
	AwArtDress.apply(art, AwWeaponArt.row_of(&"grenade_launcher"))
	var scene := load(art.model_path) as PackedScene
	var model := scene.instantiate() as Node3D if scene != null else null
	var drum := AABB()
	var fore := AABB()
	if model != null:
		var parts := {}
		for child: Node in model.find_children("*", "MeshInstance3D", true, false):
			parts[child.name] = preload("res://addons/fc_weapons/view/aw_hand_reach.gd").bounds_in(model, child)
		drum = parts.get(&"cylinder", AABB())
		fore = parts.get(&"barrel", AABB())
		model.free()
	var at: Vector3 = art.support_grip
	suite._check("grenade launcher's support hand holds the fore-end ahead of the cylinder (socket z %.3f, drum front %.3f, fore-end %s)" % [at.z, drum.position.z, fore],
		drum.size != Vector3.ZERO and fore.size != Vector3.ZERO and at.z < drum.position.z and fore.grow(0.005).has_point(at))


const LAUNCHER_ATLAS := "res://addons/fc_weapons/assets/models/grenade_launcher_0.jpg"
const LAUNCHER_TONE := 0.2
const LAUNCHER_SPREAD := 0.08
