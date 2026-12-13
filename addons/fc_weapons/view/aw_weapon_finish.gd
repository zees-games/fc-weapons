class_name AwWeaponFinish
extends RefCounted

## What a gun's surfaces are made of, told apart: bare metal, polymer, wood and glass shade
## differently under the same light, which is most of what keeps a low-poly gun from reading as
## a box. The imported materials carry only a flat colour and a roughness of 0.75, so every
## surface of every gun was one dull plastic; this sets metallic and roughness per material
## name ("Metal", "DarkMetal", "Black", "Wood", "Glass", "Green"...), and leaves a material it
## does not recognise (a Kenney colormap, a launcher's texture) exactly as imported.
##
## [b]No texture is added.[/b] Factors only, so nothing here needs to survive pack delivery.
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
			material.metallic = minf(material.metallic, clampf(metal_amount, 0.0, 1.0))
			material.metallic_specular = minf(material.metallic_specular, 0.5)
			material.roughness_texture = null
			material.roughness = MAPPED_ROUGH
			return true

	if kind != GLASS and lift != 1.0:
		var c := material.albedo_color
		material.albedo_color = Color(
			minf(1.0, c.r * lift), minf(1.0, c.g * lift), minf(1.0, c.b * lift), c.a)
	return true


## Multiplies [param by] (alpha 0 = none) into [param material]'s base colour, its texture kept: the view model's per-row
## tint (`view_tints`).
static func tint(material: BaseMaterial3D, by: Color) -> void:
	if by.a <= 0.0:
		return
	var c := material.albedo_color
	material.albedo_color = Color(c.r * by.r, c.g * by.g, c.b * by.b, c.a)
