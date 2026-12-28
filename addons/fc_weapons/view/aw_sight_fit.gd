extends RefCounted

## Which sight a weapon aims down and the aim hold that puts it through the eye: the model's own (read off its mesh),
## its marked one, or the built ring and post. No `class_name`: [AwViewModel] preloads it by path.

const IronSight := preload("res://addons/gs_weapon/view/gs_weapon_iron_sight.gd")
const GSWeaponApi := preload("res://addons/gs_weapon/gs_weapon_api.gd")
const OwnSight := preload("aw_own_sight.gd")
const Extent := preload("aw_face_extent.gd")
const AdsStock := preload("aw_ads_stock.gd")
const Cut := preload("aw_sight_cut.gd")
const CutJob := preload("aw_sight_cut_job.gd")

## The farthest the eye stands behind a fitted optic on a gun that writes no `fitted_relief`, metres.
const FITTED_RELIEF_MOST := 0.42
## A fitted optic's lens reads at least this half angle from the eye, degrees.
const WINDOW_DEGREES := 1.7
const FITTED_SIZE := &"aw_fitted_size"

## The front sight's glow: a small dot on the post's tip, its size in degrees from the ADS rule `sight_dot`, shown as the aim arrives.
const DOT_COLOR := Color(0.75, 1.0, 0.35)
const GLOW_NODE_NAME := "SightDot"
const DOT_FADE_FROM := 0.6
const HALO_SIZE := 3.4
const OpticMaterials := preload("res://addons/fc_weapons/view/aw_optic_materials.gd")
static var _halo_shader: Shader
const RED_DOT_NAME := "RedDot"
## The red dot's reticle and lens tint show from this aim fraction on, as the sight comes to the eye; its housing (tube,
## mount and turrets round the window) and rim show at every fraction, filling the hole the window cuts in the gun.
const RED_SHOW_FROM := 0.35
## The hole through a fitted optic is as wide as this share of its glass, so the tube's closed ends go and the frame round the window stays.
const GLASS_SHARE := 0.95
## The least angle a fitted optic's reticle dot fills, about 8 px at 1080p.
const DOT_DEGREES := 0.4
## The hole, in degrees, through a fitted optic with no glass to size it by.
const FITTED_CUT := 0.7
const RETICLE_NAME := "Reticle"
const LENS_NAME := "Lens"
const HOUSING_NAME := "Housing"
## The housing's anodised finish and its sizes as shares of the window's radius: the tube's wall, how far it runs back
## toward the eye and forward past the window; and the tube's sides.
const HOUSING_COLOR := Color(0.045, 0.047, 0.052)
const HOUSING_WALL := 0.2
const HOUSING_BACK := 1.7
const HOUSING_FRONT := 0.12
const HOUSING_SIDES := 40
## The red dot's lens: a faint tint, and the thin rim round it as a share of the window's radius.
# Fully clear: even alpha 0.035 washed the sight picture blue (render_weapons see-through: bullpup lens tinted 3823 of 11828 px). The dot, rim and housing carry the look.
const RIM_COLOR := Color(0.06, 0.06, 0.07)
const RIM_SHARE := 0.07

static var _parts: Dictionary = {}
## Whether [method fit] remembers each model's measured sight line. Measuring walks every triangle in script
## (16 to 140 ms for a gun), and the line depends only on the model and where it sits under the holder.
static var line_cache := true
## model path|forward|weapon-in-holder transform -> [line, built]
static var _lines: Dictionary = {}

## The gs-weapon level with `IronSight.measure_job`.
const IRON_JOB_LEVEL := 62
const JOB_CVAR := &"cl_sight_job"
const JOB_ARG := "--cl_sight_job="
## `cl_sight_job`: a prewarm measures a built ring and post's line with gs-weapon's `IronSight.measure_job`, a slice a call
## ([method iron_job]); off (`--cl_sight_job=0`) measures it in one call inside [method fit] (13-85 ms).
## The same line either way. Without gs-weapon 62 it stays off.
static var sight_job := _job_from_cmdline()


## `{line, aim, sight}` for [param art] on [param weapon] under [param holder] (`sight` a node to add there, or null), or `{}` when the weapon aims at its written hold. [param near] is the camera near plane plus margin.
## A fitted optic's non-scope [param dressed_line] is always the sight line (`line.fitted`), on a gun with no sight of its own and on a scoped gun whose scope it replaces,
## else the reticle hangs degrees off the screen centre.
static func fit(art: AwWeaponVisual, weapon: Node3D, holder: Node3D, dressed_line: Dictionary, near: float, dot_degrees: float) -> Dictionary:
	var fitted: bool = not dressed_line.is_empty() and not dressed_line.get("scoped", false)
	if not art.aim_enabled or weapon == null or (not fitted and (art.aim_scoped or not (art.iron_sight or art.sight_own))):
		return {}
	var basis := art.orientation().scaled(Vector3.ONE * art.view_scale)
	var key := _line_key(art, weapon, holder, basis)
	var found: Array = _lines[key] if key != "" and _lines.has(key) else _measure_line(art, weapon, holder, basis)
	if key != "":
		_lines[key] = found
	var line: Dictionary = (found[0] as Dictionary).duplicate()
	var built: bool = found[1]
	if line.get("marked", false):
		line.merge(dressed_line, true)
	elif not dressed_line.is_empty() and not line.is_empty():
		# A fitted optic is the sight: aim through its glass, and draw no built notch and ring (or dot) floating over the
		# gun beside it, which read as a detached grey frame above the receiver.
		line.merge(dressed_line, true)
		line.post = false
		built = false
	if fitted:
		if line.is_empty():
			line = dressed_line.duplicate()
			var f := art.model_forward.normalized()
			var back_t := minf((line.rear as Vector3).dot(f), Extent.range_along(IronSight.faces_of(weapon, holder), f).x)
			line.back = (line.rear as Vector3) + f * (back_t - (line.rear as Vector3).dot(f))
			built = false
		line.fitted = true
	if line.is_empty():
		return {}
	# The eye stands back far enough to keep the gun's back end past the near plane (a clip plane slices).
	var behind := maxf(0.0, (basis * AdsStock.aimed_back(line.back as Vector3, art.ads_cut)).z - (basis * (line.rear as Vector3)).z)
	var stand := art.aim_eye_relief
	if fitted:  # a gun's own long relief would shrink the fitted optic's window past reading
		stand = art.fitted_eye_relief if art.fitted_eye_relief > 0.0 else minf(stand, FITTED_RELIEF_MOST)
	var relief := maxf(stand, behind + near)
	# The ring is sized to how far out it ends up, so a toy blaster and a real-sized rifle read alike.
	var span := absf((basis * (line.front as Vector3)).z - (basis * (line.rear as Vector3)).z)
	var sight: Node3D = null
	if built:
		var ring := (relief + span) * tan(deg_to_rad(IronSight.RING_DEGREES)) / art.view_scale
		line = IronSight.with_ring(line, clampf(ring, IronSight.RING_FIT_MIN, IronSight.RING_FIT_MAX))
		sight = IronSight.build(line, art.model_forward)
	elif line.get("post", false) and dot_degrees > 0.0:
		sight = _dot(line, art.model_forward, (relief + span) * tan(deg_to_rad(dot_degrees)) / art.view_scale)
	var aim := Transform3D(basis, Vector3(0.0, 0.0, -relief) - basis * (line.rear as Vector3))
	if fitted:
		_grow_window(weapon, holder, line.rear as Vector3, aim)
		_grow_dot(weapon, holder, aim)
	return {"line": line, "aim": aim, "sight": sight}


## Grows a fitted optic about the aim point [param rear] until its lens reads [constant WINDOW_DEGREES] from the eye of
## [param aim]: a gun with a small `view_scale` shrinks its optic with it. Grown from the part's own size, so a refit is safe.
static func _grow_window(weapon: Node3D, holder: Node3D, rear: Vector3, aim: Transform3D) -> void:
	var socket := weapon.find_child(String(AwAttachmentArt.socket_name(GSWeaponAttachment.MOUNT_OPTIC)), true, false)
	if socket == null:
		return
	for found: Node in socket.find_children("*_glass", "MeshInstance3D", true, false):
		var glass := found as MeshInstance3D
		var part: Node = glass
		while part.get_parent() != socket:
			part = part.get_parent()
		if glass.mesh == null or not (part is Node3D):
			continue
		var node := part as Node3D
		if not node.has_meta(FITTED_SIZE):
			node.set_meta(FITTED_SIZE, node.transform)
		node.transform = node.get_meta(FITTED_SIZE)
		var box := Cut.to_space_of(glass.get_parent() as Node3D, holder) * (glass.transform * glass.mesh.get_aabb())
		# In the eye's own space, as the lens is seen.
		var seen := aim * box
		var half := minf(seen.size.x, seen.size.y) * 0.5
		var t := tan(deg_to_rad(WINDOW_DEGREES))
		var at := -(aim * rear).z
		# Growing about the aim point also moves a lens off it (the magnifier's) farther from the eye.
		var grow := clampf(t * at / maxf(half - t * (-seen.get_center().z - at), 0.0001), 1.0, 2.2)
		var about := Transform3D(Basis.from_scale(Vector3.ONE * grow), rear * (1.0 - grow))
		var up := Cut.to_space_of(node.get_parent() as Node3D, holder)
		node.transform = up.affine_inverse() * about * up * node.transform
		return


## Widens a fitted optic's `reticle` dot about its own centre until it fills [constant DOT_DEGREES] from the eye of
## [param aim]: the models' millimetre dots were a pixel or two across on a long gun. Set, not multiplied, so a refit is safe.
static func _grow_dot(weapon: Node3D, holder: Node3D, aim: Transform3D) -> void:
	var eye := aim.affine_inverse().origin
	for found: Node in weapon.find_children("reticle", "MeshInstance3D", true, false):
		var dot := found as MeshInstance3D
		if dot.mesh == null or not (dot.get_parent() is Node3D):
			continue
		var own := dot.mesh.get_aabb()
		var box := Cut.to_space_of(dot.get_parent() as Node3D, holder) * own
		var seen := rad_to_deg(2.0 * atan(minf(box.size.x, box.size.y) * 0.5 / maxf(box.get_center().distance_to(eye), 0.001)))
		var grow := clampf(DOT_DEGREES / maxf(seen, 0.001), 1.0, 4.0)
		var basis := Basis.from_scale(Vector3(grow, grow, 1.0))
		dot.transform = Transform3D(basis, own.get_center() - basis * own.get_center())


## The own-sight sweep [method fit] would run for [param art] as a job to `step(usec)` a frame at a time, then [method own_store];
## null when fit would not sweep (no own sight, marked, scoped, or the line or the sweep cached already).
static func own_job(art: AwWeaponVisual, weapon: Node3D, holder: Node3D) -> RefCounted:
	if not art.sight_own or not art.aim_enabled or art.aim_scoped or weapon == null:
		return null
	var key := _line_key(art, weapon, holder, art.orientation().scaled(Vector3.ONE * art.view_scale))
	if key != "" and _lines.has(key):
		return null
	if weapon.find_child(IronSight.MARK_REAR, true, false) != null and weapon.find_child(IronSight.MARK_FRONT, true, false) != null:
		return null
	return OwnSight.job(weapon, holder, art.model_forward, art.model_path)


## Keeps the sweep of a done [param job] from [method own_job]; the next [method fit] reads it back.
static func own_store(job: RefCounted) -> void:
	OwnSight.store(job)


## The built ring and post's line measure [method fit] would run for [param art] (gs-weapon's `IronSight.measure_job`), to `step(usec)`
## a frame at a time, then [method iron_store]; null when fit would not measure it (no iron sight, marked, an own sight found,
## the line cached already, [member sight_job] off or gs-weapon older than [constant IRON_JOB_LEVEL]). After [method own_job]'s sweep is stored.
static func iron_job(art: AwWeaponVisual, weapon: Node3D, holder: Node3D) -> RefCounted:
	if not sight_job or GSWeaponApi.LEVEL < IRON_JOB_LEVEL:
		return null
	if not art.iron_sight or not art.aim_enabled or art.aim_scoped or weapon == null:
		return null
	var basis := art.orientation().scaled(Vector3.ONE * art.view_scale)
	var key := _line_key(art, weapon, holder, basis)
	if key == "" or _lines.has(key):
		return null
	if weapon.find_child(IronSight.MARK_REAR, true, false) != null and weapon.find_child(IronSight.MARK_FRONT, true, false) != null:
		return null
	if art.sight_own and not _own_line(art, weapon, holder, basis).is_empty():
		return null
	# By name: a gs-weapon older than 62 has no measure_job, and a direct call would not parse there.
	var iron: Script = IronSight
	return iron.call(&"measure_job", weapon, holder, art.model_forward)


## Keeps the line of a done [param job] from [method iron_job] as [method fit]'s measured line for [param art] on [param weapon]
## under [param holder] (unchanged since the job began); the next fit reads it back.
static func iron_store(art: AwWeaponVisual, weapon: Node3D, holder: Node3D, job: RefCounted) -> void:
	var key := _line_key(art, weapon, holder, art.orientation().scaled(Vector3.ONE * art.view_scale))
	if key != "":
		_lines[key] = [job.get(&"result"), true]


## [method IronSight.from_marks] with the back end read natively ([Extent]) instead of by a script walk over every triangle (50-100 ms for a rifle):
## the same line, the corners walked from the same faces.
static func marked_line(weapon: Node, space: Node3D, forward: Vector3) -> Dictionary:
	var rear := weapon.find_child(IronSight.MARK_REAR, true, false) as Node3D
	var front := weapon.find_child(IronSight.MARK_FRONT, true, false) as Node3D
	if rear == null or front == null:
		return {}
	var to_space := space.global_transform.affine_inverse()
	var r := to_space * rear.global_transform.origin
	var fr := to_space * front.global_transform.origin
	var f := forward.normalized()
	var back_t := minf(r.dot(f), Extent.range_along(IronSight.faces_of(weapon, space), f).x)
	return {"rear": r, "front": fr, "back": r + f * (back_t - r.dot(f)), "marked": true}


## `[line, built]` read off [param weapon]: the marked line, else its own sight, else the measured line for a built ring and post ([] line when none).
static func _measure_line(art: AwWeaponVisual, weapon: Node3D, holder: Node3D, basis: Basis) -> Array:
	# Marks a modeller placed win over anything read off the mesh.
	var line := marked_line(weapon, holder, art.model_forward)
	if line.is_empty() and art.sight_own:
		line = _own_line(art, weapon, holder, basis)
	if line.is_empty() and art.iron_sight:
		return [IronSight.measure(weapon, holder, art.model_forward), true]
	return [line, false]


## The cache key of [method _measure_line] for this model where it sits under [param holder], or "" when it cannot be cached.
static func _line_key(art: AwWeaponVisual, weapon: Node3D, holder: Node3D, basis: Basis) -> String:
	if not line_cache or art.model_path == "" or not weapon.is_inside_tree() or not holder.is_inside_tree():
		return ""
	# Local transforms only: through the globals, a view out in the world or kicked by recoil rounds differently and misses the prewarmed line.
	var placed := Cut.to_space_of(weapon, holder)
	return "%s|%s|%s|%s|%s|%s|%s|%s" % [art.model_path, art.model_forward, placed, basis, art.aim_eye_relief,
		art.aim_offset, art.sight_own, art.iron_sight]


## A glowing dot of [param radius] (model metres) just behind the post's tip on [param line], its top on the line.
static func _dot(line: Dictionary, forward: Vector3, radius: float) -> Node3D:
	var root := Node3D.new()
	root.name = "OwnSight"
	var dot := MeshInstance3D.new()
	dot.name = GLOW_NODE_NAME
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = 12
	sphere.rings = 6
	dot.mesh = sphere
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(DOT_COLOR, 0.0)
	dot.material_override = material
	dot.position = (line.front as Vector3) - forward.normalized() * radius * 1.2 - Vector3.UP * radius
	dot.visible = false
	root.add_child(dot)
	return root


## Cuts the see-through hole of [method cone_for] out of [param roots]; a red-dot sight returns its dot, lens and rim to add under the holder, else null.
static func cut(art: AwWeaponVisual, rules: AwAdsRules, roots: Array, holder: Node3D, aim: Transform3D, line: Dictionary) -> Node3D:
	var cone := cone_for(art, rules, roots, holder, aim, line)
	if cone.is_empty():
		return null
	var job: RefCounted = begin(roots, holder, cone)
	job.run()
	return finish(art, rules, cone, job)


## What a view model cuts: its gun and fitted parts. With a scoped optic nothing, and the gun gets back the meshes an earlier
## cut (the bare gun's own red dot, a previous optic) took out of it: the scoped optic sits on the whole gun.
static func roots(weapon: Node3D, dressed: Dictionary) -> Array:
	if not bool(dressed.get("scoped", false)):
		return [weapon] + (dressed.get("parts", []) as Array)
	if weapon != null:
		for mesh: MeshInstance3D in weapon.find_children("*", "MeshInstance3D", true, false):
			var whole := Cut.source_of(mesh.mesh)
			if whole == mesh.mesh:
				continue
			var overrides: Array[Material] = []
			for s in mesh.get_surface_override_material_count():
				overrides.append(mesh.get_surface_override_material(s))
			mesh.mesh = whole
			for s in mini(overrides.size(), whole.get_surface_count()):
				mesh.set_surface_override_material(s, overrides[s])
	return []


## A cut in progress for [param cone] (from [method cone_for], not empty): [code]step(usec)[/code] it a frame at a time until it reports
## done, then [method finish]. The same hole [method cut] makes at once.
static func begin(roots: Array, holder: Node3D, cone: Dictionary) -> RefCounted:
	return CutJob.new(roots, holder, cone)


## The red dot (or null) once [param job] from [method begin] is done.
static func finish(art: AwWeaponVisual, rules: AwAdsRules, cone: Dictionary, job: RefCounted) -> Node3D:
	if not cone.red:
		return null
	var done: Dictionary = job.result
	var relief := art.aim_eye_relief / maxf(art.view_scale, 0.01)
	return _red_dot(cone, float(done.far) if int(done.removed) > 0 else relief, _red(art, rules))


## The hole along the aim hold [param aim] in the holder's space (aw_sight_cut.gd's cone plus `red`): `sight_cut` degrees stopping
## short of the front post ([param line]'s, else the first thing on the axis in the gun's front part); a red dot's wider window runs through.
static func cone_for(art: AwWeaponVisual, rules: AwAdsRules, roots: Array, holder: Node3D, aim: Transform3D, line: Dictionary) -> Dictionary:
	var begun := cone_begin(art, rules, roots, holder, aim, line)
	if begun.front != null:
		begun.front.run()
	return cone_end(begun)


## [method cone_for] in two halves, so the walk over the gun's faces that stops the hole short of a front post can be stepped a frame
## at a time: `{cone, red, front}` where `front` is null (the cone is final) or a job to `step(usec)` until done; then [method cone_end].
static func cone_begin(art: AwWeaponVisual, rules: AwAdsRules, roots: Array, holder: Node3D, aim: Transform3D, line: Dictionary) -> Dictionary:
	if art == null or not art.aim_enabled or (art.aim_scoped and not line.get("fitted", false)) or roots.is_empty() or roots[0] == null:
		return {"cone": {}, "red": false, "front": null}
	var red := _red(art, rules)
	var is_red := art.sight_red_dot or bool(red.on)
	# A marked line names its front post: the hole runs to it. Guessing the post from the first thing on the axis stopped the
	# LMG's hole at its top cover's front lip, 0.12 m past the rear sight, and left the lip across the screen's centre.
	# A fitted optic has no front post to stop short of, and its own reticle: the hole runs through and no second dot is drawn.
	var fitted: bool = line.get("fitted", false)
	var degrees: float = rules.sight_cut_for(art.id) if rules != null else float(AwAdsRules.SPECS["sight_cut"]["default"])
	if fitted:
		# A `sight_cut` of 0 still cuts nothing.
		degrees = 0.0 if degrees <= 0.0 else _window_degrees(roots, holder, aim)
	elif is_red:
		degrees = float(red.window)
	elif line.get("marked", false):
		# A view with no rules (a drawn-only gun) still takes the gun's own row.
		var iron := float((rules if rules != null else AwAdsRules.new()).value_for(art.id, "iron_cut"))
		degrees = iron if iron >= 0.0 else degrees
	var through := is_red or fitted
	var post: bool = line.get("post", false) or line.get("marked", false)
	var cone := Cut.cone(aim, degrees, line.front if post and not through else null)
	if line.get("marked", false) and not through and not cone.is_empty():
		var past := float((rules if rules != null else AwAdsRules.new()).value_for(art.id, "iron_cut_past"))
		# The rear sight and its stem stand whole: the hole begins this far beyond the rear mark.
		if past >= 0.0:
			cone.start = ((line.rear as Vector3) - (cone.eye as Vector3)).dot(cone.axis) + past
	var front: RefCounted = Cut.front_job(cone, roots[0], holder) if not through else null
	return {"cone": cone, "red": is_red and not fitted, "front": front}


## The half angle the glass of the fitted optic under [param roots] fills from the eye of [param aim]; [constant FITTED_CUT] with no glass.
static func _window_degrees(roots: Array, holder: Node3D, aim: Transform3D) -> float:
	var back := aim.affine_inverse()
	for root: Variant in roots:
		if not (root is Node):
			continue
		for found: Node in (root as Node).find_children("*_glass", "MeshInstance3D", true, false):
			var glass := found as MeshInstance3D
			if glass.mesh == null:
				continue
			var box := Cut.to_space_of(glass, holder) * glass.mesh.get_aabb()
			var away := (box.get_center() - back.origin).dot((back.basis * Vector3.FORWARD).normalized())
			var half: Array[float] = [box.size.x * 0.5, box.size.y * 0.5, box.size.z * 0.5]
			half.sort()
			# The least side is the pane's thickness; the next is its narrower half width.
			if away > 0.0:
				return rad_to_deg(atan(half[1] * GLASS_SHARE / away))
	return FITTED_CUT


## The cone of [method cone_begin] once its `front` job (if any) is done.
static func cone_end(begun: Dictionary) -> Dictionary:
	var cone: Dictionary = begun.cone if begun.front == null else begun.front.result
	if not cone.is_empty():
		cone.red = begun.red
	return cone


static func _red(art: AwWeaponVisual, rules: AwAdsRules) -> Dictionary:
	return (rules if rules != null else AwAdsRules.new()).red_dot_for(art.id)


## The dot, its lens, rim and housing at [param depth] along [param cone]'s axis; [method track] keeps the dot on the axis from wherever the eye is.
static func _red_dot(cone: Dictionary, depth: float, red: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = RED_DOT_NAME
	var axis: Vector3 = cone.axis
	var centre: Vector3 = (cone.eye as Vector3) + axis * depth
	var window := depth * float(cone.tan)
	root.transform = Transform3D(Basis(Quaternion(Vector3.UP, axis)), centre)
	root.set_meta(&"axis", axis)
	root.set_meta(&"window", window)
	root.set_meta(&"hip", bool(red.get("hip", true)))
	var lens := MeshInstance3D.new()
	lens.name = LENS_NAME
	lens.mesh = _part("lens")
	lens.scale = Vector3.ONE * window
	# Real glass: the disc lies across the aim (+Y), its eye side -Y, the root's +Z up.
	lens.material_override = OpticMaterials.make_window(AABB(Vector3(-1.0, 0.0, -1.0), Vector3(2.0, 0.0, 2.0)),
		OpticMaterials.Reticle.NONE, 0.03, Vector3.DOWN, Vector3.BACK, false)
	root.add_child(lens)
	var rim := MeshInstance3D.new()
	rim.name = "Rim"
	rim.mesh = _part("rim")
	rim.scale = Vector3.ONE * window
	rim.material_override = _part("rim_material")
	root.add_child(rim)
	root.add_child(_housing(window))
	var dot := MeshInstance3D.new()
	dot.name = RETICLE_NAME
	dot.mesh = _part("dot")
	dot.scale = Vector3.ONE * (depth * tan(deg_to_rad(float(red.size))))
	var glow_color: Color = (red.color as Color) * maxf(1.0, float(red.brightness) * 0.25)
	glow_color.a = 1.0
	dot.material_override = _glow(glow_color)
	dot.set_meta(&"glow", float(red.brightness))
	var halo := MeshInstance3D.new()
	halo.name = "Halo"
	halo.mesh = dot.mesh
	halo.scale = Vector3.ONE * HALO_SIZE
	if _halo_shader == null:
		_halo_shader = Shader.new()
		_halo_shader.code = OpticMaterials.HALO_CODE
	var soft := ShaderMaterial.new()
	soft.shader = _halo_shader
	soft.set_shader_parameter(&"colour", red.color as Color)
	soft.render_priority = Material.RENDER_PRIORITY_MAX
	halo.material_override = soft
	dot.add_child(halo)
	root.add_child(dot)
	return root


## The housing round a red dot's window of radius [param window]: in the root's frame +Y runs down the aim, +Z is up and
## +X right, so the tube runs along Y behind the window, the mount sits under it and the turrets on its top and right.
static func _housing(window: float) -> Node3D:
	var housing := Node3D.new()
	housing.name = HOUSING_NAME
	housing.scale = Vector3.ONE * window
	var outer := 1.0 + HOUSING_WALL
	var mid := (HOUSING_FRONT - HOUSING_BACK) * 0.5
	var pieces := [
		["Tube", "housing_tube", Vector3.ZERO, Vector3.ZERO, Vector3.ONE],
		# Mount: a riser under the tube and a wider rail clamp under that.
		["Mount", "housing_box", Vector3(0.0, mid, -outer - 0.2), Vector3.ZERO, Vector3(0.9, HOUSING_BACK * 0.8, 0.45)],
		["Clamp", "housing_box", Vector3(0.0, mid, -outer - 0.5), Vector3.ZERO, Vector3(1.5, HOUSING_BACK * 0.9, 0.2)],
		# Elevation cap on top and brightness turret on the right, just behind the window.
		["TurretTop", "housing_cap", Vector3(0.0, -0.7, outer + 0.12), Vector3(PI * 0.5, 0.0, 0.0), Vector3(0.38, 0.32, 0.38)],
		["TurretSide", "housing_cap", Vector3(outer + 0.12, -0.7, 0.0), Vector3(0.0, 0.0, PI * 0.5), Vector3(0.42, 0.32, 0.42)],
	]
	for piece: Array in pieces:
		var mesh := MeshInstance3D.new()
		mesh.name = piece[0]
		mesh.mesh = _part(piece[1])
		mesh.material_override = _part("housing_material")
		mesh.position = piece[2]
		mesh.rotation = piece[3]
		mesh.scale = piece[4]
		housing.add_child(mesh)
	return housing


## The housing's tube: a hollow cylinder of inner radius 1 along +Y, from [constant HOUSING_BACK] behind the window to
## [constant HOUSING_FRONT] past it, its ends closed by flat rings.
static func _tube_mesh() -> ArrayMesh:
	var outer := 1.0 + HOUSING_WALL
	var back := -HOUSING_BACK
	var front := HOUSING_FRONT
	# Each wall: radius and y at its start, radius and y at its end, and its normal as (radial, y).
	var walls := [
		[outer, back, outer, front, Vector2(1.0, 0.0)],
		[outer, front, 1.0, front, Vector2(0.0, 1.0)],
		[1.0, front, 1.0, back, Vector2(-1.0, 0.0)],
		[1.0, back, outer, back, Vector2(0.0, -1.0)],
	]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for wall: Array in walls:
		var n: Vector2 = wall[4]
		for i in HOUSING_SIDES:
			var quad: Array[Vector3] = []
			var normals: Array[Vector3] = []
			for corner: Array in [[i, 0], [i + 1, 0], [i + 1, 2], [i, 2]]:
				var angle := TAU * float(corner[0]) / HOUSING_SIDES
				var at: int = corner[1]
				var r: float = wall[at]
				quad.append(Vector3(r * cos(angle), float(wall[at + 1]), r * sin(angle)))
				normals.append(Vector3(n.x * cos(angle), n.y, n.x * sin(angle)))
			for k: int in [0, 2, 1, 0, 3, 2]:
				st.set_normal(normals[k])
				st.add_vertex(quad[k])
	return st.commit()


## A unit-size part of the red dot (scaled per gun), built once: building the cylinder, torus and sphere and their materials per equip cost 110 ms on a cold gun.
static func _part(part: String) -> Resource:
	if not _parts.has(part):
		match part:
			"lens":
				var disc := CylinderMesh.new()
				disc.top_radius = 1.0
				disc.bottom_radius = 1.0
				disc.height = 0.01
				disc.radial_segments = 32
				disc.rings = 1
				disc.cap_bottom = false
				_parts[part] = disc
			"rim":
				var ring := TorusMesh.new()
				ring.inner_radius = 1.0
				ring.outer_radius = 1.0 + RIM_SHARE
				ring.rings = 48
				ring.ring_segments = 6
				_parts[part] = ring
			"dot":
				var sphere := SphereMesh.new()
				sphere.radius = 1.0
				sphere.height = 2.0
				sphere.radial_segments = 12
				sphere.rings = 6
				_parts[part] = sphere
			"rim_material":
				_parts[part] = _flat(RIM_COLOR, false)
			"housing_tube":
				_parts[part] = _tube_mesh()
			"housing_box":
				var box := BoxMesh.new()
				box.size = Vector3.ONE
				_parts[part] = box
			"housing_cap":
				var cap := CylinderMesh.new()
				cap.top_radius = 1.0
				cap.bottom_radius = 1.0
				cap.height = 1.0
				cap.radial_segments = 20
				cap.rings = 1
				_parts[part] = cap
			"housing_material":
				var anodised := StandardMaterial3D.new()
				anodised.albedo_color = HOUSING_COLOR
				anodised.metallic = 0.6
				anodised.roughness = 0.45
				anodised.disable_receive_shadows = true
				_parts[part] = anodised
	return _parts[part]


static func _glow(color: Color) -> StandardMaterial3D:
	var key := "glow|%s" % color
	if not _parts.has(key):
		var glow := StandardMaterial3D.new()
		glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow.albedo_color = color
		glow.no_depth_test = true
		glow.render_priority = Material.RENDER_PRIORITY_MAX
		_parts[key] = glow
	return _parts[key]


static func _flat(color: Color, see_through: bool) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.3
	material.disable_receive_shadows = true
	if see_through:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return material


## Keeps a red dot under [param sight] on its axis as seen from [param eye] (holder space), as a collimated sight does,
## and hides it once that leaves the window; 0 brightness hides it for good.
static func track(sight: Node3D, eye: Vector3) -> void:
	var red := red_of(sight)
	if red == null:
		return
	var dot := red.get_node(RETICLE_NAME) as Node3D
	var local := red.transform.affine_inverse() * eye
	# In the root's frame the axis is +Y and the window is the plane y = 0: the dot is the eye's foot on it.
	dot.position = Vector3(local.x, 0.0, local.z)
	dot.visible = bool(red.get_meta(&"shown", true)) and float(dot.get_meta(&"glow", 0.0)) > 0.0 \
		and Vector2(local.x, local.z).length() < float(red.get_meta(&"window", 0.0))


## The red-dot root [param sight] is or holds, else null. By its meta, not its name: added beside the last gun's
## (queue_free'd, still in the tree) it is renamed.
static func red_of(sight: Node3D) -> Node3D:
	if sight == null or sight.has_meta(&"window"):
		return sight
	for child in sight.get_children():
		if child is Node3D and child.has_meta(&"window"):
			return child
	return null


## Shows the dot under [param sight] by the aim fraction [param f]: none at the hip, full at the eye. A red dot's
## reticle and lens show from [constant RED_SHOW_FROM]; its housing and rim stay, as a real sight's do, unless its
## `red_dot_hip` rule is false (aw_ads_rules.gd), when they too show from [constant RED_SHOW_FROM].
static func fade(sight: Node3D, f: float) -> void:
	var red := red_of(sight)
	if red != null:
		var shown := f >= RED_SHOW_FROM
		red.set_meta(&"shown", shown)
		var lens := red.get_node_or_null(LENS_NAME) as Node3D
		if lens != null:
			lens.visible = shown
		# [method track] shows the reticle again each frame while it is on the axis.
		var reticle := red.get_node_or_null(RETICLE_NAME) as Node3D
		if reticle != null and not shown:
			reticle.visible = false
		# A red dot over a gun whose top is well under its line (`red_dot_hip` false) floats there at the hip: all of it waits.
		if not bool(red.get_meta(&"hip", true)):
			for part: String in [HOUSING_NAME, "Rim"]:
				var piece := red.get_node_or_null(part) as Node3D
				if piece != null:
					piece.visible = shown
	var dot := sight.get_node_or_null(GLOW_NODE_NAME) as MeshInstance3D
	if dot == null:
		return
	var alpha := clampf((f - DOT_FADE_FROM) / (1.0 - DOT_FADE_FROM), 0.0, 1.0)
	dot.visible = alpha > 0.0
	(dot.material_override as StandardMaterial3D).albedo_color.a = alpha


## Sharpens a view material's textures at a grazing angle (a sight's top seen edge-on), keeping its filter's kind.
static func sharpen(material: BaseMaterial3D) -> void:
	match material.texture_filter:
		BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS:
			material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS:
			material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS_ANISOTROPIC


## The model's own sight line for [param art] (cached by model path after the first sweep).
static func _own_line(art: AwWeaponVisual, weapon: Node3D, holder: Node3D, basis: Basis) -> Dictionary:
	# The rear point stays where the written hold had it, so the eye keeps its distance from the gun.
	var written := basis.inverse() * (Vector3(0.0, 0.0, -art.aim_eye_relief) - art.aim_offset)
	return OwnSight.measure(weapon, holder, art.model_forward, written.dot(art.model_forward.normalized()), art.model_path)


static func _job_from_cmdline() -> bool:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with(JOB_ARG):
			return a.get_slice("=", 1) not in ["0", "false", "off"]
	return true
