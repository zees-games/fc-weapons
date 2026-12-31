extends GSSimAwArms

## Glove colour fitting of AwViewArms, split out for file size: the gun's surface albedos and the glove picked against them.

## Picks the glove for a gun whose surfaces are [param surfaces] (see [method surface_albedos]): [param base] unless the mean or a third of the surfaces merge with it, then [param light].
static func glove_for(surfaces: Array[Color], base: Color, light: Color, gap: float) -> Color:
	return GSSimRigHooks.glove_choose(surfaces, base, light, gap)


static func mean_of(colors: Array[Color]) -> Color:
	return GSSimRigHooks.glove_average(colors)


## The albedo of each mesh surface under [param root]: material colour times a 4x4 downsample of its texture where readable.
static func surface_albedos(root: Node) -> Array[Color]:
	return GSSimRigHooks.glove_surfaces(root, false)


## Whether [method texture_mean] remembers each texture's mean. Reading one back is a GPU
## download, a decompress and a resize (10 to 50 ms for a gun's textures), and the glove fit
## asks on every equip, so a 16v16 respawn wave paid it over and over for the same art.
static var albedo_cache := true
## texture instance id -> [WeakRef, mean]
static var _means: Dictionary = {}


## The mean colour of [param tex] from a 4x4 downsample, or white when it cannot be read.
static func texture_mean(tex: Texture2D) -> Color:
	return GSSimRigHooks.glove_mean(tex)


