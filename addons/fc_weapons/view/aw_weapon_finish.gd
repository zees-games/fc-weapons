class_name AwWeaponFinish
extends RefCounted

## What a gun's surfaces are made of, told apart: bare metal, polymer, wood and glass shade
## differently under the same light, which is most of what keeps a low-poly gun from reading as
## a box. The imported materials carry only a flat colour and a roughness of 0.75, so every
## surface of every gun was one dull plastic; this sets metallic and roughness per material
## name ("Metal", "DarkMetal", "Black", "Wood", "Glass", "Green"...), and leaves a material it
## does not recognise (a Kenney colormap, a launcher's texture) exactly as imported.
##
## [b]No texture file is added.[/b] Factors, plus [method grain]'s noise generated at run time, so nothing here needs to
## survive pack delivery.
## Every amount is an exported field on [AwViewModel] (`finish_*`), handed in as arguments.

const METAL := &"metal"
const POLYMER := &"polymer"
const WOOD := &"wood"
const GLASS := &"glass"
## A material the finish does not know by name that carries its own metal map (a scanned or painted model's one texture
## set). Its metallic factor scales the map: left at the import's 1.0 a bright map clipped to white chrome in the sun (the
## revolver, the pistol's slide) and a dark one mirrored the sky as flat navy (the grenade launcher; FC judge 2026-12-12).
const MAPPED := &"mapped"
## The roughness a mapped material is drawn with, its own roughness map dropped. The engine multiplies the factor into the
## map, so no factor can lift a map's glossy texels: the revolver's dips to 0.09 across the cylinder and drew it as mirror
## chrome under the view light (FC judge r7a). The metal map still tells steel from the grip.
const MAPPED_ROUGH := 0.55
## Scales the metal cap of a mapped material: a dark metal texel at the full cap mirrored the world sky, so the pump shotgun's
## steel went from silver to navy as the view pitched (FC judge, shotgun D4). Less metal reads from the key light instead.
const MAPPED_METAL_SCALE := 0.25


## Which kind a material name is, or an empty name when it is not one of these.
static func kind_of(material_name: String) -> StringName:
	var n := material_name.to_lower()
	if n.contains("glass"):
		return GLASS
	if n.contains("wood"):
		return WOOD
	if n.contains("metal"):
		return METAL
	# Main, MainDark and MainLight are the carbine family's receiver (painted steel); Grey is the
	# SMG's slide; Black and Green are moulded polymer.
	if n.begins_with("main") or n == "grey":
		return METAL
	if n == "black" or n == "green":
		return POLYMER
	# The fitted attachments' (assets/attachments) own names: nickel hardware, moulded polymer, dark rubber and steel. Left
	# unfinished they kept a metallic factor of 0.9 with nothing to reflect, which read as flat grey.
	if n == "nickel":
		return METAL
	if n == "polymer" or n == "dark":
		return POLYMER
	return &""


## Sets [param material] up for its kind. True when it changed anything.
##
## [param metal_amount] is the metallic factor of bare metal, and the three roughnesses are
## each kind's. A metal with no environment to reflect looks black, so the metallic factor is
## kept modest and the albedo lifted a little ([param lift], 1 = as authored).
static func apply(
	material: BaseMaterial3D, metal_amount: float, metal_rough: float,
	polymer_rough: float, wood_rough: float, lift: float
) -> bool:
	var kind := kind_of(material.resource_name)
	if kind == &"" and material.metallic_texture != null:
		kind = MAPPED
	if kind == &"":
		return false

	match kind:
		METAL:
			material.metallic = clampf(metal_amount, 0.0, 1.0)
			material.roughness = clampf(metal_rough, 0.0, 1.0)
			material.metallic_specular = 0.7
		POLYMER:
			material.metallic = 0.0
			material.roughness = clampf(polymer_rough, 0.0, 1.0)
		WOOD:
			material.metallic = 0.0
			material.roughness = clampf(wood_rough, 0.0, 1.0)
		GLASS:
			material.metallic = 0.2
			material.roughness = 0.08
		MAPPED:
			# Only capped: the map keeps telling bare steel from the grip, and the painted albedo is not lifted.
			material.metallic = minf(material.metallic, clampf(metal_amount, 0.0, 1.0) * MAPPED_METAL_SCALE)
			material.metallic_specular = minf(material.metallic_specular, 0.25)
			material.roughness_texture = null
			material.roughness = MAPPED_ROUGH
			return true

	if kind != GLASS and lift != 1.0:
		var c := material.albedo_color
		material.albedo_color = Color(
			minf(1.0, c.r * lift), minf(1.0, c.g * lift), minf(1.0, c.b * lift), c.a)
	return true


## The shared grain maps [method grain] lays on bare metal and wood: a roughness map whose texels stay in
## `[1 - amount, 1]` (the engine multiplies it into the roughness factor) and a normal map of the same noise. Generated
## once at run time from a [FastNoiseLite], so there is still no file to deliver with a pack.
static var _grain_rough: Dictionary[int, NoiseTexture2D] = {}
static var _grain_normal: NoiseTexture2D = null
## The noise's side in texels, and its feature size (frequency per texel).
const GRAIN_SIZE := 128
const GRAIN_FREQUENCY := 0.06


## Breaks up a flat-coloured metal or wood surface: the finish only set factors, so a receiver read as one even grey
## plate with a single highlight (FC judge, item 4 "weapon material flat"). [param amount] (0 = none) is how far the
## roughness dips below the factor and the normal map's strength; [param scale] is how many times the grain repeats per
## model unit. Laid on in the model's own space (triplanar), as these imported surfaces carry no usable UVs, and only on
## a material with no base texture of its own, because triplanar mapping moves every UV1 texture. True when it changed it.
static func grain(material: BaseMaterial3D, amount: float, scale: float) -> bool:
	if amount <= 0.0 or material.albedo_texture != null or material.roughness_texture != null or material.normal_enabled:
		return false
	var kind := kind_of(material.resource_name)
	if kind != METAL and kind != WOOD:
		return false
	material.roughness_texture = _grain_roughness(amount)
	material.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	material.normal_enabled = true
	material.normal_texture = _grain_normal_map()
	material.normal_scale = clampf(amount, 0.0, 1.0)
	material.uv1_triplanar = true
	material.uv1_world_triplanar = false
	material.uv1_scale = Vector3.ONE * maxf(scale, 0.01)
	material.uv1_triplanar_sharpness = 4.0
	return true


static func _grain_noise() -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = GRAIN_FREQUENCY
	noise.fractal_octaves = 3
	noise.seed = 2213
	return noise


static func _grain_roughness(amount: float) -> NoiseTexture2D:
	var key := roundi(clampf(amount, 0.0, 1.0) * 1000.0)
	if not _grain_rough.has(key):
		var ramp := Gradient.new()
		ramp.set_color(0, Color.WHITE * (1.0 - clampf(amount, 0.0, 1.0)))
		ramp.set_color(1, Color.WHITE)
		var texture := NoiseTexture2D.new()
		texture.width = GRAIN_SIZE
		texture.height = GRAIN_SIZE
		texture.seamless = true
		texture.noise = _grain_noise()
		texture.color_ramp = ramp
		_grain_rough[key] = texture
	return _grain_rough[key]


static func _grain_normal_map() -> NoiseTexture2D:
	if _grain_normal == null:
		_grain_normal = NoiseTexture2D.new()
		_grain_normal.width = GRAIN_SIZE
		_grain_normal.height = GRAIN_SIZE
		_grain_normal.seamless = true
		_grain_normal.as_normal_map = true
		_grain_normal.bump_strength = 4.0
		_grain_normal.noise = _grain_noise()
	return _grain_normal


## Multiplies [param by] (alpha 0 = none) into [param material]'s base colour, its texture kept: the view model's per-row
## tint (`view_tints`).
static func tint(material: BaseMaterial3D, by: Color) -> void:
	if by.a <= 0.0:
		return
	var c := material.albedo_color
	material.albedo_color = Color(c.r * by.r, c.g * by.g, c.b * by.b, c.a)


## The painted copies [method paint_regions] made, by source texture and regions; kept for good, as the view materials are.
static var _painted: Dictionary[String, Texture2D] = {}

## The largest side a painted copy keeps: it is an uncompressed texture, so a 2K source is drawn from a 1K copy.
const PAINT_SIZE_MAX := 1024

## Paints [param regions] (`[Rect2 in texture coordinates, Color]` pairs, the colour's alpha how much) over
## [param material]'s base texture, on a copy made once per texture and regions: the view model's `view_regions`. A
## texture that cannot be read back (a compressed format this platform cannot decompress) is left as it is.
static func paint_regions(material: BaseMaterial3D, regions: Array) -> void:  # perf-lint: allow untyped_array the row's plain data
	var source := material.albedo_texture
	if regions.is_empty() or source == null:
		return
	var key := "%d|%s" % [source.get_instance_id(), regions]  # perf-lint: allow string_build once per surface, on equip
	if not _painted.has(key):
		_painted[key] = _painted_copy(source, regions)
	if _painted[key] != null:
		material.albedo_texture = _painted[key]


## [param source] with [param regions] blended over it, or null when it cannot be read back.
static func _painted_copy(source: Texture2D, regions: Array) -> Texture2D:  # perf-lint: allow untyped_array the row's plain data
	var read := source.get_image()
	if read == null or read.is_empty():
		return null
	var image := read.duplicate() as Image  # perf-lint: allow alloc once per texture and regions, the copy is kept
	if image.is_compressed() and image.decompress() != OK:
		return null
	image.clear_mipmaps()
	image.convert(Image.FORMAT_RGBA8)
	var side := maxi(image.get_width(), image.get_height())
	if side > PAINT_SIZE_MAX:
		image.resize(image.get_width() * PAINT_SIZE_MAX / side, image.get_height() * PAINT_SIZE_MAX / side, Image.INTERPOLATE_BILINEAR)
	var size := Vector2(image.get_width(), image.get_height())
	for region: Variant in regions:
		var pair := region as Array
		if pair == null or pair.size() < 2 or not (pair[0] is Rect2) or not (pair[1] is Color):
			continue
		var uv := pair[0] as Rect2
		var rect := Rect2i(Vector2i((uv.position * size).round()), Vector2i((uv.size * size).round()))
		rect = rect.intersection(Rect2i(Vector2i.ZERO, Vector2i(size)))
		if rect.size.x <= 0 or rect.size.y <= 0:
			continue
		var paint := Image.create(rect.size.x, rect.size.y, false, Image.FORMAT_RGBA8)  # perf-lint: allow alloc once per region, the copy is kept
		paint.fill(pair[1] as Color)
		image.blend_rect(paint, Rect2i(Vector2i.ZERO, rect.size), rect.position)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)
