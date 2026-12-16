extends RefCounted

## A held gun's charge ball is on the view model's layer like the gun: on the world layer the scope's lens camera
## drew it, enlarged, as a pale blue blob in the lower lens of the Rail Rifle (owner footage 2026-12-14).
## Split out of aw_selftest_fx.gd for file size; reports through the suite's `_check`, inside the section that calls it.

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	var art := AwWeaponArtTable.rifle()
	art.id = &"charge_rifle"
	AwArtDress.apply(art, AwWeaponArt.weapon_rows("").get(art.id, {}))
	var view := AwViewModel.new()
	view.show_arms = false
	suite.add_child(view)
	view.equip(art)
	view.on_charge(0.5)
	var ball := view.charge_fx()
	var want := 1 << (view.view_layer - 1)
	var meshes := 0
	var wrong := 0
	if ball != null:
		for node: Node in ball.find_children("*", "GeometryInstance3D", true, false):
			meshes += 1
			if (node as GeometryInstance3D).layers != want:
				wrong += 1
	suite._check("a held gun's charge ball is drawn on the view layer only (%d meshes, %d off it)" % [meshes, wrong],
		ball != null and meshes > 0 and wrong == 0)
	_baked_glass(view)
	_dark_scoped(view)
	_compact(view)
	_light_on_gun(view)
	_hands_apart(view)
	view.free()
	_pull_unaimed()
	_release_kicks()
	_part_charge_beam()
	_game_rail_class()
	preload("aw_selftest_rail_tether.gd").new(suite).run()


## Charging through the scope, the ball's blue light lit the matte housing round the lens a bright steel-blue ring
## (owner footage 2026-12-14): a scoped view keeps the light off, and the hip view still has it.
func _dark_scoped(view: Node) -> void:
	var ball: Node = view.charge_fx()
	view.set("_aim_fraction", 1.0)
	view.on_charge(1.0)
	ball.advance(0.1)
	var scoped_lit: bool = ball.lit()
	var scoped: bool = view.is_scoped()
	view.set("_aim_fraction", 0.0)
	ball.advance(0.1)
	suite._check("a charging Rail Rifle's light is off through the scope and on at the hip (lit scoped %s, lit at hip %s, scoped %s)"
		% [scoped_lit, ball.lit(), scoped], scoped and not scoped_lit and ball.lit())
	view.on_charge(0.0)


## At full charge the halo was a 24 cm camera-facing disc beside the muzzle and the light reached 3.2 m, washing the
## floor pale blue (and failing the real match's arms gate: hiding the gun changed the lit floor). Judge round 1,
## 2026-12-14: the glow stays a small knot at the muzzle and the light reaches the gun and hands only.
func _compact(view: Node) -> void:
	var ball: Node = view.charge_fx()
	view.on_charge(1.0)
	var halo := 0.0
	var core := 0.0
	var reach := 0.0
	for i in 20:
		ball.advance(0.016)
		halo = maxf(halo, (ball.get("_halo") as Node3D).scale.x)
		core = maxf(core, (ball.get("_ball") as Node3D).scale.x)
		reach = maxf(reach, (ball.get("_light") as OmniLight3D).omni_range)
	suite._check("a full charge's glow is a knot at the muzzle (core %.3f m, halo %.3f m, light %.2f m)" % [core, halo, reach],
		core <= 0.04 and halo <= 0.07 and reach <= 0.9)
	view.on_charge(0.0)


## The Rail Rifle's support hand sat 13 cm ahead of the grip, under the scope (fore_along 0.45): in first person the two hands
## bunched at the receiver and read as one glove, with no hand on the fore-end (judge round 1 blocker, 2026-12-14). The hand
## goes on the body under the barrel, ahead of the scope: a forearm's span from the grip.
func _hands_apart(view: Node) -> void:
	var art: AwWeaponVisual = view.get("_art")
	var r: Dictionary = preload("res://addons/fc_weapons/view/aw_hand_reach.gd").measure(art, view.get("_weapon"), view.get("_holder"))
	var along: float = ((r.fore as Vector3) - (r.grip as Vector3)).dot(art.model_forward.normalized())
	suite._check("the Rail Rifle's support hand is on the fore-end, a forearm ahead of the grip (%.3f m)" % along, along >= 0.18)
	# Taken at the middle of the 11 cm-tall fore-end, the fingers arched over its top as thin ribbons and nothing held it
	# from below (judge round 2, 2026-12-14): the hand cups the underside, in the lower quarter of the body there.
	var under: Dictionary = preload("res://addons/fc_weapons/view/aw_hand_reach.gd").spans_for(art, view.get("_weapon"), view.get("_holder"), art.model_forward.normalized())[0]
	var tall := maxf(float(under.high) - float(under.low), 0.001)
	var up := ((r.fore as Vector3).y - float(under.low)) / tall
	var up_aimed := ((r.fore_aimed as Vector3).y - float(under.low)) / tall
	suite._check("the Rail Rifle's support hand cups the fore-end's underside (%.2f, aimed %.2f of its height)" % [up, up_aimed],
		up >= 0.0 and up <= 0.25 and up_aimed >= 0.0 and up_aimed <= 0.25)
	# Rolled 18 degrees the rifle lay canted up-left in the bottom-right corner (judge round 2); long guns roll a few degrees.
	var roll: float = absf((AwWeaponArt.weapon_rows("").get(art.id, {}).get("view", {}).get("rot", Vector3.ZERO) as Vector3).z)
	suite._check("the Rail Rifle's view is not canted (roll %.0f degrees)" % roll, roll <= 8.0)


## A release at the hip dropped the 6 cm draw in one frame: the gun lunged forward as it fired and swallowed the recoil,
## so the shot showed no kick (judge round 1, 2026-12-14). The draw eases out, and the kick pushes the gun back first.
func _release_kicks() -> void:
	var pose := AwWeaponPose.make()
	pose.set_charge(1.0)
	pose.advance(1.0 / 60.0, Vector2.ZERO, 0.0, true)
	var drawn := pose.offset().origin.z
	pose.set_charge(0.0)
	pose.punch(Vector2(2.6, 0.2))
	var lunge := 0.0
	for i in 6:
		pose.advance(1.0 / 60.0, Vector2.ZERO, 0.0, true)
		lunge = maxf(lunge, drawn - pose.offset().origin.z)
	for i in 120:
		pose.advance(1.0 / 60.0, Vector2.ZERO, 0.0, true)
	var settled := absf(pose.offset(false).origin.z)
	suite._check("a charged shot at the hip kicks back, never lunges forward, then settles (lunge %.4f m, settled %.4f m)" % [lunge, settled],
		lunge < 0.01 and settled < 0.002)


## The charge draw pulled the gun 6 cm toward the eye even fully aimed, so a scope's tube grew to fill the screen:
## aimed, a full charge leaves the gun where it was; at the hip it still draws back.
func _pull_unaimed() -> void:
	var pose := AwWeaponPose.make()
	pose.set_aim(1.0)
	var rest := pose.offset(false).origin
	pose.set_charge(1.0)
	var aimed := pose.offset(false).origin.distance_to(rest)
	var hip_pose := AwWeaponPose.make()
	var hip_rest := hip_pose.offset(false).origin
	hip_pose.set_charge(1.0)
	var hip := hip_pose.offset(false).origin.distance_to(hip_rest)
	suite._check("a full charge moves an aimed gun nowhere and draws a hip gun back (aimed %.4f m, hip %.4f m)" % [aimed, hip],
		aimed < 0.0005 and hip > 0.01)


## The Rail Rifle's model is one mesh whose scope glass is a translucent steel-blue surface ("Glass") inside the housing:
## scoped, the housing's open eye end looked down that glass, a light-blue ring round the overlay's lens (a second scope,
## owner footage 2026-12-14). The style's `baked_glass` names it, and the view model must draw it nowhere.
func _baked_glass(view: Node) -> void:
	var names: Array = AwWeaponArt.weapon_rows("").get(&"charge_rifle", {}).get("view", {}).get("scope", {}).get("baked_glass", ["Glass"])
	var found := 0
	var shown := 0
	for node: Node in view.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var own := mi.mesh.surface_get_material(i)
			if own == null or not names.has(own.resource_name):
				continue
			found += 1
			var active := mi.get_active_material(i) as BaseMaterial3D
			var hidden := active != null and active.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and active.albedo_color.a <= 0.0
			if mi.is_visible_in_tree() and not hidden:
				shown += 1
	suite._check("the Rail Rifle's baked scope glass is not drawn under its housing (%d surfaces, %d shown)" % [found, shown],
		found > 0 and shown == 0)


## Released short of a full draw the Rail Rifle drew a rifle's yellow tracer, from the knees in third person, and in first person
## nothing read as its shot (judge round 2, 2026-12-14): every release draws the blue rail beam, thinner the less it was charged.
func _part_charge_beam() -> void:
	for charge: float in [0.5, 1.0]:
		var fx := AwShotFx.new()
		suite.add_child(fx)
		fx.play_remote(AwWeaponNet.KIND_SHOT, Transform3D(Basis.IDENTITY, Vector3(0.0, 1.5, 0.0)), Vector3.FORWARD, &"charge_rifle", charge)
		var beams := 0
		var ribbon: MeshInstance3D = null
		for entry: Dictionary in fx.get("_live"):
			if entry.get("kind") == &"beam":
				beams += 1
				ribbon = entry.get("node") as MeshInstance3D
		suite._check("a Rail Rifle shot at %.0f%% charge draws the rail beam (%d beam parts)" % [charge * 100.0, beams], beams >= 1)
		# Judge round 4 (2026-12-14): the beam was a 16 cm box, a flat cyan slab a sixth of the screen wide from the eye. It is one ribbon
		# the shader turns to the camera, at most 3 cm wide, whose muzzle end (local y +0.5) is the muzzle.
		var width := ribbon.global_basis.x.length() if ribbon != null else -1.0
		var start := ribbon.global_transform * Vector3(0.0, 0.5, 0.0) if ribbon != null else Vector3.INF
		suite._check("the %.0f%% rail beam is a shader ribbon %.3f m wide (<= 0.03) starting %.3f m from the muzzle" % [charge * 100.0, width,
				start.distance_to(Vector3(0.0, 1.5, 0.0))],
			ribbon != null and ribbon.material_override is ShaderMaterial and width > 0.0 and width <= 0.0301
				and start.distance_to(Vector3(0.0, 1.5, 0.0)) < 0.01)
		# Judge round 4: the beam lived 0.24-0.4 s, fading from the first frame, and fell between the frames a player sees.
		# It now holds solid for 40% of its life: at 0.3 s it is still solid and at 0.5 s still drawn (charge 50% and 100%).
		var solid := -1.0
		var drawn := -1.0
		if ribbon != null:
			for i in 50:
				fx.advance(0.01)
				if i == 29:
					solid = ribbon.transparency if is_instance_valid(ribbon) else 1.0
			drawn = ribbon.transparency if is_instance_valid(ribbon) else 1.0
		suite._check("the %.0f%% rail beam stays on screen (transparency %.2f at 0.3 s, %.2f at 0.5 s)" % [charge * 100.0, solid, drawn],
			solid >= 0.0 and solid <= 0.05 and drawn >= 0.0 and drawn <= 0.9)
		fx.free()


## The ball's light had no cull mask: on the view model it lit the floor and walls under the barrel, a pale blue ellipse
## that moved with the gun (judge round 3, 2026-12-14). A held gun's charge light lights the view layer (gun, hands) only.
func _light_on_gun(view: Node) -> void:
	var ball: Node = view.charge_fx()
	var light := ball.get("_light") as OmniLight3D
	var want := 1 << (int(view.get("view_layer")) - 1)
	suite._check("a held gun's charge light lights the view layer only (mask %d, want %d)" % [light.light_cull_mask if light != null else -1, want],
		light != null and light.light_cull_mask == want)
	# A reload tipped the rifle's lit side away from the key light and it went near-black for those frames (FC judge
	# 2026-12-16): a weaker fill along the view lights whatever side faces the eye, on the view layer only.
	var fill := view.get_node_or_null("ViewFill") as DirectionalLight3D
	var key := view.get_node_or_null("ViewLight") as DirectionalLight3D
	var along := fill.transform.basis.z.dot(Vector3.BACK) if fill != null else 0.0
	suite._check("the view model's fill light faces the eye, lights the view layer only and stays under the key (along %.2f)" % along,
		fill != null and key != null and fill.light_cull_mask == want and along > 0.9
		and fill.light_energy > 0.0 and fill.light_energy < key.light_energy)


## The game sets charge_rifle's sound class to &"rail" (AwWeaponPack.SOUND_CLASSES), not &"charge": the shot code tested for
## &"charge" only, so in a real match every release drew a rifle's yellow tracer and no beam, and the flash table had no row
## for the class the selftest saw (judge round 3, 2026-12-14). Both names draw the beam and the rail flash.
func _game_rail_class() -> void:
	var before := AwWeaponSound.class_for(&"charge_rifle", AwWeaponNet.kind_name(AwWeaponNet.KIND_SHOT))
	AwWeaponSound.set_class(&"charge_rifle", &"rail")
	var fx := AwShotFx.new()
	suite.add_child(fx)
	fx.play_remote(AwWeaponNet.KIND_SHOT, Transform3D(Basis.IDENTITY, Vector3(0.0, 1.5, 0.0)), Vector3.FORWARD, &"charge_rifle", 1.0)
	var beams := 0
	for entry: Dictionary in fx.get("_live"):
		beams += 1 if entry.get("kind") == &"beam" else 0
	fx.free()
	AwWeaponSound.set_class(&"charge_rifle", &"")
	var flash: Dictionary = preload("res://addons/fc_weapons/view/aw_shot_fx_flash.gd").FLASH
	suite._check("with the game's &\"rail\" class a Rail Rifle shot draws the rail beam (%d beam parts, class was %s)" % [beams, before],
		beams >= 1)
	suite._check("the flash table has a row for both Rail Rifle classes (charge %s, rail %s)" % [flash.has(AwWeaponSound.CHARGE), flash.has(&"rail")],
		flash.has(AwWeaponSound.CHARGE) and flash.has(&"rail"))
