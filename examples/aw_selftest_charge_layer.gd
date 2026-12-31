extends RefCounted

## A held gun's charge ball is on the view model's layer like the gun: on the world layer the scope's lens camera draws it
## enlarged, a pale blue blob in the Rail Rifle's lower lens.
## Split out of aw_selftest_fx.gd for file size; reports through the suite's `_check`, inside the section that calls it.

const IronSight := preload("res://addons/gs_weapon/view/gs_weapon_iron_sight.gd")

const IronSight := preload("res://addons/gs_weapon/view/gs_weapon_iron_sight.gd")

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
	_strain_and_whine(view)
	view.free()
	_pull_unaimed()
	_release_kicks()
	_part_charge_beam()
	_game_rail_class()
	preload("aw_selftest_rail_tether.gd").new(suite).run()


## Holding the trigger: the charge whines and stops, and the gun trembles harder the nearer it is to letting go.
func _strain_and_whine(view: Node) -> void:
	var ball: Node = view.charge_fx()
	view.on_charge(0.6)
	var sounding: bool = ball.whining()
	view.on_charge(0.0)
	suite._check("a charging Rail Rifle whines and stops on release (charging %s, after %s)" % [sounding, ball.whining()],
		sounding and not ball.whining())
	var stream := AwWeaponSound.charge_whine() as AudioStreamWAV
	suite._check("the charge whine loops", stream != null and stream.loop_mode == AudioStreamWAV.LOOP_FORWARD)
	var pose := AwWeaponPose.new()
	var still := _shake_over(pose, 0.0)
	var mild := _shake_over(pose, 0.4)
	var hard := _shake_over(pose, 1.0)
	suite._check("an idle gun does not tremble and a held charge trembles harder toward the hold limit (%.4f, %.4f, %.4f m)"
		% [still, mild, hard], still == 0.0 and mild > 0.0 and hard > mild * 2.0)
	var def := AwWeaponPack.charge_rifle()
	suite._check("the Rail Rifle ships with no hold limit", float(def.params.get(&"charge_max_hold_sec", -1.0)) == 0.0)


## The furthest the strain moves the gun over a second at `strain`.
func _shake_over(pose: AwWeaponPose, strain: float) -> float:
	pose.set_strain(strain)
	var far := 0.0
	for i in 60:
		pose.advance(1.0 / 60.0, Vector2.ZERO, 0.0, true)
		far = maxf(far, pose.strain_shake().length())
	return far


## Charging through the scope, the ball's blue light would ring the matte housing round the lens bright steel-blue: a
## scoped view keeps the light off, and the hip view still has it.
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


## At full charge a 24 cm camera-facing halo disc and a 3.2 m light wash the floor pale blue (and fail the real match's
## arms gate, as hiding the gun changes the lit floor): the glow stays a small knot at the muzzle and the light reaches the
## gun and hands only.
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


## A support hand 13 cm ahead of the grip, under the scope (fore_along 0.45), bunches the two hands at the receiver into one
## glove in first person. The hand goes on the body under the barrel, ahead of the scope: a forearm's span from the grip.
func _hands_apart(view: Node) -> void:
	var art: AwWeaponVisual = view.get("_art")
	var r: Dictionary = preload("res://addons/fc_weapons/view/aw_hand_reach.gd").measure(art, view.get("_weapon"), view.get("_holder"))
	var along: float = ((r.fore as Vector3) - (r.grip as Vector3)).dot(art.model_forward.normalized())
	suite._check("the Rail Rifle's support hand is on the fore-end, a forearm ahead of the grip (%.3f m)" % along, along >= 0.18)
	# At the middle of the 11 cm-tall fore-end the fingers arch over its top as thin ribbons with nothing held from below:
	# the hand cups the underside, in the lower quarter of the body there.
	var under: Dictionary = IronSight.spans(IronSight.faces_of(view.get("_weapon"), view.get("_holder")), art.model_forward.normalized(), [art.fore_along, 0.30])[0]
	var tall := maxf(float(under.high) - float(under.low), 0.001)
	var up := ((r.fore as Vector3).y - float(under.low)) / tall
	var up_aimed := ((r.fore_aimed as Vector3).y - float(under.low)) / tall
	suite._check("the Rail Rifle's support hand cups the fore-end's underside (%.2f, aimed %.2f of its height)" % [up, up_aimed],
		up >= 0.0 and up <= 0.25 and up_aimed >= 0.0 and up_aimed <= 0.25)
	# Rolled 18 degrees the rifle lay canted up-left in the bottom-right corner (judge round 2); long guns roll a few degrees.
	var roll: float = absf((AwWeaponArt.weapon_rows("").get(art.id, {}).get("view", {}).get("rot", Vector3.ZERO) as Vector3).z)
	suite._check("the Rail Rifle's view is not canted (roll %.0f degrees)" % roll, roll <= 8.0)


## A release at the hip that drops the 6 cm draw in one frame lunges the gun forward and swallows the recoil. The draw
## eases out, and the kick pushes the gun back first.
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


## The Rail Rifle is one mesh with a translucent "Glass" surface in the scope housing: scoped, the open eye end looks down
## it, a light-blue ring round the overlay's lens (a second scope). The style's `baked_glass` names it, and the view
## model must draw it nowhere.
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


## Released short of a full draw, a rifle's yellow tracer (from the knees in third person) does not read as the Rail
## Rifle's shot: every release draws the blue rail beam, thinner the less it was charged.
func _part_charge_beam() -> void:
	for charge: float in [0.5, 1.0]:
		var fx := AwShotFx.new()
		suite.add_child(fx)
		fx.play_remote(AwWeaponNet.KIND_SHOT, Transform3D(Basis.IDENTITY, Vector3(0.0, 1.5, 0.0)), Vector3.FORWARD, &"charge_rifle", charge)
		var parts := fx.shown_nodes(AwShotFx._rail_mat())
		var beams := parts.size()
		var ribbon: MeshInstance3D = parts.back() if beams > 0 else null
		suite._check("a Rail Rifle shot at %.0f%% charge draws the rail beam (%d beam parts)" % [charge * 100.0, beams], beams >= 1)
		# A 16 cm box beam is a flat cyan slab a sixth of the screen wide from the eye. The beam is one ribbon the shader turns
		# to the camera, at most 3 cm wide, whose muzzle end (local y +0.5) is the muzzle.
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


## Without a cull mask the ball's light, on the view model, lights the floor and walls under the barrel as a pale blue
## ellipse that moves with the gun. A held gun's charge light lights the view layer (gun, hands) only.
func _light_on_gun(view: Node) -> void:
	var ball: Node = view.charge_fx()
	var light := ball.get("_light") as OmniLight3D
	var want := 1 << (int(view.get("view_layer")) - 1)
	suite._check("a held gun's charge light lights the view layer only (mask %d, want %d)" % [light.light_cull_mask if light != null else -1, want],
		light != null and light.light_cull_mask == want)
	# A reload tips the rifle's lit side away from the key light and it goes near-black: a weaker fill along the view lights
	# whatever side faces the eye, on the view layer only.
	var fill := view.get_node_or_null("ViewFill") as DirectionalLight3D
	var key := view.get_node_or_null("ViewLight") as DirectionalLight3D
	var along := fill.transform.basis.z.dot(Vector3.BACK) if fill != null else 0.0
	suite._check("the view model's fill light faces the eye, lights the view layer only and stays under the key (along %.2f)" % along,
		fill != null and key != null and fill.light_cull_mask == want and along > 0.9
		and fill.light_energy > 0.0 and fill.light_energy < key.light_energy)
	_spare_keeps_lights(view, key, fill, want)


## A second view model (a game's spare hands) takes the world's suns off the view layer, and must leave the first one's
## key and fill alone: it took them too, and every gun but the last-built one was drawn by the map's blue ambient only.
func _spare_keeps_lights(view: Node, key: DirectionalLight3D, fill: DirectionalLight3D, want: int) -> void:
	var sun := DirectionalLight3D.new()
	suite.add_child(sun)
	var spare := AwViewModel.new()
	spare.show_arms = false
	view.get_parent().add_child(spare)
	spare.call("_keep_world_lights_off_view")
	suite._check("a second view model keeps the first one's key and fill (masks %d, %d) and takes the view layer off the sun" % [
			key.light_cull_mask if key != null else -1, fill.light_cull_mask if fill != null else -1],
		key != null and fill != null and key.light_cull_mask == want and fill.light_cull_mask == want
		and (sun.light_cull_mask & want) == 0)
	spare.free()
	sun.free()


## The game sets charge_rifle's sound class to &"rail" (AwWeaponPack.SOUND_CLASSES), not &"charge". Both names must draw
## the beam and the rail flash, else a real match draws a rifle's yellow tracer and no beam.
func _game_rail_class() -> void:
	var before := AwWeaponSound.class_for(&"charge_rifle", AwWeaponNet.kind_name(AwWeaponNet.KIND_SHOT))
	AwWeaponSound.set_class(&"charge_rifle", &"rail")
	var fx := AwShotFx.new()
	suite.add_child(fx)
	fx.play_remote(AwWeaponNet.KIND_SHOT, Transform3D(Basis.IDENTITY, Vector3(0.0, 1.5, 0.0)), Vector3.FORWARD, &"charge_rifle", 1.0)
	var beams := fx.shown_nodes(AwShotFx._rail_mat()).size()
	fx.free()
	AwWeaponSound.set_class(&"charge_rifle", &"")
	var flash: Dictionary = preload("res://addons/fc_weapons/view/aw_shot_fx_flash.gd").FLASH
	suite._check("with the game's &\"rail\" class a Rail Rifle shot draws the rail beam (%d beam parts, class was %s)" % [beams, before],
		beams >= 1)
	suite._check("the flash table has a row for both Rail Rifle classes (charge %s, rail %s)" % [flash.has(AwWeaponSound.CHARGE), flash.has(&"rail")],
		flash.has(AwWeaponSound.CHARGE) and flash.has(&"rail"))
