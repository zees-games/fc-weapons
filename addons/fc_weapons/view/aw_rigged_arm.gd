class_name AwRiggedArm
extends GSSimAwRig

## One first-person arm from assets/arms/arms-rigged.glb, posed in code: two-bone IK, hand on its grip, fingers curled. The
## file is a right arm (a mirrored basis draws the left). Grip type is one number, the radius the fingers wrap, nothing per
## weapon. Flex axis is derived from the rest pose ([code]d x n[/code]), since bone roll depends on the exporter.

## Where the file's two surfaces are named, so a game's colours land on the right one.
const SURFACE_GLOVE := "Glove"
const SURFACE_SLEEVE := "Sleeve"
const Cloth := preload("aw_sleeve_cloth.gd")

## The forearm's scale, uniform so the hand keeps its size under a counter-scale (non-uniform does not survive the wrist's
## rotation); the IK uses the scaled bone. Kept at the file's length: longer makes a forearm over 2.5 hands long, and the
## sleeve's width is set in [code]aw_arm_slim.gd[/code].
const FOREARM_SCALE := 1.0
const FINGERS: Array[String] = ["index", "middle", "ring", "pinky"]

## The sleeve slimmed to a forearm's proportions (the file's is a cone twice the fist's width). By path, not by class_name.
const ArmSlim := preload("aw_arm_slim.gd")

var skeleton: Skeleton3D = null

var _upper := -1
var _fore := -1
var _hand := -1
var _chains := {}          # finger name -> Array[int] of its three joints
var _thumb: Array[int] = []
var _l_upper := 0.1
var _l_fore := 0.1
var _rest_global: Array[Basis] = []
var _rest_origin: Array[Vector3] = []
var _dir_rest: Array[Vector3] = []  # each bone's rest direction, toward its child
var _hand_frame := Basis.IDENTITY   # columns: finger direction, palm normal, little-finger side
var _palm_offset := Vector3.ZERO    # palm centre from the wrist, rest, global
var _seg_len := {}                  # bone index -> its segment length
var _glove_mat: StandardMaterial3D = null
var _sleeve_mat: StandardMaterial3D = null
var _ready_ok := false
## Cloth and leather detail (a triplanar bump, tone variation, a rim); false is the flat colour. Set before [method setup].
var detail := true



## Takes an instantiated model and finds its parts. False if it is not the arm this expects.
func setup(model: Node3D, glove: Color, sleeve: Color, layer: int) -> bool:
	return GSSimRigHooks.rigged_setup(self, model, glove, sleeve, layer, false)


## Recolours the two surfaces, for a game that changes its hands after building.
func set_colors(glove: Color, sleeve: Color) -> void:
	if _glove_mat != null:
		_glove_mat.albedo_color = glove
	if _sleeve_mat != null:
		_sleeve_mat.albedo_color = sleeve


func is_ready() -> bool:
	return _ready_ok


## The arm's full length from shoulder to wrist, in the file's own units (metres).
func reach_length() -> float:
	return _l_upper + _l_fore


func _measure_rest() -> void:
	GSSimRigHooks.rigged_measure(self)


## The first child bone, or -1: a chain's direction is toward it.
func _child_of(bone: int) -> int:
	var children := skeleton.get_bone_children(bone)
	if children.is_empty():
		return -1
	# The hand has the palm bones and the thumb as children; its own direction is toward the
	# middle finger's palm bone.
	if bone == _hand:
		return skeleton.find_bone("palm_middle")
	return children[0]


func _material(colour: Color, roughness: float, _layer: int, weave: float = 0.0, cloth: Texture2D = null) -> StandardMaterial3D:
	return GSSimRigHooks.rigged_material(self, colour, roughness, weave, false, cloth)


## Paints each surface by its material's name, draws on the view layer and on top of the gun.
func _paint(root: Node, layer: int) -> void:
	GSSimRigHooks.rigged_paint(self, root, layer)


## A tileable noise, as a normal map or as a tone near white (so the colour stays the material's).
static func _noise(as_normal: bool, bump: float) -> Texture2D:
	return GSSimRigHooks.rigged_noise(as_normal, bump, false)


