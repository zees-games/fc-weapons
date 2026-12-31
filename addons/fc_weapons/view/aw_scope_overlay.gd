@tool
class_name AwScopeOverlay
extends "res://addons/gs_weapon/view/gs_weapon_scope_overlay.gd"

## What a player sees through a scope; the drawing and the exports live in gs-weapon's shared
## overlay (`view/gs_weapon_scope_overlay.gd`), which zee-gs-weapons' [ZeeScopeOverlay] also
## extends. A game puts one of these in its HUD and calls [method follow] with its [AwViewModel]
## each frame.

var _own_style: Dictionary = {}
## The hash of the style last taken from a view; the same style is not put back and taken again.
var _own_style_hash := {}.hash()
## The view and the style object of the last full [method follow]: while the scope stays down and both are the same objects,
## only [member mode] is taken (the HUD reads it), and the first frame of the next aim-in takes everything again.
var _down_view := 0
var _down_style: Variant = null
## gs-sim's GSSimReticle, which writes the view's [code]reticle_ray[/code] each frame; null with an older native.
var ray_solver: Object = null

const NO_LENS: Dictionary = {}


func _ready() -> void:
	super._ready()
	if ClassDB.class_exists(&"GSSimReticle"):
		ray_solver = ClassDB.instantiate(&"GSSimReticle")
		add_child(ray_solver)

## Where the lens and reticle sit off centre, in lens radii (x right, y down); [method follow] takes it from the view.
var motion := Vector2.ZERO

## The least the scope body's lens radius is, as a share of the screen's height: the ocular is a few dozen pixels at the
## hip, too small to read the zoomed picture in, so the lens is drawn at least this big around the same centre.
@export_range(0.0, 0.5) var body_min_radius := 0.13

## How dark the world outside a lens-view scope goes at full aim (0 leaves it clear), so the scope reads as looked through
## and not as a small disc on an open screen. A style may set it per gun.
@export_range(0.0, 1.0) var shade := 0.7

## Where the shade is full, in lens radii, round a scope body: it starts at the lens and leaves the housing readable.
const BODY_SHADE_REACH := 2.0

## The pale edge round the dark reticle, so it reads on a dark target as well as a bright one.
@export var reticle_halo := Color(0.92, 0.94, 0.96, 0.45)
## How far the edge reaches past a line on each side, pixels at 1080p.
@export_range(0.0, 4.0) var reticle_halo_width := 1.25

## The view whose scope is drawn as its body (AwViewModel.scope_ocular_points), or null for the flat lens.
var _body_view: Object = null
## How much of the [member shade] is clear because the player moves. It is the view's `scope_clear` in both looks, while the
## picture's own [member clear] is 0 on a scope body: behind that glass is the inside of the tube, not the world.
var _shade_clear := 0.0
## The glass's drawn-frame clock, and its count when the lens picture was last allocated (-1 while the lens is off).
const _Glass := preload("aw_scope_glass.gd")
var _native_glass := _Glass
var _lens_armed := -1

# The full aim's picture size from the first frame, and no shadow atlas: the lens would redraw every lit caster into
# it for a picture a few hundred pixels across.
func _init() -> void:
	lens_full_size = true
	lens_shadows = false


## A new camera changes the lens's zoom, so the next [method follow] takes everything again, even with the scope down.
func bind_camera(camera: Camera3D, hide_layers: int = 0) -> void:
	super.bind_camera(camera, hide_layers)
	_down_view = 0


## Takes the view's state, then sets the lens camera so the glass magnifies: the shared overlay
## spreads the zoomed camera's whole frame over the lens, which on screen is barely bigger than the hip view.
func follow(view: Object) -> void:
	GSSimScopeLens.follow_arena(self, view)


## The shade's triangles, {points, colors, indices}: a ramp ring from [param radius] to [param reach] radii and a solid
## ring from there past the far corner of a [param screen]-sized overlay.
static func shade_mesh(centre: Vector2, radius: float, reach: float, screen: Vector2, alpha: float) -> Dictionary[String, Variant]:
	const STEPS := 96
	var mid := radius * maxf(reach, 1.0)
	var far := maxf(mid, screen.length()) * 1.1
	var inner_alpha := alpha if reach <= 1.0 else 0.0
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for i in STEPS:
		var dir := Vector2.from_angle(TAU * float(i) / float(STEPS))
		points.append_array([centre + dir * radius, centre + dir * mid, centre + dir * far])  # perf-lint: allow alloc one screen-space mesh per redraw of the one local scope overlay
		colors.append_array([Color(0.0, 0.0, 0.0, inner_alpha), Color(0.0, 0.0, 0.0, alpha), Color(0.0, 0.0, 0.0, alpha)])  # perf-lint: allow alloc one screen-space mesh per redraw of the one local scope overlay
		var a := i * 3
		var b := ((i + 1) % STEPS) * 3
		for ring in 2:
			indices.append_array([a + ring, a + ring + 1, b + ring + 1, a + ring, b + ring + 1, b + ring])  # perf-lint: allow alloc one screen-space mesh per redraw of the one local scope overlay
	return {"points": points, "colors": colors, "indices": indices}  # perf-lint: allow alloc one screen-space mesh per redraw of the one local scope overlay


## The share of the main camera's [param fov] (vertical degrees) the lens camera takes so a lens
## [param share] of the screen's height tall shows the world [param zoom] times the hip view's size.
static func lens_fov_share(fov: float, zoom: float, share: float) -> float:
	if fov <= 0.0 or fov >= 179.0:
		return zoom
	var half := tan(deg_to_rad(fov) * 0.5) * zoom * share
	return rad_to_deg(2.0 * atan(half)) / fov
