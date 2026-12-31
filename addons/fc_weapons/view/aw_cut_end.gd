extends RefCounted
## Closes a gun cut off for the aim with the outline the cut really has, as a machined end: the outline filled at the cut, and proud of it
## a bevelled panel, a socket ring and two screws. A hull of the cut wrapped the carbine's side knob, so its whole plate leaned to that side.
## Built once per gun and cut, then cached with the split mesh. Works in millimetres: the polygon calls drop triangles as small as a gun's in metres.

## Adds the closed end for [param cuts] (pairs of points, metres: one edge of the outline each) to [param front] as its last surface.
## What lies under [param least_y] is left open: the gun goes on there.
static func add(front: ArrayMesh, cuts: PackedVector2Array, z: float, least_y: float) -> void:
	GSSimRigHooks.stock_end(front, cuts, z, least_y)


## The closed outlines (mm, counter-clockwise) the cut edges [param cuts] make, overlapping and nested ones merged into one.
static func outlines(cuts: PackedVector2Array, least_y: float) -> Array[PackedVector2Array]:
	return GSSimRigHooks.stock_outlines(cuts, least_y)


## Where [param outline] has the most room on the gun's own middle plane: (y, clearance), clearance 0 when the plane misses it.
static func room(outline: PackedVector2Array) -> Vector2:
	return GSSimRigHooks.stock_room(outline)
