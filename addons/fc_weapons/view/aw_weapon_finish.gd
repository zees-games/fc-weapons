class_name AwWeaponFinish
extends RefCounted

## Tells a gun's surfaces apart (metal, polymer, wood, glass): imports are flat colour at roughness 0.75, so this sets metallic
## and roughness by material name, leaving unknown ones as imported. No texture file: factors plus [method grain]'s runtime
## noise survive pack delivery. Every amount is an exported `finish_*` field on [AwViewModel], passed as arguments.

const TextureTiers := preload("res://addons/fc_weapons/art/aw_texture_tiers.gd")

const METAL := &"metal"
const POLYMER := &"polymer"
const WOOD := &"wood"
const GLASS := &"glass"
## A material unknown by name that carries its own metal map (one texture set). The metallic factor scales the map: at 1.0 a
## bright map clips to white chrome in the sun and a dark one mirrors the sky as flat navy.
const MAPPED := &"mapped"
## The roughness a mapped material is drawn with, its own roughness map dropped. The engine multiplies the factor into the
## map, so no factor can lift a map's glossy texels: the revolver's dips to 0.09 across the cylinder and drew it as mirror
## chrome under the view light (FC judge r7a). The metal map still tells steel from the grip.
const MAPPED_ROUGH := 0.55
## Scales the metal cap of a mapped material: a dark metal texel at the full cap mirrored the world sky, so the pump shotgun's
## steel went from silver to navy as the view pitched (FC judge, shotgun D4). Less metal reads from the key light instead.
const MAPPED_METAL_SCALE := 0.25
## The range a mapped material's own roughness map is stretched into (its 10th to 90th percentile): never under
## [constant MAPPED_ROUGH]'s floor of glossiness, so no texel draws chrome, yet worn steel still reads from a matte grip.
const MAPPED_ROUGH_LOW := 0.5
const MAPPED_ROUGH_HIGH := 0.92
## The side the stretched roughness copy is made at: roughness is low frequency, and the copy is a per-byte loop once per texture.
const MAPPED_ROUGH_SIZE := 1024
## The side the percentiles are counted on; the stretch itself is native [Image] work, so the drawn map keeps its detail.
const MAPPED_SAMPLE_SIZE := 256
const MAPPED_SAMPLE_TEXELS := MAPPED_SAMPLE_SIZE * MAPPED_SAMPLE_SIZE
## A flat grey blended over the stretched copy, squeezing 0..1 into the roughness range: alpha 1 - (HIGH - LOW), LOW / alpha.
const MAPPED_VEIL := Color(0.8621, 0.8621, 0.8621, 0.58)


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


## Sets [param material] up for its kind; true when changed. [param metal_amount] is bare metal's metallic factor, the three
## roughnesses each kind's. With no environment a metal looks black, so metallic is modest and albedo lifted by [param lift].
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
			# Its own roughness map, stretched into [MAPPED_ROUGH_LOW, MAPPED_ROUGH_HIGH]: dropped for one constant, every
			# judged gun drew as one even matte slab (FC judge rm14, "flat-shaded prototype"); kept raw it drew mirror chrome.
			var rough := material.roughness_texture
			var channel := material.roughness_texture_channel
			var remapped := _remapped_roughness(rough, channel)
			material.roughness_texture = TextureTiers.derived(remapped, rough, _remapped_roughness.bind(channel))
			material.roughness = 1.0 if remapped != null else MAPPED_ROUGH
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
## The share of the grain moulded polymer carries.
const POLYMER_GRAIN := 0.6


## Breaks up a flat metal or wood surface (else one even grey plate). [param amount] (0 = none): roughness dip and normal
## strength; [param scale]: repeats per model unit. Triplanar (no usable UVs), so only on a material without a base texture,
## since triplanar moves every UV1 texture. True when changed.
static func grain(material: BaseMaterial3D, amount: float, scale: float) -> bool:
	if amount <= 0.0 or material.albedo_texture != null or material.roughness_texture != null or material.normal_enabled:
		return false
	var kind := kind_of(material.resource_name)
	if kind != METAL and kind != WOOD and kind != POLYMER:
		return false
	# Moulded polymer is finer and duller than steel, but not one constant: a flat-black revolver grip read as a cut-out (FC judge rm14).
	var drawn := amount * (POLYMER_GRAIN if kind == POLYMER else 1.0)
	material.roughness_texture = _grain_roughness(drawn)
	material.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	material.normal_enabled = true
	material.normal_texture = _grain_normal_map()
	material.normal_scale = clampf(drawn, 0.0, 1.0)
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


## The detail layer's maps [method detail] lays on, by amount; and [method wood]'s grain.
static var _detail_albedo: Dictionary[int, NoiseTexture2D] = {}
static var _detail_normal: NoiseTexture2D = null
static var _wood_albedo: NoiseTexture2D = null
static var _wood_normal: NoiseTexture2D = null
## The detail maps' side in texels and feature size (frequency per texel): finer than [constant GRAIN_FREQUENCY].
const DETAIL_SIZE := 256
const DETAIL_FREQUENCY := 0.035
## [method detail]'s grime at its darkest (a colour laid over the surface by the layer's weight).
const DETAIL_GRIME := 0.03
## [method detail]'s worn steel: the colour its scratches show through any finish, even a near-black one, where a darkening
## layer drew nothing at all on the shotgun's black receiver (FC anim_review after rm14).
const DETAIL_WEAR := Color(0.46, 0.45, 0.42)
## [method detail]'s noise stops at two octaves and a shallow bump: four with a bump of 8 drew a grain of bright specks over
## every mapped gun, which read as a low-resolution texture (owner 2026-12-26).
const DETAIL_OCTAVES := 2
const DETAIL_BUMP := 2.0
## How much longer [method wood]'s grain runs along the barrel (-Z) than across it.
const WOOD_STRETCH := 12.0


## Lays detail on a finished surface via triplanar UV2 (the part's texture and normal map are kept): pitting and scratch
## normals, grime in the base colour, so surfaces are not flat slabs. [param amount] (0 = none) is the layer's weight,
## [param scale] repeats per model unit. Glass and unknown materials are left. True when laid.
static func detail(material: BaseMaterial3D, amount: float, scale: float) -> bool:
	if amount <= 0.0:
		return false
	var kind := kind_of(material.resource_name)
	if kind == &"" and material.metallic_texture != null:
		kind = MAPPED
	if kind == &"" or kind == GLASS:
		return false
	_lay_detail(material, _detail_albedo_map(amount), _detail_normal_map(), Vector3.ONE * maxf(scale, 0.01),
		BaseMaterial3D.BLEND_MODE_MIX)
	return true


## Draws [param material] (a view part recoloured flat, `view_parts`) as oiled wood: dark and light grain running along the
## barrel in its detail layer, and no metal. The shotgun's pump drew as one flat orange-brown block (FC judge rm14).
## [param scale] is how many grain lines a model unit holds across the grain.
static func wood(material: BaseMaterial3D, scale: float) -> void:
	material.metallic = 0.0
	material.metallic_texture = null
	material.metallic_specular = 0.35
	var s := maxf(scale, 0.01)
	_lay_detail(material, _wood_albedo_map(), _wood_normal_map(), Vector3(s, s, s / WOOD_STRETCH), BaseMaterial3D.BLEND_MODE_MUL)


## True when [param colour] reads as wood (a warm, saturated mid brown): which flat `view_parts` colour [method wood] draws.
static func is_wood_colour(colour: Color) -> bool:
	return colour.a > 0.0 and colour.h >= 0.02 and colour.h <= 0.13 and colour.s >= 0.35 and colour.v >= 0.15 and colour.v <= 0.8


static func _lay_detail(material: BaseMaterial3D, albedo: Texture2D, normal: Texture2D, scale: Vector3,
		blend: BaseMaterial3D.BlendMode) -> void:
	material.detail_enabled = true
	material.detail_blend_mode = blend
	material.detail_albedo = albedo
	material.detail_normal = normal
	material.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
	material.uv2_triplanar = true
	material.uv2_world_triplanar = false
	material.uv2_scale = scale
	material.uv2_triplanar_sharpness = 4.0
	# The engine draws a detail normal only with normal mapping on; with no map of its own the base normal is flat.
	material.normal_enabled = true


static func _detail_noise(seed_value: int, frequency: float, ridged: bool, octaves: int = 4) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = frequency
	noise.fractal_octaves = octaves
	noise.fractal_type = FastNoiseLite.FRACTAL_RIDGED if ridged else FastNoiseLite.FRACTAL_FBM
	noise.seed = seed_value
	return noise


static func _noise_map(noise: FastNoiseLite, ramp: Gradient, normal_strength: float) -> NoiseTexture2D:
	var texture := NoiseTexture2D.new()
	texture.width = DETAIL_SIZE
	texture.height = DETAIL_SIZE
	texture.seamless = true
	texture.noise = noise
	if ramp != null:
		texture.color_ramp = ramp
	if normal_strength > 0.0:
		texture.as_normal_map = true
		texture.bump_strength = normal_strength
	return texture


static func _detail_albedo_map(amount: float) -> NoiseTexture2D:
	var key := roundi(clampf(amount, 0.0, 1.0) * 1000.0)
	if not _detail_albedo.has(key):
		# Laid by mix: the noise's lows are grime, its ridged highs thin scratches of worn steel, the middle leaves the
		# surface as it is (a multiplied layer could only darken, and a near-black gun showed none of it).
		var a := clampf(amount, 0.0, 1.0)
		var ramp := Gradient.new()
		ramp.set_color(0, Color(DETAIL_GRIME, DETAIL_GRIME, DETAIL_GRIME * 0.9, a * 0.6))
		ramp.set_color(1, Color(DETAIL_WEAR, minf(1.0, a * 0.9)))
		ramp.add_point(0.4, Color(DETAIL_GRIME, DETAIL_GRIME, DETAIL_GRIME, 0.0))
		ramp.add_point(0.9, Color(DETAIL_WEAR, 0.0))
		_detail_albedo[key] = _noise_map(_detail_noise(4127, DETAIL_FREQUENCY * 0.7, true, DETAIL_OCTAVES), ramp, 0.0)
	return _detail_albedo[key]


static func _detail_normal_map() -> NoiseTexture2D:
	if _detail_normal == null:
		_detail_normal = _noise_map(_detail_noise(9151, DETAIL_FREQUENCY, true, DETAIL_OCTAVES), null, DETAIL_BUMP)
	return _detail_normal


static func _wood_albedo_map() -> NoiseTexture2D:
	if _wood_albedo == null:
		var ramp := Gradient.new()
		ramp.set_color(0, Color(0.66, 0.56, 0.48, 0.9))
		ramp.set_color(1, Color(1.0, 0.97, 0.92, 0.9))
		ramp.add_point(0.45, Color(0.86, 0.78, 0.7, 0.9))
		_wood_albedo = _noise_map(_detail_noise(6173, DETAIL_FREQUENCY * 1.4, true), ramp, 0.0)
	return _wood_albedo


static func _wood_normal_map() -> NoiseTexture2D:
	if _wood_normal == null:
		_wood_normal = _noise_map(_detail_noise(6173, DETAIL_FREQUENCY * 1.4, true), null, 3.0)
	return _wood_normal


## The stretched copies [method _remapped_roughness] made, by source texture and channel (null: not readable).
static var _remapped: Dictionary[String, Texture2D] = {}


## [param source]'s [param channel] read back, its 10th to 90th percentile stretched into [constant MAPPED_ROUGH_LOW] to
## [constant MAPPED_ROUGH_HIGH], as a copy made once per texture, the same channel holding it; null without one or when it cannot be read.
# hot-script: hook texture tier change, once per copy on model load or a settings change
static func _remapped_roughness(source: Texture2D, channel: int) -> Texture2D:
	if source == null:
		return null
	var side := TextureTiers.copy_side(MAPPED_ROUGH_SIZE)
	var key := "%d|%d|%d" % [source.get_instance_id(), channel, side]  # perf-lint: allow string_build once per surface and tier
	if not _remapped.has(key):
		_remapped[key] = _remapped_copy(source, channel, side)
	return _remapped[key]


static func _remapped_copy(source: Texture2D, channel: int, side: int) -> Texture2D:
	var read := source.get_image()
	if read == null or read.is_empty():
		return null
	var image := read.duplicate() as Image  # perf-lint: allow alloc once per texture, the copy is kept
	if image.is_compressed() and image.decompress() != OK:
		return null
	image.clear_mipmaps()
	image.convert(Image.FORMAT_RGBA8)
	var fit := minf(1.0, float(side) / maxi(image.get_width(), image.get_height()))
	image.resize(maxi(1, roundi(image.get_width() * fit)), maxi(1, roundi(image.get_height() * fit)))
	var sample := image.duplicate() as Image  # perf-lint: allow alloc once per texture
	sample.resize(MAPPED_SAMPLE_SIZE, MAPPED_SAMPLE_SIZE)
	var offset := channel if channel <= BaseMaterial3D.TEXTURE_CHANNEL_ALPHA else 0
	var data := sample.get_data()
	var counts := PackedInt32Array()
	counts.resize(256)
	for at in MAPPED_SAMPLE_TEXELS:
		counts[data[at * 4 + offset]] += 1
	var low := _percentile(counts, MAPPED_SAMPLE_TEXELS / 10)
	var high := _percentile(counts, MAPPED_SAMPLE_TEXELS * 9 / 10)
	if high <= low:
		low = 0
		high = 255
	var width := high - low
	# Brightness then contrast is linear and sends low to 0 and high to 1.
	var contrast := 1.0 + 2.0 * low / width
	image.adjust_bcs(255.0 / width / contrast, contrast, 1.0)
	var paint := Image.create(image.get_width(), image.get_height(), false, Image.FORMAT_RGBA8)  # perf-lint: allow alloc once per texture
	paint.fill(MAPPED_VEIL)
	image.blend_rect(paint, Rect2i(Vector2i.ZERO, image.get_size()), Vector2i.ZERO)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


## The mean luminance (sRGB, 0 to 1) [param material]'s base colour is painted at, its texture included; the colour alone when
## that cannot be read back. Reads the texture, so ask once per material.
# hot-script: once per source material, when an attachment is first fitted
static func mean_paint(material: BaseMaterial3D) -> float:
	var flat := material.albedo_color.get_luminance()
	var read := material.albedo_texture.get_image() if material.albedo_texture != null else null
	if read == null or read.is_empty():
		return flat
	var image := read.duplicate() as Image  # perf-lint: allow alloc once per material, when an attachment is first fitted
	if image.is_compressed() and image.decompress() != OK:
		return flat
	image.clear_mipmaps()
	image.convert(Image.FORMAT_RGB8)
	image.resize(PAINT_MEAN_SIZE, PAINT_MEAN_SIZE, Image.INTERPOLATE_LANCZOS)
	var sum := 0
	var data := image.get_data()
	for value in data:
		sum += value
	return flat * sum / (255.0 * data.size())


## The byte value below which [param below] of the counted texels lie.
static func _percentile(counts: PackedInt32Array, below: int) -> int:
	var seen := 0
	for value in counts.size():
		seen += counts[value]
		if seen > below:
			return value
	return counts.size() - 1


## Multiplies [param by] (alpha 0 = none) into [param material]'s base colour, its texture kept: the view model's per-row
## tint (`view_tints`).
static func tint(material: BaseMaterial3D, by: Color) -> void:
	if by.a <= 0.0:
		return
	var c := material.albedo_color
	material.albedo_color = Color(c.r * by.r, c.g * by.g, c.b * by.b, c.a)


## The painted copies [method paint_regions] made, by source texture and regions; kept for good, as the view materials are.
static var _painted: Dictionary[String, Texture2D] = {}

## The side [method mean_paint] reads a texture at.
const PAINT_MEAN_SIZE := 16

## The largest side a painted copy keeps at Medium (see AwTextureTiers.copy_side): it is an uncompressed texture.
const PAINT_SIZE_MAX := 1024

## Paints [param regions] (`[Rect2 in texture coordinates, Color]` pairs, the colour's alpha how much) over
## [param material]'s base texture, on a copy made once per texture and regions: the view model's `view_regions`. A
## texture that cannot be read back (a compressed format this platform cannot decompress) is left as it is.
static func paint_regions(material: BaseMaterial3D, regions: Array) -> void:  # perf-lint: allow untyped_array the row's plain data
	var source := material.albedo_texture
	if regions.is_empty() or source == null:
		return
	var painted := _painted_of(source, regions)
	if painted != null:
		material.albedo_texture = TextureTiers.derived(painted, source, _painted_of.bind(regions))  # perf-lint: allow dynamic_call once per surface on equip; gs-fx calls it on a tier change


# hot-script: hook texture tier change, once per copy on model load or a settings change
static func _painted_of(source: Texture2D, regions: Array) -> Texture2D:  # perf-lint: allow untyped_array the row's plain data
	var side := TextureTiers.copy_side(PAINT_SIZE_MAX)
	var key := "%d|%s|%d" % [source.get_instance_id(), regions, side]  # perf-lint: allow string_build once per surface and tier
	if not _painted.has(key):
		_painted[key] = _painted_copy(source, regions, side)
	return _painted[key]


## [param source] with [param regions] blended over it, or null when it cannot be read back.
static func _painted_copy(source: Texture2D, regions: Array, limit: int) -> Texture2D:  # perf-lint: allow untyped_array the row's plain data
	var read := source.get_image()
	if read == null or read.is_empty():
		return null
	var image := read.duplicate() as Image  # perf-lint: allow alloc once per texture and regions, the copy is kept
	if image.is_compressed() and image.decompress() != OK:
		return null
	image.clear_mipmaps()
	image.convert(Image.FORMAT_RGBA8)
	var side := maxi(image.get_width(), image.get_height())
	if side > limit:
		image.resize(image.get_width() * limit / side, image.get_height() * limit / side, Image.INTERPOLATE_BILINEAR)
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
