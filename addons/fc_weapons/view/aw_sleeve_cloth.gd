extends RefCounted

## The sleeve's cloth, drawn in code (no source-pack art): a diagonal twill with a heavier ripstop thread every few, a
## little hash grain and a darker seam band, as a tileable tone near the sleeve's own colour. The arm mesh has no UVs, so
## [AwRiggedArm] lays it triplanar; a flat dark colour with a near-white noise on it read as a bare cylinder.
## No `class_name`: [AwRiggedArm] preloads it by path.

## The texture's side in pixels, and how many pixels a ripstop thread repeats on.
const SIDE := 64
const RIPSTOP := 16
## The tone of a thread's lit and shaded face, of a ripstop thread and of the seam, against the sleeve colour (1 = as is).
const LIT := 1.0
const SHADED := 0.68
const RIP := 0.45
const SEAM := 0.55

static var _cache: Texture2D


## The tone of the pixel at [param x], [param y]: pure, so a suite can read the pattern without an image.
static func tone(x: int, y: int) -> float:
	var v := LIT if ((x + y) & 3) < 2 else SHADED
	if x % RIPSTOP == 0 or y % RIPSTOP == 0:
		v = RIP
	elif (x + 2 * y) % 32 == 0:
		v = SEAM
	# Grain: a hash of the cell, a few percent either way.
	var h := float(((x * 73856093) ^ (y * 19349663)) & 255) / 255.0
	return clampf(v * (0.94 + h * 0.12), 0.0, 1.0)


## The cloth as a mipmapped texture, built once.
static func texture() -> Texture2D:
	if _cache != null:
		return _cache
	var image := Image.create(SIDE, SIDE, true, Image.FORMAT_RGB8)
	for y in SIDE:
		for x in SIDE:
			var t := tone(x, y)
			image.set_pixel(x, y, Color(t, t, t))
	image.generate_mipmaps()
	_cache = ImageTexture.create_from_image(image)
	return _cache
