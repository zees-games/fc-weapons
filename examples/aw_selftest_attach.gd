extends Node

## Attachment section of the self-test, with the counters and `_begin` / `_end` / `_check` every section uses.

const Dress := preload("res://addons/fc_weapons/view/aw_attachment_dress.gd")

var _entered := 0
var _finished := 0
var _checks := 0
var _failures := 0
var _section := "(before the first section)"
var _section_started_msec := 0
var _watchdog: Thread
var _watchdog_stop := false
## A section that makes no progress for this long is a hang: fail loudly and name it instead of waiting for a kill.
## Sections that walk every gun and optic pair run well past two minutes on a loaded box without being hung.
const SECTION_TIMEOUT_SEC := 900



## The middle of each launcher's rear grip, in the model's own metres.
const REAR_GRIPS: Dictionary[StringName, Vector3] = {&"launcher": Vector3(0.0, -0.01, 0.005), &"quad_launcher": Vector3(0.0, -0.005, 0.025)}
## Where the firing palm is in the weapon mount while a figure shoulders a launcher, metres.
const CARRIED_PALM := Vector3(0.02, -0.066, -0.024)
## The most of a gun's own size (box diagonal) its laser may be.
const SIDE_SHARE_MAX := 0.27
## The most a seated attachment's textured metal may draw at, its map's mean luminance by its tint.
const HOUSING_MAX := 0.18


## 40 mm buckshot turns the launcher's grenade into one spread of pellets, and leaves the launcher as it was.
func _buckshot(cat: GSWeaponAttachments, mgl: GSWeaponDef) -> void:
	var fitting := GSWeaponFitting.make(mgl.id)
	fitting.fit(&"ammo", &"ammo_buck40")
	var res := cat.apply(mgl, fitting)
	var shot: GSWeaponDef = res.value if res.ok else null
	_check("40 mm buckshot fires pellets, not a grenade", shot != null and shot.behaviour_path.ends_with("gs_weapon_hitscan.gd")
		and (shot.tuning as GSWeaponBallistics).pellets == 27 and (shot.tuning as GSWeaponBallistics).splash_damage == 0.0)
	_check("the launcher's own def still throws grenades", mgl.behaviour_path.ends_with("gs_weapon_projectile.gd") and (mgl.tuning as GSWeaponBallistics).splash_damage > 0.0)


## A row's third-person hold: a launcher level with its rear grip in the hand, a gun without one on the bare grip. The tube's lift
## is the game's shoulder carry's, not the row's: a row tipped up stands a launcher without a row nose down in that carry.
func _prewarm_lists_parts() -> void:
	var parts := AwAttachmentPack.model_paths()
	var listed := AwWeaponArtTable.model_paths()
	_check("a prewarm list names every part a player can fit", not parts.is_empty() and parts.all(func(path: String) -> bool: return listed.has(path)))
	var models := AwPackSource.attachment_models(AwSpawnProvider)
	_check("a catalogue-shaped pack lists its attachment models (%d)" % models.size(), not models.is_empty())


func _world_holds() -> void:
	for id: StringName in REAR_GRIPS:
		var tube := AwWeaponVisual.new()
		AwArtDress.apply(tube, AwWeaponArt.row_of(id))
		var held := tube.world_transform()
		var nose := -held.basis.z.normalized()
		var off := (held.origin + held.basis.orthonormalized() * ((REAR_GRIPS[id] as Vector3) * tube.world_scale)).distance_to(CARRIED_PALM)
		_check("%s: its row puts its rear grip in the shouldering palm, never nose down (%.3f m off, nose %s)" % [id, off, nose],
			off < 0.03 and absf(nose.y) < 0.05 and is_equal_approx(tube.world_scale, float(AwWeaponArt.row_of(id).get("world_scale", 1.0))))
	var rifle := AwWeaponVisual.new()
	AwArtDress.apply(rifle, AwWeaponArt.row_of(&"rifle"))
	_check("a gun row without a world hold keeps the bare grip", rifle.world_offset == Vector3.ZERO and rifle.world_rotation == Vector3.ZERO)


func _attachments() -> void:
	_begin("attachments")
	var cat := AwSpawnProvider.attachment_defs()
	var defs := AwSpawnProvider.weapon_defs()
	var atts := AwAttachmentPack.attachments()
	_check("46 attachments, each valid and its own item", cat.ids().size() == 46 and atts.all(func(a: GSWeaponAttachment) -> bool: return a.validate().ok and String(a.item()).begins_with("att_")))
	_attachment_models(atts)
	_check("a part merged by material draws once per material, same triangles, glass and reticle kept by name", _merge_ok(&"holo"))

	var rifle := _def(defs, &"aw_rifle")
	var minigun := _def(defs, &"aw_minigun")
	var pistol := _def(defs, &"aw_pistol")
	_check("a rifle has every mount but the warhead", rifle.mounts.size() == AwAttachmentSockets.MOUNTS.size() - 1)
	_check("the single-missile launcher has only its warhead", _def(defs, &"aw_launcher").mounts == [AwAttachmentSockets.MOUNT_WARHEAD])
	_check("the quad launcher, the minigun and the knife have none", [&"aw_quad_launcher", &"aw_minigun", &"aw_knife", &"aw_frag"].all(func(i: StringName) -> bool: return _def(defs, i).mounts.is_empty()))
	var pistol_optics: Array = cat.choices_for(pistol).get(GSWeaponAttachment.MOUNT_OPTIC, [])
	_check("a sidearm takes a red dot but no magnified optic", pistol_optics.has(&"red_dot") and not pistol_optics.has(&"prism_3x") and not pistol_optics.has(&"scope_6x"))

	var applied := 0
	var offered := 0
	for def in defs:
		var choices := cat.choices_for(def)
		for mount: StringName in choices:
			for id: StringName in choices[mount]:
				offered += 1
				var fit := GSWeaponFitting.make(def.id)
				fit.fit(mount, id)
				if cat.apply(def, fit).ok:
					applied += 1
	_check("every offered attachment applies to its gun (%d of %d)" % [applied, offered], offered > 50 and applied == offered)

	_ammo(cat, rifle, _def(defs, &"aw_shotgun"))
	var full := GSWeaponFitting.make(rifle.id)
	for pair: Array in [[&"optic", &"scope_6x"], [&"muzzle", &"suppressor"], [&"underbarrel", &"vertical_grip"], [&"side", &"laser"], [&"magazine", &"extended_mag"]]:
		full.fit(pair[0], pair[1])
	var res := cat.apply(rifle, full)
	var fitted: GSWeaponDef = res.value if res.ok else null
	_check("a fitted rifle holds more, kicks less and is suppressed", fitted != null and fitted.magazine > rifle.magazine
		and fitted.tuning.recoil_pitch < rifle.tuning.recoil_pitch and fitted.params.get(GSWeaponAttachment.PARAM_SUPPRESSED, false) == true)
	_check("the suppressor picks the suppressed report", fitted != null and AwSpawnProvider.sound_class_for(fitted, &"rifle") == AwWeaponSound.SUPPRESSED and AwSpawnProvider.sound_class_for(rifle, &"rifle") == &"rifle")
	_check("the base def is untouched", not rifle.params.has(GSWeaponAttachment.PARAM_SUPPRESSED))
	var bad := GSWeaponFitting.make(minigun.id)
	bad.fit(GSWeaponAttachment.MOUNT_OPTIC, &"red_dot")
	_check("the server refuses an optic on a gun with no optic mount", not cat.validate_fitting(minigun, bad).ok and cat.conform(minigun, bad).is_empty())
	_check("a fitting survives the wire", cat.decode(rifle, cat.encode(rifle, full)).key() == full.key())
	_check("art for an id the pack does not draw is empty", AwAttachmentArt.of(&"no_such").is_empty() and AwAttachmentArt.of(&"holo").get("zoom", 0.0) == 0.75)

	_prewarm_lists_parts()
	_world_holds()
	var art := AwWeaponVisual.new()
	AwArtDress.apply(art, AwWeaponArt.row_of(&"rifle"))
	var gun := AwModelCache.instantiate(art.model_path)
	var dressed := Dress.apply(gun, full, art.model_forward, {})
	_check("all five draw on the rifle's sockets", dressed.parts.size() == 5)
	var mag_socket := gun.find_child("socket_magazine", true, false)
	_check("the magazine extension rides on the magazine", mag_socket != null and mag_socket.get_parent().name == &"magazine")
	_check("the scope gives the sight picture: scoped, its zoom, a line through the glass", dressed.scoped and is_equal_approx(dressed.zoom, 0.17) and dressed.line.has("front"))
	_check("a fitted scope brings its own ocular (the gun stays up through it)", (dressed.ocular as Array).size() == 4)
	var eye_r := float(dressed.ocular[3]) if (dressed.ocular as Array).size() == 4 else 0.0
	_check("the fitted scope's ocular is its glass's eye end, never a peephole the eye is grown inside (%.4f m)" % eye_r, eye_r > Dress.OCULAR_RADIUS * 1.5)
	var socket_z := absf((gun.find_child("socket_muzzle", true, false) as Node3D).position.z)
	_check("the suppressor moves the muzzle out (%.3f past %.3f)" % [dressed.reach, socket_z], dressed.reach > socket_z + 0.1)
	_check("the server measures the same reach", is_equal_approx(Dress.muzzle_reach(art, full), dressed.reach))
	_reach_by_row()
	var dot := GSWeaponFitting.make(rifle.id)
	dot.fit(GSWeaponAttachment.MOUNT_OPTIC, &"red_dot")
	dressed = Dress.apply(gun, dot, art.model_forward, dressed)
	_check("a red dot swaps in unscoped at its own zoom", dressed.parts.size() == 1 and not dressed.scoped and is_equal_approx(dressed.zoom, 0.83))
	_check("a red dot has no ocular: it is no lens view", (dressed.ocular as Array).is_empty())
	_optic_lines(gun, art, rifle)
	_sidearm_optic(_def(defs, &"aw_pistol"))
	gun.free()
	_sniper_optic(_def(defs, &"aw_sniper"))
	_own_scope_optic(&"marksman", _def(defs, &"aw_marksman"))
	_own_scope_optic(&"charge_rifle", _def(defs, &"aw_charge_rifle"))
	_side_sizes()
	_housing_tone(atts)
	_plain_tone()
	_mounts_valid(defs, cat)
	_end()


## Every attachment that names a model draws it; the ones with none are known by name.
func _attachment_models(atts: Array[GSWeaponAttachment]) -> void:
	var plain := atts.filter(func(a: GSWeaponAttachment) -> bool: return a.model == "" and a.mount != &"ammo").map(func(a: GSWeaponAttachment) -> StringName: return a.id)
	_check("only ammunition and the short barrel have no model (%s)" % [plain], plain == [&"barrel_short"])
	_check("every attachment model loads; each optic has its glass", atts.filter(func(a: GSWeaponAttachment) -> bool: return a.model != "").all(_model_ok))


## Ammunition is numbers only, and the class tags keep each type to its guns.
func _ammo(cat: GSWeaponAttachments, rifle: GSWeaponDef, shotgun: GSWeaponDef) -> void:
	var slug := GSWeaponFitting.make(shotgun.id)
	slug.fit(&"ammo", &"ammo_slug")
	var res := cat.apply(shotgun, slug)
	_check("a slug is one ball, and only for a shotgun", res.ok and (res.value as GSWeaponDef).tuning.pellets == 1
		and not (cat.choices_for(rifle).get(&"ammo", []) as Array).has(&"ammo_slug"))
	var sub := GSWeaponFitting.make(rifle.id)
	sub.fit(&"ammo", &"ammo_subsonic")
	res = cat.apply(rifle, sub)
	_check("subsonic rounds are slow and leave no tracer", res.ok and (res.value as GSWeaponDef).tuning.tracer_interval == 0
		and (res.value as GSWeaponDef).tuning.muzzle_velocity < rifle.tuning.muzzle_velocity * 0.5)
	var integral := GSWeaponFitting.make(rifle.id)
	integral.fit(&"barrel", &"barrel_suppressed")
	integral.fit(&"muzzle", &"compensator")
	_check("an integrally suppressed barrel leaves no room for a muzzle part", not cat.validate_fitting(rifle, integral).ok)
	_buckshot(cat, _def(AwSpawnProvider.weapon_defs(), &"aw_mgl_m32"))


## The reach a server reads from a gun's socket row is the one its loaded model gives, bit for bit, for every shipped gun.
func _reach_by_row() -> void:
	var path := str(AwAttachmentPack.art_of(&"suppressor")["path"])
	var wrong := PackedStringArray()
	var asked := 0
	for id: StringName in AwWeaponArt.WEAPONS:
		var art := AwWeaponVisual.make(id, "")
		AwArtDress.apply(art, AwWeaponArt.row_of(id))
		if not Dress.shipped_socket(art.model_path):
			continue
		asked += 1
		var model := AwModelCache.instantiate(art.model_path)
		if model == null or model.find_child("socket_muzzle", true, false) != null:
			wrong.append("%s (own socket or no model)" % art.id)
		elif _reach_on(art, path, true) != _reach_on(art, path, false):
			wrong.append(String(art.id))
		if model != null:
			model.free()
	_check("a gun's socket row gives the reach its model gives, on %d guns (%s)" % [asked, ", ".join(wrong)], asked > 5 and wrong.is_empty())


## The reach of the muzzle part at [param path] on [param art]'s gun: placed by its socket row alone ([param by_row]) or on its loaded model.
func _reach_on(art: AwWeaponVisual, path: String, by_row: bool) -> float:
	var weapon: Node3D
	if by_row:
		weapon = Node3D.new()
		weapon.scene_file_path = art.model_path
	else:
		weapon = AwModelCache.instantiate(art.model_path)
	if weapon == null:
		return 0.0
	AwAttachmentSockets.ensure(weapon)
	var socket := weapon.find_child(String(AwAttachmentArt.socket_name(GSWeaponAttachment.MOUNT_MUZZLE)), true, false)
	var part: Node3D = AwModelCache.instantiate(path) if socket != null else null
	var reach := 0.0
	if part != null:
		socket.add_child(part)
		reach = Dress.muzzle_reach_in(weapon, part, art.model_forward)
	weapon.free()
	return reach


## Every optic's sight line on [param gun] runs along the bore.
func _optic_lines(gun: Node3D, art: AwWeaponVisual, rifle: GSWeaponDef) -> void:
	var skew := PackedStringArray()
	for optic: StringName in [&"red_dot", &"holo", &"prism_3x", &"scope_6x"]:
		var one := GSWeaponFitting.make(rifle.id)
		one.fit(GSWeaponAttachment.MOUNT_OPTIC, optic)
		var d := Dress.apply(gun, one, art.model_forward, {})
		var ray: Vector3 = (d.line["front"] as Vector3) - (d.line["rear"] as Vector3)
		var off := absf(ray.x) + absf(ray.y)
		if d.line.is_empty() or ray.length() < 0.001 or off > 0.02 * absf(ray.z):
			skew.append("%s %.3f" % [optic, off / maxf(absf(ray.z), 0.0001)])
	_check("every optic's sight line runs along the bore, not skewed by its lens (%s)" % [", ".join(skew)], skew.is_empty())


## A sidearm's red dot is a compact sight, not a tube half the slide long (that reads as a rifle scope on a handgun).
func _sidearm_optic(pistol: GSWeaponDef) -> void:
	var pistol_art := AwWeaponVisual.new()
	AwArtDress.apply(pistol_art, AwWeaponArt.row_of(&"pistol"))
	var pistol_gun := AwModelCache.instantiate(pistol_art.model_path)
	var red := GSWeaponFitting.make(pistol.id)
	red.fit(GSWeaponAttachment.MOUNT_OPTIC, &"red_dot")
	var d := Dress.apply(pistol_gun, red, pistol_art.model_forward, {})
	var f := pistol_art.model_forward.normalized()
	var gun_len := absf(Dress._bounds(pistol_gun, pistol_gun).size.dot(f))
	var optic_len := absf(Dress._bounds(d.parts[0], pistol_gun).size.dot(f)) if not (d.parts as Array).is_empty() else 0.0
	_check("a pistol's red dot is a compact sight (%.3f of a %.3f m gun)" % [optic_len, gun_len], optic_len > 0.0 and optic_len < 0.25 * gun_len)
	pistol_gun.free()


## A laser is a small box under the barrel: on a sidearm it shrinks with the gun (on the derringer it was as big as the gun),
## on a rifle it keeps its own size.
func _side_sizes() -> void:
	var big := PackedStringArray()
	for id: StringName in [&"pistol", &"revolver", &"derringer", &"rifle"]:
		var art := AwWeaponVisual.new()
		AwArtDress.apply(art, AwWeaponArt.row_of(id))
		var gun := AwModelCache.instantiate(art.model_path)
		var fit := GSWeaponFitting.make(id)
		fit.fit(GSWeaponAttachment.MOUNT_SIDE, &"laser")
		var d := Dress.apply(gun, fit, art.model_forward, {})
		var part: Node3D = d.parts[0] if not (d.parts as Array).is_empty() else null
		var scale := part.scale.x if part != null else 0.0
		var share := Dress._bounds(part, gun).size.length() / Dress._bounds(gun, gun).size.length() if part != null else INF
		print("  laser on %s: scale %.2f, %.2f of the gun" % [id, scale, share])
		if part == null or share > SIDE_SHARE_MAX or (id == &"rifle") != is_equal_approx(scale, 1.0):
			big.append("%s %.2f x%.2f" % [id, share, scale])
		gun.free()
	_check("a sidearm's laser is sized to its gun, a rifle's is full size (%s)" % ", ".join(big), big.is_empty())


## Every attachment's textured metal, seated on a gun and lifted by the view finish, stays darker than [constant HOUSING_MAX]:
## above it an optic or a suppressor reads as a pale block beside the receiver.
func _housing_tone(atts: Array[GSWeaponAttachment]) -> void:
	var pale := PackedStringArray()
	var seen := 0
	for a in atts:
		var part := AwModelCache.instantiate_merged(str(AwAttachmentArt.of(a.id).get("path", "")))
		if part == null:
			continue
		var before: Dictionary[MeshInstance3D, Array] = {}
		for mesh: MeshInstance3D in part.find_children("*", "MeshInstance3D", true, false):
			before[mesh] = range(mesh.mesh.get_surface_count()).map(func(s: int) -> Material: return mesh.get_active_material(s))
		Dress.tone_to_gun(part)
		for mesh in before:
			for s in mesh.mesh.get_surface_count():
				var was := before[mesh][s] as StandardMaterial3D
				if was == null or was.albedo_texture == null or AwWeaponFinish.kind_of(was.resource_name) != AwWeaponFinish.METAL:
					continue
				seen += 1
				var drawn := (mesh.get_active_material(s) as StandardMaterial3D).albedo_color.get_luminance() * _mean(was.albedo_texture)
				print("  %s %s: seated %.3f" % [a.id, was.resource_name, drawn])
				if drawn > HOUSING_MAX:
					pale.append("%s %.3f" % [a.id, drawn])
		part.free()
	_check("a seated attachment's metal is as dark as a gun, not a pale block (%d housings; %s)" % [seen, ", ".join(pale)], seen >= 6 and pale.is_empty())


## A pack's part in a material the finish does not know, as an importer brings it (metallic and roughness factors, no maps): blued
## steel painted as dark as a gun keeps its paint and loses the bare metal that drew it black; a pale one is still toned down.
func _plain_tone() -> void:
	var blued := _seated(&"blued", Color(0.25, 0.25, 0.26))
	_check("a part painted like its gun is not darkened again (%.3f)" % blued.albedo_color.get_luminance(), blued.albedo_color.is_equal_approx(Color(0.25, 0.25, 0.26)))
	_check("bare metal without a metal map has a body in first person (metallic %.2f, roughness %.2f)" % [blued.metallic, blued.roughness],
			blued.metallic < 0.11 and blued.roughness > 0.5)
	var pale := _seated(&"parkerised", Color(0.8, 0.8, 0.8))
	_check("a pale part is still toned down to the gun (%.3f)" % pale.albedo_color.get_luminance(), pale.albedo_color.get_luminance() < 0.45)
	var third := Dress.full_tone(blued)
	_check("third person still darkens a part that kept its paint (%.3f), and no other twice" % third.get_luminance(),
			third.is_equal_approx(Color(0.125, 0.125, 0.13)) and Dress.full_tone(pale).is_equal_approx(pale.albedo_color))


## The material a one-surface part named [param label] wears in the view model: toned to the gun, then finished.
func _seated(label: StringName, colour: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.resource_name = label
	mat.albedo_color = colour
	mat.metallic = 0.85
	mat.roughness = 0.45
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	(mesh.mesh as BoxMesh).material = mat
	var part := Node3D.new()
	part.add_child(mesh)
	Dress.tone_to_gun(part)
	var out := mesh.get_active_material(0) as StandardMaterial3D
	AwWeaponFinish.apply(out, 0.3, 0.38, 0.6, 0.85, 1.4)
	part.free()
	return out


## The mean luminance of [param texture].
func _mean(texture: Texture2D) -> float:
	var image := texture.get_image()
	if image.is_compressed():
		image.decompress()
	image.clear_mipmaps()
	image.resize(16, 16, Image.INTERPOLATE_LANCZOS)
	var sum := 0.0
	for y in 16:
		for x in 16:
			sum += image.get_pixel(x, y).get_luminance()
	return sum / 256.0


## A fitted optic on the sniper hides its built-in scope and takes over the sight picture; clearing the fitting brings the scope back.
func _sniper_optic(sniper: GSWeaponDef) -> void:
	var sniper_art := AwWeaponVisual.new()
	AwArtDress.apply(sniper_art, AwWeaponArt.row_of(&"sniper"))
	var sniper_gun := AwModelCache.instantiate(sniper_art.model_path)
	var sniper_dot := GSWeaponFitting.make(sniper.id)
	sniper_dot.fit(GSWeaponAttachment.MOUNT_OPTIC, &"red_dot")
	var sd := Dress.apply(sniper_gun, sniper_dot, sniper_art.model_forward, {})
	var own_scope := sniper_gun.find_child("scope", true, false) as Node3D
	_check("the sniper has an optic mount; a fitted optic hides the built-in scope and takes over the sight picture", sniper.mounts.has(GSWeaponAttachment.MOUNT_OPTIC)
		and sd.parts.size() == 1 and sd.replaced and own_scope != null and not own_scope.visible and not sd.scoped and sd.line.has("front"))
	Dress.clear(sd)
	_check("clearing the fitting brings the built-in scope back", own_scope.visible)
	sniper_gun.free()


## A gun with a built-in scope on a rail: bare it shows and uses that scope; every optic it takes stands in for it and gives the sight picture.
func _own_scope_optic(role: StringName, def: GSWeaponDef) -> void:
	var art := AwWeaponVisual.new()
	AwArtDress.apply(art, AwWeaponArt.row_of(role))
	var gun := AwModelCache.instantiate(art.model_path)
	var scope := gun.find_child("own_scope", true, false) as Node3D
	_check("%s: the bare gun shows its built-in scope and aims through it" % role, scope != null and scope.visible and art.aim_scoped)
	var wrong := PackedStringArray()
	for id: StringName in [&"red_dot", &"holo", &"prism_3x", &"scope_6x"]:
		var fit := GSWeaponFitting.make(def.id)
		fit.fit(GSWeaponAttachment.MOUNT_OPTIC, id)
		var out := Dress.apply(gun, fit, art.model_forward, {})
		var parts: Array = out.parts
		var line: Dictionary = out.line
		if parts.size() != 1 or not out.replaced or scope == null or scope.visible or not line.has("front") or bool(out.scoped) != (id == &"scope_6x"):
			wrong.append(String(id))
		Dress.clear(out)
	_check("%s: each optic takes the rail in place of the built-in scope (wrong: %s)" % [role, wrong], def.mounts.has(GSWeaponAttachment.MOUNT_OPTIC) and wrong.is_empty())
	_check("%s: clearing the optic brings the built-in scope back" % role, scope != null and scope.visible)
	gun.free()


## Every weapon x offered attachment: the gun has the mount's socket, the socket sits on the gun, and the part drawn there touches the gun, is bore-centred (muzzle) and of sane size.
func _mounts_valid(defs: Array[GSWeaponDef], cat: GSWeaponAttachments) -> void:
	var rows := AwSpawnProvider.art_rows()
	var bad := PackedStringArray()
	var no_socket := PackedStringArray()
	var combos := 0
	for def in defs:
		if def.mounts.is_empty() or not rows.has(def.id):
			continue
		var art := AwWeaponVisual.new()
		AwArtDress.apply(art, rows[def.id])
		var choices := cat.choices_for(def)
		for mount: StringName in choices:
			# A part with no model (ammunition, the short barrel: pinned in _models) or on a bare mount only changes numbers.
			var row: Dictionary = AwAttachmentSockets.SOCKETS.get(AwAttachmentSockets.model_key(art.model_path), {})
			if (row.get("bare", []) as Array).has(String(mount)):
				continue
			for id: StringName in choices[mount]:
				if AwAttachmentPack.art_path(id) == "":
					continue
				combos += 1
				var gun := AwModelCache.instantiate(art.model_path)
				var gun_box: AABB = Dress._bounds(gun, gun).grow(0.02)
				var fit := GSWeaponFitting.make(def.id)
				fit.fit(mount, id)
				var d := Dress.apply(gun, fit, art.model_forward, {})
				var socket := gun.find_child(String(AwAttachmentArt.socket_name(mount)), true, false) as Node3D
				var tag := "%s/%s" % [def.id, id]
				if socket == null or d.parts.size() != 1:
					no_socket.append(tag)
				else:
					var box: AABB = Dress._bounds(d.parts[0], gun)
					var sp := Transform3D.IDENTITY
					var up: Node = socket
					while up != null and up != gun:
						sp = (up as Node3D).transform * sp
						up = up.get_parent()
					var pos := sp.origin
					var why := ""
					if not gun_box.has_point(pos):
						why = "socket %s off the gun %s" % [pos, gun_box]
					elif not gun_box.intersects(box):
						why = "floats clear of the gun"
					elif box.size.length() > 0.8 or box.size.length() < 0.01:
						why = "size %.2f" % box.size.length()
					elif mount == GSWeaponAttachment.MOUNT_MUZZLE and (absf(box.get_center().x - pos.x) > 0.03 or absf(box.get_center().y - pos.y) > 0.04):
						why = "off the bore"
					elif mount == GSWeaponAttachment.MOUNT_OPTIC and (box.position.y > pos.y + 0.03 or box.end.y < pos.y):
						why = "optic not seated on its socket"
					if why != "":
						bad.append("%s %s" % [tag, why])
				gun.free()
	_check("every weapon x attachment has a socket and a part (%d combos; %s)" % [combos, ", ".join(no_socket)], combos > 100 and no_socket.is_empty())
	_check("every mount sits on its gun, touching it, bore-centred, sane size (%s)" % [", ".join(bad)], bad.is_empty())


## [param id]'s model merged ([method AwModelCache.instantiate_merged]) against the plain one: fewer draws (surfaces), the same
## triangles, the glass and reticle still present by name.
func _merge_ok(id: StringName) -> bool:
	var path := str(AwAttachmentArt.of(id).get("path", ""))
	var plain := AwModelCache.instantiate(path)
	var merged := AwModelCache.instantiate_merged(path)
	if plain == null or merged == null:
		return false
	var a := _draws_tris(plain)
	var b := _draws_tris(merged)
	var named := merged.find_child("holo_glass", true, false) != null and merged.find_child("reticle", true, false) != null
	print("  merged %s: %d draws %d tris -> %d draws %d tris" % [id, a.x, a.y, b.x, b.y])
	plain.free()
	merged.free()
	return named and b.x * 4 < a.x and a.y == b.y


func _draws_tris(root: Node) -> Vector2i:
	var out := Vector2i.ZERO
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := (node as MeshInstance3D).mesh
		if mesh == null:
			continue
		for s in mesh.get_surface_count():
			out.x += 1
			var arrays := mesh.surface_get_arrays(s)
			var idx: Variant = arrays[Mesh.ARRAY_INDEX]
			out.y += ((idx as PackedInt32Array).size() if idx != null else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	return out


func _model_ok(a: GSWeaponAttachment) -> bool:
	var part := AwModelCache.instantiate(a.model)
	if part == null:
		return false
	var ok := a.mount != GSWeaponAttachment.MOUNT_OPTIC or part.find_child("*_glass", true, false) != null
	part.free()
	return ok


func _def(defs: Array[GSWeaponDef], id: StringName) -> GSWeaponDef:
	for d in defs:
		if d.id == id:
			return d
	return GSWeaponDef.new()


func _begin(name: String) -> void:
	_entered += 1
	_section = name
	_section_started_msec = Time.get_ticks_msec()
	if _watchdog == null:
		_watchdog = Thread.new()
		_watchdog.start(_watch)
	print("")
	print("-- %s" % name)


func _end() -> void:
	_finished += 1
	_section_started_msec = Time.get_ticks_msec()


## Runs off the main thread, since a hung section blocks the main thread and no timer there would ever fire.
func _watch() -> void:
	while not _watchdog_stop:
		OS.delay_msec(1000)
		if Time.get_ticks_msec() - _section_started_msec > SECTION_TIMEOUT_SEC * 1000:
			print("!! HANG: no progress for %d s in section \"%s\"" % [SECTION_TIMEOUT_SEC, _section])
			print("RESULT: FAIL")
			OS.kill(OS.get_process_id())
			return


func _exit_tree() -> void:
	_watchdog_stop = true
	if _watchdog != null:
		_watchdog.wait_to_finish()


func _check(label: String, passed: bool) -> void:
	_checks += 1
	if passed:
		print("  ok   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)
