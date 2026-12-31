extends RefCounted

## The sleeve's cloth drawn in code (no source-pack art): twill with ripstop threads, grain and a seam band, tileable near the
## sleeve's colour; a flat colour with noise reads as a bare cylinder. The arm mesh has no UVs, so [AwRiggedArm] lays it
## triplanar. No `class_name`: preloaded by path.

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
	return GSSimRigHooks.sleeve_tone(x, y)


## The cloth as a mipmapped texture, built once.
static func texture() -> Texture2D:
	return GSSimRigHooks.sleeve_cloth()


