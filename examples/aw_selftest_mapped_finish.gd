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
const VIEW_TONE_MAX := 0.35
## The glossiest a mapped material may be drawn (roughness, see [method _mapped_roughness]); AwWeaponFinish.MAPPED_ROUGH.
const MAPPED_ROUGH_MIN := 0.5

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
	_revolver_tone()
	suite._end()


## The revolver's painted nickel as drawn in first person (the row's `view_tints` times its texture) averages no brighter
## than [constant VIEW_TONE_MAX] (sRGB luminance), and its third-person copy is matte and tinted: untinted, the first-person
## gun clipped to chalk white and outshone a dark room, and the carried one mirrored the sky as pale cyan (FC judge 2026-12-12).
func _revolver_tone() -> void:
	var row := AwWeaponArt.row_of(&"revolver")
	var art := AwWeaponVisual.make(&"revolver")
	AwArtDress.apply(art, row)
	var scene := load("res://addons/fc_weapons/assets/models/revolver.glb") as PackedScene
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
	suite._check("the revolver's first-person base colour averages at most %.2f (drawn %.3f, %s)" % [VIEW_TONE_MAX, tone, named],
			tone >= 0.0 and tone <= VIEW_TONE_MAX)
	var tinted := art.world_tints.has(named)
	suite._check("the revolver's third-person copy is matte (world_matte %.2f, at most %.2f) and tinted by name (%s)" % [art.world_matte, METAL, tinted],
			art.world_matte >= 0.0 and art.world_matte <= METAL and tinted)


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
