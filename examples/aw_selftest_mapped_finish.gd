extends RefCounted

## Mapped-finish section: a material the finish does not know that carries its own metal map (revolver, service pistol,
## grenade launcher body) is drawn in first person with metallic no higher than the finish's bare metal; at the import's
## 1.0 a bright map clips to white chrome in the sun and a dark one mirrors the sky as flat navy.

const ScopeHousing := preload("res://addons/fc_weapons/view/aw_scope_housing.gd")
const MODELS := ["revolver", "pistol_ph", "grenade_launcher"]
## The view model's default bare-metal factor (aw_view_model_materials.gd, finish_metal).
const METAL := 0.4
## The brightest the revolver's first-person base colour averages (texture times colour, sRGB luminance).
const VIEW_TONE_MAX := 0.42
## The derringer's own ceiling: its source is one even mid-grey, which under [constant VIEW_TONE_MAX] still drew as a pale
## untextured block beside the other sidearms' gunmetal.
const DERRINGER_TONE_MAX := 0.3
## The revolver's steel was drawn at 0.35: washed-out pale metal in a sunlit frame.
const REVOLVER_TONE_MAX := 0.29
## The glossiest a mapped material may be drawn (roughness, see [method _mapped_roughness]); AwWeaponFinish.MAPPED_ROUGH.
const MAPPED_ROUGH_MIN := 0.5
## The revolver's grip panels are drawn at most this share of its frame's tone (see [method _revolver_grip]).
const GRIP_TONE_RATIO := 0.6
## And at least this share: near-black paint over the walnut read as a hole in the handle, the backstrap a lone wire.
const GRIP_TONE_FLOOR := 0.25
## The grip panels' mean occlusion is at least this: at 0 no ambient light reaches them and any wood draws black.
const GRIP_OPEN_MIN := 0.6
## The lmg's butt plate and rim (bare-metal texels in M60_plastic, lifted with the polymer by `view_tints`) draw at most this
## tone (90th percentile, sRGB texture times colour): above it the rear of the gun was a blown-out white slab at the hip.
const BUTT_TONE_MAX := 0.55
## And at least this: painted out entirely the plate would read as a hole.
const BUTT_TONE_MIN := 0.15
## The darkest a textured first-person material may average (texture times colour, sRGB luminance; see [method _view_tone_floor]).
const VIEW_TONE_MIN := 0.15
## The brightest a firearm's third-person copy averages (texture times colour, sRGB luminance over the drawn faces): in the
## sun the matte copy of a brighter one read as a white-silver revolver and a pale grey lmg in the opponent's view.
const WORLD_TONE_MAX := 0.3
## [method _world_shade]'s dark limit (sRGB tone) and the share of a gun's faces that may draw under it.
const SHADE_FLOOR := 0.12
const SHADE_SHARE := 0.1
## The floor for the guns the real-match judge reads (lane B): the lmg's receiver at a 0.6 tint passed 0.15 and still read near
## black in a real match (rm12 D6). The other guns stay on [constant VIEW_TONE_MIN] until they are judged.
const VIEW_TONE_MIN_JUDGED := 0.2
const JUDGED: Array[StringName] = [&"rifle", &"smg", &"lmg", &"shotgun", &"launcher", &"revolver"]

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._begin("mapped finish: a model's own metal map is not drawn as a mirror")
	var worst := 0.0
	var worst_at := ""
	var mapped := 0
	for model in MODELS:
		var scene := load("res://addons/fc_weapons/assets/models/%s.glb" % model) as PackedScene
		if scene == null:
			continue
		var root := scene.instantiate()
		for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			if mesh.mesh == null:
				continue
			for i in mesh.mesh.get_surface_count():
				var source := mesh.mesh.surface_get_material(i) as BaseMaterial3D
				if source == null or source.metallic_texture == null or AwWeaponFinish.kind_of(source.resource_name) != &"":
					continue
				mapped += 1
				var drawn := source.duplicate() as BaseMaterial3D
				AwWeaponFinish.apply(drawn, METAL, 0.38, 0.6, 0.85, 1.4)
				if drawn.metallic > worst:
					worst = drawn.metallic
					worst_at = "%s/%s" % [model, source.resource_name]
		root.free()
	suite._check("each of the three models has a mapped material, and none is drawn above bare metal's %.2f (%d mapped, worst %.2f %s)"
			% [METAL, mapped, worst, worst_at], mapped >= 3 and worst <= METAL + 0.001)
	_mapped_roughness()
	_view_tone(&"revolver", "revolver", REVOLVER_TONE_MAX)
	_view_tone(&"pistol", "pistol_ph")
	_view_tone(&"derringer", "derringer", DERRINGER_TONE_MAX)
	_revolver_grip()
	_world_view_same_finish()
	_world_view_same_housing()
	_sniper_scope_is_mounted()
	_view_tone_floor()
	_grain()
	_judged_detail()
	_judged_base_value()
	_quad_world_matte()
	_world_tone()
	_world_shade()
	_atlas_owned()
	preload("aw_selftest_painted.gd").new(suite).run()
	_world_parts()
	_lmg_butt()
	suite._end()


## The lmg's rear faces (`view_regions` then tint) stay under [constant BUTT_TONE_MAX]; sampled by texture coordinate, so
## a misplaced region fails.
func _lmg_butt() -> void:
	var art := AwWeaponVisual.make(&"lmg")
	AwArtDress.apply(art, AwWeaponArt.row_of(&"lmg"))
	var scene := load("res://addons/fc_weapons/assets/models/lmg.glb") as PackedScene
	var tones: PackedFloat32Array = []
	if scene != null:
		var root := scene.instantiate()
		for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			if mesh.mesh == null:
				continue
			for s in mesh.mesh.get_surface_count():
				var source := mesh.mesh.surface_get_material(s) as BaseMaterial3D
				if source == null or source.resource_name != "M60_plastic":
					continue
				var drawn := source.duplicate() as BaseMaterial3D
				AwWeaponFinish.apply(drawn, METAL, 0.38, 0.6, 0.85, 1.4)
				AwWeaponFinish.tint(drawn, art.view_tints.get("M60_plastic", Color(0, 0, 0, 0)))
				AwWeaponFinish.paint_regions(drawn, art.view_regions.get("M60_plastic", []))
				_rear_tones(mesh.mesh.surface_get_arrays(s), drawn, tones)
		root.free()
	tones.sort()
	var high := tones[tones.size() * 9 / 10] if not tones.is_empty() else -1.0
	suite._check("the lmg's butt plate is drawn at %.2f to %.2f (90th percentile %.3f over %d faces)"
			% [BUTT_TONE_MIN, BUTT_TONE_MAX, high, tones.size()], high >= BUTT_TONE_MIN and high <= BUTT_TONE_MAX)


## Appends to [param tones] the drawn tone at the middle of each triangle more than 0.29 m behind the origin.
static func _rear_tones(arrays: Array, drawn: BaseMaterial3D, tones: PackedFloat32Array) -> void:
	var image := drawn.albedo_texture.get_image().duplicate() as Image
	if image.is_compressed():
		var _err := image.decompress()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var colour := drawn.albedo_color
	var size := Vector2(image.get_width() - 1, image.get_height() - 1)
	for t in range(0, index.size(), 3):
		var centre := (points[index[t]] + points[index[t + 1]] + points[index[t + 2]]) / 3.0
		if centre.z < 0.29:
			continue
		var uv := ((uvs[index[t]] + uvs[index[t + 1]] + uvs[index[t + 2]]) / 3.0).posmod(1.0)
		var c := image.get_pixelv(Vector2i(uv * size))
		var _added := tones.append(0.2126 * c.r * colour.r + 0.7152 * c.g * colour.g + 0.0722 * c.b * colour.b)


## A sidearm's metal in first person (`view_tints` times texture) averages at most [param ceiling] (sRGB
## luminance), and its third-person copy is matte and tinted: else it clips to chalk white, outshines a dark room or
## mirrors the sky as pale cyan.
func _view_tone(role: StringName, model: String, ceiling: float = VIEW_TONE_MAX) -> void:
	var row := AwWeaponArt.row_of(role)
	var art := AwWeaponVisual.make(role)
	AwArtDress.apply(art, row)
	var scene := load("res://addons/fc_weapons/assets/models/%s.glb" % model) as PackedScene
	var tone := -1.0
	var named := ""
	if scene != null:
		var root := scene.instantiate()
		for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			if mesh.mesh == null:
				continue
			for i in mesh.mesh.get_surface_count():
				var source := mesh.mesh.surface_get_material(i) as BaseMaterial3D
				if source == null or source.albedo_texture == null:
					continue
				var drawn := source.duplicate() as BaseMaterial3D
				AwWeaponFinish.apply(drawn, METAL, 0.38, 0.6, 0.85, 1.4)
				AwWeaponFinish.tint(drawn, art.view_tints.get(String(source.resource_name), Color(0, 0, 0, 0)))
				var mean := mean_luminance(source.albedo_texture)
				var lum := mean * (0.2126 * drawn.albedo_color.r + 0.7152 * drawn.albedo_color.g + 0.0722 * drawn.albedo_color.b)
				if lum > tone:
					tone = lum
					named = source.resource_name
		root.free()
	suite._check("the %s's first-person base colour averages at most %.2f (drawn %.3f, %s)" % [role, ceiling, tone, named],
			tone >= 0.0 and tone <= ceiling)
	var tinted := art.world_tints.has(named)
	suite._check("the %s's third-person copy is matte (world_matte %.2f, at most %.2f) and tinted by name (%s)" % [role, art.world_matte, METAL, tinted],
			art.world_matte >= 0.0 and art.world_matte <= METAL and tinted)


## The revolver's grip panels in first person (`view_regions` painted into its texture, times tint) read at most
## [constant GRIP_TONE_RATIO] of the frame's tone, else the source's pearl reads as a pale untextured plank. Sampled at
## the body's side triangles below the trigger guard by texture coordinate, so a misplaced region fails.
func _revolver_grip() -> void:
	var row := AwWeaponArt.row_of(&"revolver")
	var art := AwWeaponVisual.make(&"revolver")
	AwArtDress.apply(art, row)
	var scene := load("res://addons/fc_weapons/assets/models/revolver.glb") as PackedScene
	var grip := -1.0
	var frame := -1.0
	var open := -1.0
	if scene != null:
		var root := scene.instantiate()
		var body := root.find_child("body", true, false) as MeshInstance3D
		if body != null and body.mesh != null:
			var source := body.mesh.surface_get_material(0) as BaseMaterial3D
			var drawn := source.duplicate() as BaseMaterial3D
			AwWeaponFinish.apply(drawn, METAL, 0.38, 0.6, 0.85, 1.4)
			AwWeaponFinish.tint(drawn, art.view_tints.get(String(source.resource_name), Color(0, 0, 0, 0)))
			AwWeaponFinish.paint_regions(drawn, art.view_regions.get(String(source.resource_name), []))
			var tones := _part_tones(body.mesh, drawn)
			grip = tones.x
			frame = tones.y
			drawn.albedo_texture = source.ao_texture
			drawn.albedo_color = Color(1.0 / 0.2126, 0, 0)
			open = _part_tones(body.mesh, drawn).x
		root.free()
	suite._check("ambient light reaches the revolver's grip panels (occlusion %.2f, at least %.2f)" % [open, GRIP_OPEN_MIN],
			open >= GRIP_OPEN_MIN)
	suite._check("the revolver's grip panels are drawn at %.2f to %.2f of its frame's tone (grip %.3f, frame %.3f)"
			% [GRIP_TONE_FLOOR, GRIP_TONE_RATIO, grip, frame],
			frame > 0.0 and grip >= frame * GRIP_TONE_FLOOR and grip <= frame * GRIP_TONE_RATIO)


## The mean drawn tone (sRGB luminance of texture times colour) at the texture coordinates of [param mesh]'s grip-panel
## triangles (x) and its frame's (y): panels below y -0.02 m and more than 1 cm off the centre line, frame above y 0.01 m.
static func _part_tones(mesh: Mesh, drawn: BaseMaterial3D) -> Vector2:
	if drawn.albedo_texture == null or drawn.albedo_texture.get_image() == null:
		return Vector2(-1, -1)
	var image := drawn.albedo_texture.get_image().duplicate() as Image
	if image.is_compressed():
		var _err := image.decompress()
	image.convert(Image.FORMAT_RGBA8)
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var colour := drawn.albedo_color
	var sums := [0.0, 0.0]
	var counts := [0, 0]
	var size := Vector2(image.get_width() - 1, image.get_height() - 1)
	for t in range(0, index.size(), 3):
		var centre := (points[index[t]] + points[index[t + 1]] + points[index[t + 2]]) / 3.0
		var part := 0 if centre.y < -0.02 and absf(centre.x) > 0.01 else (1 if centre.y > 0.01 else -1)
		if part < 0:
			continue
		var uv := (uvs[index[t]] + uvs[index[t + 1]] + uvs[index[t + 2]]) / 3.0
		var c := image.get_pixelv(Vector2i((uv.posmod(1.0) * size).round()))
		sums[part] += 0.2126 * c.r * colour.r + 0.7152 * c.g * colour.g + 0.0722 * c.b * colour.b
		counts[part] += 1
	return Vector2(sums[0] / maxi(counts[0], 1) if counts[0] > 0 else -1.0, sums[1] / maxi(counts[1], 1) if counts[1] > 0 else -1.0)


## The roughness a mapped material is drawn with in its glossiest tenth (the factor times the map's 10th-percentile texel,
## or the factor alone with no map) is at least [constant MAPPED_ROUGH_MIN]. The revolver's map dips to 0.09 (a tenth under
## 0.16) across the cylinder, which drew it as mirror chrome under the view light (FC judge r7a, "chrome cylinder").
func _mapped_roughness() -> void:
	var worst := INF
	var worst_at := ""
	for model in MODELS:
		var scene := load("res://addons/fc_weapons/assets/models/%s.glb" % model) as PackedScene
		if scene == null:
			continue
		var root := scene.instantiate()
		for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			if mesh.mesh == null:
				continue
			for i in mesh.mesh.get_surface_count():
				var source := mesh.mesh.surface_get_material(i) as BaseMaterial3D
				if source == null or source.metallic_texture == null or AwWeaponFinish.kind_of(source.resource_name) != &"":
					continue
				var drawn := source.duplicate() as BaseMaterial3D
				AwWeaponFinish.apply(drawn, METAL, 0.38, 0.6, 0.85, 1.4)
				var low := drawn.roughness * channel_low(drawn.roughness_texture, drawn.roughness_texture_channel)
				if low < worst:
					worst = low
					worst_at = "%s/%s" % [model, source.resource_name]
		root.free()
	suite._check("no mapped material is drawn glossier than roughness %.2f in its glossiest tenth (worst %.2f %s)"
			% [MAPPED_ROUGH_MIN, worst, worst_at], worst >= MAPPED_ROUGH_MIN - 0.001 and worst < INF)


## The 10th-percentile value of [param texture]'s [param channel] (0..1) on a 32x32 copy; 1.0 with no texture.
static func channel_low(texture: Texture2D, channel: BaseMaterial3D.TextureChannel) -> float:
	if texture == null:
		return 1.0
	var image := texture.get_image()
	if image == null:
		return 1.0
	image = image.duplicate() as Image
	if image.is_compressed():
		var _err := image.decompress()
	image.convert(Image.FORMAT_RGBA8)
	image.resize(32, 32, Image.INTERPOLATE_BILINEAR)
	var values: Array[float] = []
	for y in 32:
		for x in 32:
			var c := image.get_pixel(x, y)
			var v: float = [c.r, c.g, c.b, c.a, (c.r + c.g + c.b) / 3.0][int(channel)]
			values.append(v)
	values.sort()
	return values[values.size() / 10]


## The average sRGB luminance of [param texture], read off a 32x32 copy.
static func mean_luminance(texture: Texture2D) -> float:
	var image := texture.get_image()
	if image == null:
		return -1.0
	image = image.duplicate() as Image
	if image.is_compressed():
		var _err := image.decompress()
	image.convert(Image.FORMAT_RGBA8)
	image.resize(32, 32, Image.INTERPOLATE_BILINEAR)
	var sum := 0.0
	for y in 32:
		for x in 32:
			var c := image.get_pixel(x, y)
			sum += 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
	return sum / 1024.0


## A gun whose third-person copy is tinted (`world_tints`) is tinted the same in first person (`view_tints`, same material
## names), so the two copies do not differ (orange tan camo against dark wood).
func _world_view_same_finish() -> void:
	var missing := ""
	var pale := ""
	for id: StringName in AwWeaponArt.WEAPONS:
		var row := AwWeaponArt.row_of(id)
		for named: Variant in (row.get("world_tints", {}) as Dictionary):
			if not (row.get("view_tints", {}) as Dictionary).has(named):
				missing += " %s/%s" % [id, named]
				continue
			# The outside copy is matte in open light: a tint above the first-person one drew the grenade launcher near white.
			var world := (row["world_tints"][named] as Color).get_luminance()
			var view := (row["view_tints"][named] as Color).get_luminance()
			if world > maxf(view, 1.0) + 0.01:
				pale += " %s/%s %.2f over %.2f" % [id, named, world, view]
	suite._check("no world tint is brighter than the first-person one (pale:%s)" % pale, pale == "")
	suite._check("every world-tinted material is view-tinted too (missing:%s)" % missing, missing == "")


## A gun whose third-person scope housing is matte (`world_scope.housing_matte`) has a matte first-person housing too
## (`view.scope.housing_matte`): else aw_scope_housing leaves the tube glossy and it mirrors the sky as saturated blue.
func _world_view_same_housing() -> void:
	var missing := ""
	for id: StringName in AwWeaponArt.WEAPONS:
		var row := AwWeaponArt.row_of(id)
		var world := row.get("world_scope", {}) as Dictionary
		var view := (row.get("view", {}) as Dictionary).get("scope", {}) as Dictionary
		if world.get("housing_matte", false) and view.has("housing") and not view.get("housing_matte", false):
			missing += " %s" % id
	suite._check("every matte world scope housing has a matte view housing (missing:%s)" % missing, missing == "")
	# Every first-person housing is matte, world scope or not: a glossy one mirrors the sky as a fat blue ring round its lens.
	var glossy := ""
	for id: StringName in AwWeaponArt.WEAPONS:
		var view := (AwWeaponArt.row_of(id).get("view", {}) as Dictionary).get("scope", {}) as Dictionary
		if view.get("housing", false) is Array and not view.get("housing_matte", false):
			glossy += " %s" % id
	suite._check("every first-person scope housing is matte (glossy:%s)" % glossy, glossy == "")


## The sniper's code-built scope reads as a scope on the rifle, not a black capsule floating over it: two rings whose feet
## reach into the receiver (top 0.0915 in sniper_ph), three turrets, and fittings lighter than the matte tube.
func _sniper_scope_is_mounted() -> void:
	var style := (AwWeaponArt.row_of(&"sniper").get("view", {}) as Dictionary).get("scope", {}) as Dictionary
	var housing := ScopeHousing.build(style)
	var rings := 0
	var seated := 0
	var turrets := 0
	var tube := 0.0
	var trim := 1.0
	for node: Node in housing.get_children():
		var mi := node as MeshInstance3D
		var material := (mi.material_override if mi.material_override != null else mi.get_surface_override_material(0)) as StandardMaterial3D
		if mi.name == &"Body":
			tube = material.albedo_color.get_luminance()
			continue
		trim = minf(trim, material.albedo_color.get_luminance())
		if mi.name.begins_with("Ring"):
			rings += 1
		elif mi.name.begins_with("Turret"):
			turrets += 1
		elif mi.name.begins_with("Foot") and housing.position.y + (mi.transform * mi.mesh.get_aabb()).position.y < 0.0915:
			seated += 1
	housing.free()
	suite._check("the sniper scope has two rings seated on the receiver (rings %d, seated %d)" % [rings, seated], rings == 2 and seated == 2)
	suite._check("the sniper scope has turrets (%d) and fittings lighter than its tube (%.3f over %.3f)" % [turrets, trim, tube], turrets == 3 and trim > tube + 0.05)


## A row's `view_tints` never darken a textured first-person material below [constant VIEW_TONE_MIN] (texture times tinted
## colour, sRGB luminance): a near-black base loses to the sky's reflection and blue-grey ambient and the gun reads as
## dark navy. Untinted textured materials count too.
func _view_tone_floor() -> void:
	var dark := ""
	var counted := 0
	var seen := {}
	for id: StringName in AwWeaponArt.WEAPONS:
		var row := AwWeaponArt.row_of(id)
		var scene := load(str(row.get("model", ""))) as PackedScene if ResourceLoader.exists(str(row.get("model", ""))) else null
		if scene == null:
			continue
		var tints := row.get("view_tints", {}) as Dictionary
		var root := scene.instantiate()
		for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			if mesh.mesh == null:
				continue
			for i in mesh.mesh.get_surface_count():
				var source := mesh.mesh.surface_get_material(i) as BaseMaterial3D
				if source == null or source.albedo_texture == null:
					continue
				var key := "%s/%s" % [id, source.resource_name]
				if seen.has(key):
					continue
				seen[key] = true
				var drawn := source.duplicate() as BaseMaterial3D
				AwWeaponFinish.apply(drawn, METAL, 0.38, 0.6, 0.85, 1.4)
				AwWeaponFinish.tint(drawn, tints.get(String(source.resource_name), Color(0, 0, 0, 0)))
				var texture := mean_luminance(drawn.albedo_texture)
				if texture < 0.0:
					continue
				counted += 1
				var c := drawn.albedo_color
				var tone := texture * (0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b)
				if tone < (VIEW_TONE_MIN_JUDGED if id in JUDGED else VIEW_TONE_MIN):
					dark += " %s %.3f m%.2f" % [key, tone, drawn.metallic]
		root.free()
	suite._check("no view tint darkens a textured first-person material below %.2f (%.2f for the judged guns; %d measured; dark:%s)" % [VIEW_TONE_MIN, VIEW_TONE_MIN_JUDGED, counted, dark],
			counted >= 2 and dark == "")
## A carried copy is matte (`world_matte` at most [constant METAL]), melee rows too: at full metal the quad launcher's
## olive tubes mirror the sky as a dark-blue box and the knife's blade reads as saturated blue.
func _quad_world_matte() -> void:
	for role: StringName in [&"quad_launcher", &"knife"]:
		var art := AwWeaponVisual.make(role)
		AwArtDress.apply(art, AwWeaponArt.row_of(role))
		suite._check("the %s's third-person copy is matte (world_matte %.2f, at most %.2f)" % [role, art.world_matte, METAL],
				art.world_matte >= 0.0 and art.world_matte <= METAL)
	var shiny: Array[String] = []
	for id: StringName in AwWeaponArt.WEAPONS:
		var each := AwWeaponVisual.make(id)
		AwArtDress.apply(each, AwWeaponArt.row_of(id))
		if each.world_matte < 0.0 or each.world_matte > METAL:
			shiny.append(String(id))
	suite._check("every weapon's third-person copy is matte, not sky-silver (%d weapons; shiny: %s)" % [AwWeaponArt.WEAPONS.size(), ", ".join(shiny)],
			AwWeaponArt.WEAPONS.size() >= 20 and shiny.is_empty())


## Bare metal, wood and polymer carry a fine grain (roughness and normal noise): a flat "Metal" or "Wood" gets it in model
## space with roughness never below the factor's `1 - amount`; polymer gets a finer share (flat black reads as a cut-out);
## a textured surface is left alone, as triplanar mapping would move its base texture.
func _grain() -> void:
	var amount := 0.35
	var metal := StandardMaterial3D.new()
	metal.resource_name = "DarkMetal"
	AwWeaponFinish.apply(metal, METAL, 0.38, 0.6, 0.85, 1.4)
	var laid := AwWeaponFinish.grain(metal, amount, 6.0)
	var ramp := (metal.roughness_texture as NoiseTexture2D).color_ramp if metal.roughness_texture is NoiseTexture2D else null
	var low := ramp.get_color(0).r if ramp != null else -1.0
	suite._check("flat metal gets a triplanar grain whose roughness stays within [%.2f, 1] of its factor (low %.2f, normal %s)"
			% [1.0 - amount, low, metal.normal_enabled],
			laid and metal.uv1_triplanar and metal.normal_enabled and metal.normal_texture != null and absf(low - (1.0 - amount)) < 0.01)
	var polymer := StandardMaterial3D.new()
	polymer.resource_name = "Black"
	var textured := StandardMaterial3D.new()
	textured.resource_name = "Metal"
	textured.albedo_texture = PlaceholderTexture2D.new()
	var none := StandardMaterial3D.new()
	none.resource_name = "Wood"
	suite._check("polymer gets a finer grain (normal %.2f under metal's %.2f); a textured surface and a zero amount get none"
			% [polymer.normal_scale if AwWeaponFinish.grain(polymer, amount, 6.0) else -1.0, metal.normal_scale],
			polymer.roughness_texture != null and polymer.normal_scale > 0.0 and polymer.normal_scale < metal.normal_scale
			and not AwWeaponFinish.grain(textured, amount, 6.0) and not AwWeaponFinish.grain(none, 0.0, 6.0) and not textured.uv1_triplanar)


## Every surface of each judged gun's first-person model, made as [AwViewModel] makes it, carries a normal or detail normal
## map and a roughness that is not one constant (noise, or a texture whose 10th and 90th percentiles differ), so none reads
## as a flat slab. Glass and unknown materials are counted apart. The shotgun's `view_parts` pump is grained wood, no metal.
func _judged_detail() -> void:
	var flat := ""
	var surfaces := 0
	var guns := 0
	var wood := false
	var view_model := AwViewModel.new()
	for id: StringName in AwWeaponArt.WEAPONS:
		if not id in JUDGED:
			continue
		var row := AwWeaponArt.row_of(id)
		var scene := load(str(row.get("model", ""))) as PackedScene if ResourceLoader.exists(str(row.get("model", ""))) else null
		if scene == null:
			continue
		guns += 1
		var parts := row.get("view_parts", {}) as Dictionary
		var root := scene.instantiate()
		for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			if mesh.mesh == null:
				continue
			for i in mesh.mesh.get_surface_count():
				var source := mesh.mesh.surface_get_material(i) as BaseMaterial3D
				if source == null:
					continue
				var kind := AwWeaponFinish.kind_of(source.resource_name)
				if kind == AwWeaponFinish.GLASS or (kind == &"" and source.metallic_texture == null):
					continue
				var drawn := source.duplicate() as BaseMaterial3D
				AwWeaponFinish.apply(drawn, METAL, 0.38, 0.6, 0.85, 1.4)
				AwWeaponFinish.grain(drawn, view_model.finish_grain, view_model.finish_grain_scale)
				AwWeaponFinish.detail(drawn, view_model.finish_detail, view_model.finish_detail_scale)
				var part: Color = parts.get(String(mesh.name), Color(0, 0, 0, 0))
				if AwWeaponFinish.is_wood_colour(part):
					AwWeaponFinish.wood(drawn, view_model.finish_wood_grain)
					wood = wood or (id == &"shotgun" and drawn.metallic == 0.0 and drawn.detail_enabled and drawn.detail_albedo != null)
				surfaces += 1
				var normal := drawn.normal_enabled and (drawn.normal_texture != null or (drawn.detail_enabled and drawn.detail_normal != null))
				var spread := roughness_spread(drawn)
				if not normal or spread < ROUGH_SPREAD_MIN:
					flat += " %s/%s(n%s r%.2f)" % [id, source.resource_name, normal, spread]
		root.free()
	view_model.free()
	suite._check("every surface of the %d judged guns carries a normal or detail normal and a roughness spread of at least %.2f (%d surfaces; flat:%s)"
			% [JUDGED.size(), ROUGH_SPREAD_MIN, surfaces, flat], guns == JUDGED.size() and surfaces >= JUDGED.size() and flat == "")
	suite._check("the shotgun's wood-brown pump is drawn as grained wood with no metal (%s)" % wood, wood)


## Each judged gun's brightest textured first-person surface (texture times finish times `view_tints`, in linear light)
## averages at least [constant BASE_VALUE_MIN]: an sRGB tone floor alone passes guns drawn at 0.05 linear, which read
## near-black, receiver and barrel one dark mass with no metal.
func _judged_base_value() -> void:
	var low := ""
	var values := ""
	var guns := 0
	for id: StringName in JUDGED:
		var row := AwWeaponArt.row_of(id)
		var path := str(row.get("model", ""))
		if not ResourceLoader.exists(path):
			continue
		var scene := load(path) as PackedScene
		if scene == null:
			continue
		var art := AwWeaponVisual.make(id)
		AwArtDress.apply(art, row)
		var parts := row.get("view_parts", {}) as Dictionary
		var best := 0.0
		var root := scene.instantiate()
		for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			if mesh.mesh == null or parts.has(String(mesh.name)):
				continue
			for i in mesh.mesh.get_surface_count():
				var source := mesh.mesh.surface_get_material(i) as BaseMaterial3D
				if source == null or source.albedo_texture == null or AwWeaponFinish.kind_of(source.resource_name) == AwWeaponFinish.GLASS:
					continue
				var drawn := source.duplicate() as BaseMaterial3D
				AwWeaponFinish.apply(drawn, METAL, 0.38, 0.6, 0.85, 1.4)
				AwWeaponFinish.tint(drawn, art.view_tints.get(String(source.resource_name), Color(0, 0, 0, 0)))
				var colour := drawn.albedo_color.srgb_to_linear()
				var value := mean_linear_luminance(source.albedo_texture) * (0.2126 * colour.r + 0.7152 * colour.g + 0.0722 * colour.b)
				best = maxf(best, value)
		root.free()
		guns += 1
		values += " %s %.3f" % [id, best]
		if best < (BASE_VALUE_REVOLVER if id == &"revolver" else BASE_VALUE_MIN):
			low += " " + String(id)
	suite._check("each judged gun's brightest first-person surface draws at least %.2f linear, the revolver's %.3f (%s; low:%s)" % [BASE_VALUE_MIN, BASE_VALUE_REVOLVER, values, low],
			guns == JUDGED.size() and low == "")


## The least linear mean a judged gun's brightest first-person surface may draw at (see [method _judged_base_value]).
const BASE_VALUE_MIN := 0.13
## The revolver's own: at 0.13 its bare steel, with no dark furniture beside it, reads as washed-out pale metal.
const BASE_VALUE_REVOLVER := 0.065


## The average linear luminance of [param texture]: every texel of its top mip decoded from sRGB, then averaged. Read
## whole, so the figure is the texture's own whatever size the shipped tier is (a shrunken copy averages in sRGB space
## and point-samples, and moved the revolver across its limit between 2048 and 1024).
static func mean_linear_luminance(texture: Texture2D) -> float:
	var image := texture.get_image()
	if image == null:
		return -1.0
	image = image.duplicate() as Image
	if image.is_compressed():
		var _err := image.decompress()
	image.convert(Image.FORMAT_RGB8)
	var linear := PackedFloat32Array()
	for value in 256:
		linear.append(Color(value / 255.0, 0.0, 0.0).srgb_to_linear().r)
	var data := image.get_data()
	var count := image.get_width() * image.get_height()
	var sum := 0.0
	for i in count:
		sum += 0.2126 * linear[data[i * 3]] + 0.7152 * linear[data[i * 3 + 1]] + 0.0722 * linear[data[i * 3 + 2]]
	return sum / count


## The least spread a judged surface's roughness may have (90th minus 10th percentile, see [method roughness_spread]).
const ROUGH_SPREAD_MIN := 0.04


## How far [param material]'s drawn roughness varies: 1.0 for a generated noise (varied by construction; it is made on a
## thread, so not read back here), else the factor times the 90th minus the 10th percentile of its map; 0 with no map.
static func roughness_spread(material: BaseMaterial3D) -> float:
	var texture := material.roughness_texture
	if texture == null:
		return 0.0
	if texture is NoiseTexture2D:
		return 1.0
	var image := texture.get_image()
	if image == null:
		return 0.0
	image = image.duplicate() as Image
	if image.is_compressed():
		var _err := image.decompress()
	image.convert(Image.FORMAT_RGBA8)
	image.resize(32, 32, Image.INTERPOLATE_BILINEAR)
	var values: Array[float] = []
	var channel := int(material.roughness_texture_channel)
	for y in 32:
		for x in 32:
			var c := image.get_pixel(x, y)
			var v: float = [c.r, c.g, c.b, c.a, (c.r + c.g + c.b) / 3.0][channel]
			values.append(v)
	values.sort()
	return material.roughness * (values[values.size() * 9 / 10] - values[values.size() / 10])


## Every firearm's third-person copy, as it is drawn, averages at most [constant WORLD_TONE_MAX].
func _world_tone() -> void:
	var pale := ""
	var guns := 0
	for id: StringName in AwWeaponArt.WEAPONS:
		var row := AwWeaponArt.row_of(id)
		if str(row.get("motion", "")) in ["melee", "throw"]:
			continue
		var art := AwWeaponVisual.make(id)
		AwArtDress.apply(art, row)
		var scene := load(str(row.get("model", ""))) as PackedScene
		if scene == null:
			continue
		var root := scene.instantiate()
		var tone := _drawn_tone(art, root)
		root.free()
		if tone < 0.0:
			continue
		guns += 1
		if tone > WORLD_TONE_MAX:
			pale += " %s %.3f" % [id, tone]
	suite._check("no firearm's third-person copy averages over %.2f (%d read; pale:%s)" % [WORLD_TONE_MAX, guns, pale],
			guns >= 20 and pale == "")


## No firearm's third-person copy is a black cut-out in the shade, where only ambient light reaches it: at most
## [constant SHADE_SHARE] of its area draws under [constant SHADE_FLOOR], occlusion map and repainted parts counted.
func _world_shade() -> void:
	var black := ""
	var guns := 0
	for id: StringName in AwWeaponArt.WEAPONS:
		var row := AwWeaponArt.row_of(id)
		if str(row.get("motion", "")) in ["melee", "throw"]:
			continue
		var art := AwWeaponVisual.make(id)
		AwArtDress.apply(art, row)
		var scene := load(str(row.get("model", ""))) as PackedScene
		if scene == null:
			continue
		var root := scene.instantiate()
		var dark := 0.0
		var total := 0.0
		for face in _drawn_faces(art, root, true):
			total += face.x
			dark += face.x if face.y < SHADE_FLOOR else 0.0
		root.free()
		if total <= 0.0:
			continue
		guns += 1
		if dark / total > SHADE_SHARE:
			black += " %s %.2f" % [id, dark / total]
	suite._check("at most %.2f of any firearm's third-person copy is under %.2f in the shade (%d read; black:%s)" % [SHADE_SHARE,
			SHADE_FLOOR, guns, black], guns >= 20 and black == "")


## Every face of the drum shotgun's shared atlas reads its own material's metal: a bake margin once painted drum polymer over
## a fifth of the receiver and a third of the steel, and the gun looked blotched.
func _atlas_owned() -> void:
	var metal := {"aa12_receiver": 0.55, "aa12_polymer": 0.0, "aa12_steel": 1.0, "aa12_rail": 0.7}
	var path := str(AwWeaponArt.row_of(&"drum_shotgun").get("model", ""))
	var root := (load(path) as PackedScene).instantiate()
	var image := Image.new()  # the picture itself: a headless run's imported one is a 4 px stub
	var _err := image.load_jpg_from_buffer(FileAccess.get_file_as_bytes(path.get_basename() + "_aa12_metallicRoughness.jpg"))
	var area := {}
	var wrong := {}
	for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for i in mesh.mesh.get_surface_count():
			var mat := mesh.mesh.surface_get_material(i) as BaseMaterial3D
			if mat == null or not metal.has(mat.resource_name):
				continue
			var arrays := mesh.mesh.surface_get_arrays(i)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
			var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			for t in range(0, index.size(), 3):
				var a := points[index[t]]
				var size := (points[index[t + 1]] - a).cross(points[index[t + 2]] - a).length()
				var at := ((uvs[index[t]] + uvs[index[t + 1]] + uvs[index[t + 2]]) / 3.0).posmod(1.0) * Vector2(image.get_size())
				var off := absf(image.get_pixelv(Vector2i(at)).b - float(metal[mat.resource_name])) > 0.15
				area[mat.resource_name] = float(area.get(mat.resource_name, 0.0)) + size
				wrong[mat.resource_name] = float(wrong.get(mat.resource_name, 0.0)) + (size if off else 0.0)
	root.free()
	var bad := ""
	for id: String in area:
		if float(wrong[id]) / float(area[id]) > 0.05:
			bad += " %s %.2f" % [id, float(wrong[id]) / float(area[id])]
	suite._check("the drum shotgun's atlas gives each face its own material (%d of %d read; wrong:%s)" % [area.size(), metal.size(),
			bad], area.size() == metal.size() and bad == "")


## [param root]'s textured surfaces as [param art]'s third-person copy draws them: texture times colour, weighted by face
## area; -1 with none.
static func _drawn_tone(art: AwWeaponVisual, root: Node) -> float:
	var sum := 0.0
	var total := 0.0
	for face in _drawn_faces(art, root, false):
		sum += face.x * face.y
		total += face.x
	return sum / total if total > 0.0 else -1.0


## Each drawn face's (area, sRGB tone) with the row's `world_lift` mixed in. [param shade] counts the flat surfaces too and
## scales by the occlusion map, as ambient light alone shows the gun.
static func _drawn_faces(art: AwWeaponVisual, root: Node, shade: bool) -> PackedVector2Array:
	var out := PackedVector2Array()
	for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null:
			continue
		for i in mesh.mesh.get_surface_count():
			var source := mesh.mesh.surface_get_material(i)
			var drawn := AwWorldModel.world_override(art, String(mesh.name), source) as BaseMaterial3D
			if drawn == null:
				drawn = source as BaseMaterial3D
			if drawn == null or (drawn.albedo_texture == null and not shade):
				continue
			if drawn.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and drawn.albedo_texture == null:
				continue  # glass
			var image := _small(drawn.albedo_texture)
			var occlusion := _small(drawn.ao_texture if shade and drawn.ao_enabled else null)
			var lift := _small(drawn.detail_albedo if drawn.detail_enabled and drawn.detail_blend_mode == BaseMaterial3D.BLEND_MODE_MIX else null)
			if image == null and drawn.albedo_texture != null:
				continue
			var arrays := mesh.mesh.surface_get_arrays(i)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var uvs := PackedVector2Array()
			if arrays[Mesh.ARRAY_TEX_UV] != null:
				uvs = arrays[Mesh.ARRAY_TEX_UV]
			var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var colour := drawn.albedo_color
			for t in range(0, index.size(), 3):
				var a := points[index[t]]
				var area := (points[index[t + 1]] - a).cross(points[index[t + 2]] - a).length()
				var at := Vector2i.ZERO
				if not uvs.is_empty():
					at = Vector2i((((uvs[index[t]] + uvs[index[t + 1]] + uvs[index[t + 2]]) / 3.0).posmod(1.0) * 63.0).floor())
				var c := (image.get_pixelv(at) if image != null else Color.WHITE) * colour
				if lift != null:
					var grey := lift.get_pixelv(at)
					c = c.srgb_to_linear().lerp(grey.srgb_to_linear(), grey.a).linear_to_srgb()
				if occlusion != null:
					c = (c.srgb_to_linear() * occlusion.get_pixelv(at)[int(drawn.ao_texture_channel) % 4]).linear_to_srgb()
				var _full := out.append(Vector2(area, 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b))
	return out


## [param texture] at 64 x 64, uncompressed; null without one.
static func _small(texture: Texture2D) -> Image:
	if texture == null or texture.get_image() == null:
		return null
	var image := texture.get_image().duplicate() as Image
	if image.is_compressed():
		var _err := image.decompress()
	image.convert(Image.FORMAT_RGBA8)
	image.resize(64, 64, Image.INTERPOLATE_BILINEAR)
	return image


## A mesh the first-person model repaints flat (`view_parts`) is repainted on the third-person copy too.
func _world_parts() -> void:
	var missing := ""
	var parts := 0
	var steel := StandardMaterial3D.new()
	for id: StringName in AwWeaponArt.WEAPONS:
		var art := AwWeaponVisual.make(id)
		AwArtDress.apply(art, AwWeaponArt.row_of(id))
		for part: String in art.view_parts:
			parts += 1
			var drawn := AwWorldModel.world_override(art, part, steel) as BaseMaterial3D
			if drawn == null or drawn.albedo_texture != null or not is_equal_approx(drawn.albedo_color.h, (art.view_parts[part] as Color).h):
				missing += " %s/%s" % [id, part]
	suite._check("every first-person repainted part is repainted in third person (%d; missing:%s)" % [parts, missing],
			parts > 0 and missing == "")
