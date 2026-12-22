extends RefCounted

## The suite's mapped-finish section: a model whose material the finish does not know by name but which carries its own
## metal map (the revolver, the service pistol, the grenade launcher's body) is drawn in first person with its metallic
## factor no higher than the finish's bare metal. Left at the import's 1.0 the revolver's bright map clipped to white
## chrome in the sun and the launcher's dark one mirrored the sky as flat navy (FC judge, 2026-12-12). Reports through
## the suite's `_begin`, `_check` and `_end`.

const MODELS := ["revolver", "pistol_ph", "grenade_launcher"]
## The view model's default bare-metal factor (aw_view_model_materials.gd, finish_metal).
const METAL := 0.4
## The brightest the revolver's first-person base colour averages (texture times colour, sRGB luminance).
const VIEW_TONE_MAX := 0.42
## The glossiest a mapped material may be drawn (roughness, see [method _mapped_roughness]); AwWeaponFinish.MAPPED_ROUGH.
const MAPPED_ROUGH_MIN := 0.5
## The revolver's grip panels are drawn at most this share of its frame's tone (see [method _revolver_grip]).
const GRIP_TONE_RATIO := 0.6
## And at least this share: near-black paint over the walnut read as a hole in the handle, the backstrap a lone wire.
const GRIP_TONE_FLOOR := 0.25
## The grip panels' mean occlusion is at least this: at 0 no ambient light reaches them and any wood draws black.
const GRIP_OPEN_MIN := 0.6
## The darkest a textured first-person material may average (texture times colour, sRGB luminance; see [method _view_tone_floor]).
const VIEW_TONE_MIN := 0.15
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
	_view_tone(&"revolver", "revolver")
	_view_tone(&"pistol", "pistol_ph")
	_revolver_grip()
	_world_view_same_finish()
	_world_view_same_housing()
	_view_tone_floor()
	_grain()
	_judged_detail()
	_judged_base_value()
	_quad_world_matte()
	suite._end()


## A sidearm's metal as drawn in first person (the row's `view_tints` times its texture) averages no brighter than
## [constant VIEW_TONE_MAX] (sRGB luminance), and its third-person copy is matte and tinted: untinted, the revolver's
## first-person gun clipped to chalk white and outshone a dark room, and the carried one mirrored the sky as pale cyan
## (FC judge 2026-12-12); the service pistol's bare steel read as near-white blown-out metal the same way (2026-12-15).
func _view_tone(role: StringName, model: String) -> void:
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
	suite._check("the %s's first-person base colour averages at most %.2f (drawn %.3f, %s)" % [role, VIEW_TONE_MAX, tone, named],
			tone >= 0.0 and tone <= VIEW_TONE_MAX)
	var tinted := art.world_tints.has(named)
	suite._check("the %s's third-person copy is matte (world_matte %.2f, at most %.2f) and tinted by name (%s)" % [role, art.world_matte, METAL, tinted],
			art.world_matte >= 0.0 and art.world_matte <= METAL and tinted)


## The revolver's grip panels as drawn in first person (texture, any `view_regions`, times its tint) read darker
## than its frame, and not black: [constant GRIP_TONE_FLOOR] to [constant GRIP_TONE_RATIO] of the frame's tone. The panels are measured where the
## mesh puts them (the body's triangles below the trigger guard, on its sides), sampled at each triangle's texture
## coordinate, so a region painted in the wrong place still fails. The source paints them pearl, which in first person
## read as a pale untextured plank wider than the hand (FC judge 2026-12-12, D2/D3).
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
## names): the sniper's first-person model was orange tan camo while the carried one was dark wood (FC judge 2026-12-14).
func _world_view_same_finish() -> void:
	var missing := ""
	for id: StringName in AwWeaponArt.WEAPONS:
		var row := AwWeaponArt.row_of(id)
		for named: Variant in (row.get("world_tints", {}) as Dictionary):
			if not (row.get("view_tints", {}) as Dictionary).has(named):
				missing += " %s/%s" % [id, named]
	suite._check("every world-tinted material is view-tinted too (missing:%s)" % missing, missing == "")


## A gun whose third-person scope housing is matte (`world_scope.housing_matte`) has a matte first-person housing too
## (`view.scope.housing_matte`): without it aw_scope_housing leaves the tube glossy and it mirrored the sky as saturated
## blue in the sniper's first-person view (FC judge 2026-12-14).
func _world_view_same_housing() -> void:
	var missing := ""
	for id: StringName in AwWeaponArt.WEAPONS:
		var row := AwWeaponArt.row_of(id)
		var world := row.get("world_scope", {}) as Dictionary
		var view := (row.get("view", {}) as Dictionary).get("scope", {}) as Dictionary
		if world.get("housing_matte", false) and view.has("housing") and not view.get("housing_matte", false):
			missing += " %s" % id
	suite._check("every matte world scope housing has a matte view housing (missing:%s)" % missing, missing == "")
	# Every first-person housing is matte, world scope or not: the Rail Rifle's glossy one mirrored the sky as a fat blue
	# ring round its lens (owner footage 2026-12-14, "the modern looking sniper").
	var glossy := ""
	for id: StringName in AwWeaponArt.WEAPONS:
		var view := (AwWeaponArt.row_of(id).get("view", {}) as Dictionary).get("scope", {}) as Dictionary
		if view.get("housing", false) is Array and not view.get("housing_matte", false):
			glossy += " %s" % id
	suite._check("every first-person scope housing is matte (glossy:%s)" % glossy, glossy == "")


## A row's `view_tints` never darken a textured first-person material below [constant VIEW_TONE_MIN] (its texture times
## the tinted colour, sRGB luminance). The sniper's dark-wood tint (0.5, 0.4, 0.34) over its camo texture drew the stock and
## receiver at 0.11 with the mapped finish's metallic 0.4: in the sun the near-black base lost to the blue sky's reflection
## and the blue-grey ambient, and the gun read as dark navy (FC judge 2026-12-14). Untinted textured materials count too: the
## smg, drum shotgun, grenade launcher and bullpup drew parts at 0.06 to 0.13 with no tint at all (judge 2026-12-14).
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
## A carried copy is matte (`world_matte` at most [constant METAL]): the quad launcher's olive tubes kept the model's full metal
## and mirrored the sky as a long dark-blue box (FC judge 2026-12-14); the knife's blade read as saturated blue in third
## person (FC knife judge 2026-12-18), a melee row's matte being dropped before it was read.
func _quad_world_matte() -> void:
	for role: StringName in [&"quad_launcher", &"knife"]:
		var art := AwWeaponVisual.make(role)
		AwArtDress.apply(art, AwWeaponArt.row_of(role))
		suite._check("the %s's third-person copy is matte (world_matte %.2f, at most %.2f)" % [role, art.world_matte, METAL],
				art.world_matte >= 0.0 and art.world_matte <= METAL)


## Bare metal, wood and polymer carry a fine grain (roughness and normal noise, item 4 "weapon material flat"): a flat-coloured
## "Metal" or "Wood" gets it in the model's own space and its roughness never dips below the factor's
## `1 - amount`; polymer gets a finer share of it (a flat-black grip read as a cut-out, FC judge rm14); a textured surface is
## left alone, as triplanar mapping would move its base texture.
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


## Every surface of each judged gun's first-person model, made as [AwViewModel] makes it (finish, grain, detail at the
## defaults), carries a normal map or a detail normal and a roughness that is not one constant: a generated noise, or a
## texture whose 10th and 90th percentiles differ. The judged guns read as flat-shaded prototype slabs (smg, lmg, revolver,
## shotgun, launcher, rifle; FC judge rm14), their own roughness maps dropped for 0.55 and no detail on any surface. Glass and
## a material the finish does not know (a colour atlas) are counted apart. The shotgun's wood-brown pump (`view_parts`) is
## drawn as grained wood (its detail layer the wood map, no metal), not a flat orange-brown block (rm14).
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


## Each judged gun's brightest textured first-person surface (texture times finish times `view_tints`, both in linear
## light) averages at least [constant BASE_VALUE_MIN]. The sRGB tone floor passed while the guns drew at 0.05 linear,
## which the real-match judge read as near-black: receiver and barrel one dark mass with no metal (shotgun, smg, launcher,
## revolver; FC judge vb5b 2026-12-18).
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
		if best < BASE_VALUE_MIN:
			low += " " + String(id)
	suite._check("each judged gun's brightest first-person surface draws at least %.2f linear (%s; low:%s)" % [BASE_VALUE_MIN, values, low],
			guns == JUDGED.size() and low == "")


## The least linear mean a judged gun's brightest first-person surface may draw at (see [method _judged_base_value]).
const BASE_VALUE_MIN := 0.13


## The average linear luminance of [param texture] (its sRGB texels decoded), read off a 32x32 copy.
static func mean_linear_luminance(texture: Texture2D) -> float:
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
			var c := image.get_pixel(x, y).srgb_to_linear()
			sum += 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
	return sum / 1024.0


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
