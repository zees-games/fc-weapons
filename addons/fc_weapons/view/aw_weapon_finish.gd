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
const MAPPED_METAL_SCALE := 0.4
## The range a mapped material's own roughness map is stretched into (its 10th to 90th percentile): never under
## [constant MAPPED_ROUGH]'s floor of glossiness, so no texel draws chrome, yet worn steel still reads from a matte grip.
const MAPPED_ROUGH_LOW := 0.38
const MAPPED_ROUGH_HIGH := 0.9
## The side the stretched roughness copy is made at: roughness is low frequency, and the copy is a per-byte loop once per texture.
const MAPPED_ROUGH_SIZE := 1024
## The side the percentiles are counted on; the stretch itself is native [Image] work, so the drawn map keeps its detail.
const MAPPED_SAMPLE_SIZE := 256
const MAPPED_SAMPLE_TEXELS := MAPPED_SAMPLE_SIZE * MAPPED_SAMPLE_SIZE
## A flat grey blended over the stretched copy, squeezing 0..1 into the roughness range: alpha 1 - (HIGH - LOW), LOW / alpha.
const MAPPED_VEIL := Color(0.7917, 0.7917, 0.7917, 0.52)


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
	return ClassDB.class_call_static(&"GSSimRigHooks", &"finish_apply", material, metal_amount, metal_rough, polymer_rough, wood_rough, lift, false)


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
	return ClassDB.class_call_static(&"GSSimRigHooks", &"finish_grain", material, amount, scale, false)


static func _grain_roughness(amount: float) -> NoiseTexture2D:
	return GSSimRigHooks.finish_map("grain", amount, false)


static func _grain_normal_map() -> NoiseTexture2D:
	return GSSimRigHooks.finish_map("grain_normal", 0.0, false)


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
	return ClassDB.class_call_static(&"GSSimRigHooks", &"finish_detail", material, amount, scale, false)


## Draws [param material] (a view part recoloured flat, `view_parts`) as oiled wood: dark and light grain running along the
## barrel in its detail layer, and no metal. The shotgun's pump drew as one flat orange-brown block (FC judge rm14).
## [param scale] is how many grain lines a model unit holds across the grain.
static func wood(material: BaseMaterial3D, scale: float) -> void:
	GSSimRigHooks.finish_wood(material, scale)


## True when [param colour] reads as wood (a warm, saturated mid brown): which flat `view_parts` colour [method wood] draws.
static func is_wood_colour(colour: Color) -> bool:
	return GSSimRigHooks.wood_colour(colour)


static func _detail_albedo_map(amount: float) -> NoiseTexture2D:
	return GSSimRigHooks.finish_map("wear", amount, false)


static func _detail_normal_map() -> NoiseTexture2D:
	return GSSimRigHooks.finish_map("wear_normal", 0.0, false)


static func _wood_albedo_map() -> NoiseTexture2D:
	return GSSimRigHooks.finish_map("wood", 0.0, false)


static func _wood_normal_map() -> NoiseTexture2D:
	return GSSimRigHooks.finish_map("wood_normal", 0.0, false)


## The stretched copies [method _remapped_roughness] made, by source texture and channel (null: not readable).
static var _remapped: Dictionary[String, Texture2D] = {}


## [param source]'s [param channel] read back, its 10th to 90th percentile stretched into [constant MAPPED_ROUGH_LOW] to
## [constant MAPPED_ROUGH_HIGH], as a copy made once per texture, the same channel holding it; null without one or when it cannot be read.
# hot-script: hook texture tier change, once per copy on model load or a settings change
static func _remapped_roughness(source: Texture2D, channel: int) -> Texture2D:
	return GSSimRigHooks.finish_remap(source, channel)


static func _remapped_copy(source: Texture2D, channel: int, side: int) -> Texture2D:
	return GSSimRigHooks.finish_remap_copy(source, channel, side)


## The mean luminance (sRGB, 0 to 1) [param material]'s base colour is painted at, its texture included; the colour alone when
## that cannot be read back. Reads the texture, so ask once per material.
# hot-script: once per source material, when an attachment is first fitted
static func mean_paint(material: BaseMaterial3D) -> float:
	return GSSimRigHooks.optic_paint(material)


## Multiplies [param by] (alpha 0 = none) into [param material]'s base colour, its texture kept: the view model's per-row
## tint (`view_tints`).
static func tint(material: BaseMaterial3D, by: Color) -> void:
	ClassDB.class_call_static(&"GSSimRigHooks", &"finish_tint", material, by)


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
	GSSimRigHooks.finish_regions(material, regions)


# hot-script: hook texture tier change, once per copy on model load or a settings change
static func _painted_of(source: Texture2D, regions: Array) -> Texture2D:  # perf-lint: allow untyped_array the row's plain data
	var side := TextureTiers.copy_side(PAINT_SIZE_MAX)
	var key := "%d|%s|%d" % [source.get_instance_id(), regions, side]  # perf-lint: allow string_build once per surface and tier
	if not _painted.has(key):
	return GSSimRigHooks.finish_painted(source, regions)


## [param source] with [param regions] blended over it, or null when it cannot be read back.
static func _painted_copy(source: Texture2D, regions: Array, limit: int) -> Texture2D:  # perf-lint: allow untyped_array the row's plain data
	var read := source.get_image()
	if read == null or read.is_empty():
	return GSSimRigHooks.finish_painted_copy(source, regions, limit)


