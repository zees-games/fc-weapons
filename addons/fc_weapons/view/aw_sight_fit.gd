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
const HALO_SIZE := 3.4
const OpticMaterials := preload("res://addons/fc_weapons/view/aw_optic_materials.gd")
static var _halo_shader: Shader
const RED_DOT_NAME := "RedDot"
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
	return ClassDB.class_call_static(&"GSSimRigHooks", &"fit_sight", art, weapon, holder, dressed_line, near, dot_degrees, false)


## Grows a fitted optic about the aim point [param rear] until its lens reads [constant WINDOW_DEGREES] from the eye of
## [param aim]: a gun with a small `view_scale` shrinks its optic with it. Grown from the part's own size, so a refit is safe.
static func _grow_window(weapon: Node3D, holder: Node3D, rear: Vector3, aim: Transform3D) -> void:
	GSSimRigHooks.sight_window(weapon, holder, rear, aim)


## Widens a fitted optic's `reticle` dot about its own centre until it fills [constant DOT_DEGREES] from the eye of
## [param aim]: the models' millimetre dots were a pixel or two across on a long gun. Set, not multiplied, so a refit is safe.
static func _grow_dot(weapon: Node3D, holder: Node3D, aim: Transform3D) -> void:
	GSSimRigHooks.sight_reticle(weapon, holder, aim)


## The built ring and post's line measure [method fit] would run for [param art] (gs-weapon's `IronSight.measure_job`), to `step(usec)`
## a frame at a time, then [method iron_store]; null when fit would not measure it (no iron sight, marked, an own sight found,
## the line cached already, [member sight_job] off or gs-weapon older than [constant IRON_JOB_LEVEL]).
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
	return ClassDB.class_call_static(&"GSSimRigHooks", &"iron_marks", weapon, space, forward)


## The cache key of [method _measure_line] for this model where it sits under [param holder], or "" when it cannot be cached.
static func _line_key(art: AwWeaponVisual, weapon: Node3D, holder: Node3D, basis: Basis) -> String:
	return GSSimRigHooks.sight_key(art, weapon, holder, basis)


## A glowing dot of [param radius] (model metres) just behind the post's tip on [param line], its top on the line.
static func _dot(line: Dictionary, forward: Vector3, radius: float) -> Node3D:
	return GSSimRigHooks.sight_dot(line, forward, radius)


## Cuts the see-through hole of [method cone_for] out of [param roots]; a red-dot sight returns its dot, lens and rim to add under the holder, else null.
static func cut(art: AwWeaponVisual, rules: AwAdsRules, roots: Array, holder: Node3D, aim: Transform3D, line: Dictionary) -> Node3D:
	return GSSimRigHooks.sight_aperture(art, rules, roots, holder, aim, line, false)


## What a view model cuts: its gun and fitted parts. With a scoped optic nothing, and the gun gets back the meshes an earlier
## cut (the bare gun's own red dot, a previous optic) took out of it: the scoped optic sits on the whole gun.
static func roots(weapon: Node3D, dressed: Dictionary) -> Array:
	return GSSimRigHooks.sight_roots(weapon, dressed)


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
	elif line.get("marked", false) or line.get("own", false):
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
	return GSSimRigHooks.red_dot(cone, depth, red, false)


## A unit-size part of the red dot (scaled per gun), built once: building the cylinder, torus and sphere and their materials per equip cost 110 ms on a cold gun.
static func _part(part: String) -> Resource:
	return GSSimRigHooks.red_part(part, false)


static func _glow(color: Color) -> StandardMaterial3D:
	return GSSimRigHooks.red_glow(color, false)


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


static var _shown: RefCounted = GSNativeHooks.make(&"GSSimViewAim", "a fitted sight's dot does not follow the eye")


## Keeps a red dot under [param sight] on its axis as seen from [param eye] (holder space), as a collimated sight does,
## and hides it once that leaves the window; 0 brightness hides it for good.
static func track(sight: Node3D, eye: Vector3) -> void:
	if _shown != null:
		_shown.call(&"track_sight", sight, eye)  # perf-lint: allow dynamic_call one native call does the whole step


## The red-dot root [param sight] is or holds, else null. By its meta, not its name: added beside the last gun's
## (queue_free'd, still in the tree) it is renamed.
static func red_of(sight: Node3D) -> Node3D:
	return null if sight == null or _shown == null else _shown.call(&"red_of", sight)  # perf-lint: allow dynamic_call one native call does the whole step


## Shows the dot under [param sight] by the aim fraction [param f]: none at the hip, full at the eye. A red dot's
## reticle and lens show from 0.35; its housing and rim stay, as a real sight's do, unless its
## `red_dot_hip` rule is false (aw_ads_rules.gd), when they too show from 0.35.
static func fade(sight: Node3D, f: float) -> void:
	if _shown != null:
		_shown.call(&"fade_sight", sight, f)  # perf-lint: allow dynamic_call one native call does the whole step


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
