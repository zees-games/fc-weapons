extends RefCounted
## Splits a gun's stock off its body mesh so the aim can fade it out (at the sights it fills the lower view); vertices are shared, triangles dealt in two.
## Cut keys: `clip` cuts on the plane and closes the end with a machined plate (`tube`: an open dark tube, only for a launcher's breech, on a gun it reads as a muzzle);
## `past` lets the aimed eye stand where the stock was; `also` cuts further meshes there; `grip` [y, z] keeps what lies below y and ahead of z whole in the hand; `drop` y fades what lies below it too, wherever it is along the gun (a grip that is part of the body mesh).

const CutEnd := preload("res://addons/fc_weapons/view/aw_cut_end.gd")
const NODE_NAME := "ads_stock"
## The split meshes by source mesh and cut, so a second view of the same gun does not walk its triangles again.
static var _cache: Dictionary = {}


## Makes the `ads_stock` sibling of the mesh named `cut["node"]` holding the triangles behind `cut["z"]` (model metres,
## the stock is toward +z), and leaves the rest on the original. Returns the stock node; null when the cut does not apply.
## Calling it again returns the node it made.
static func split(root: Node, cut: Dictionary) -> MeshInstance3D:
	return GSSimRigHooks.split_stock(root, cut)
