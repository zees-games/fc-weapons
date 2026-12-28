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
var _lens_armed := -1

## A new camera changes the lens's zoom, so the next [method follow] takes everything again, even with the scope down.
func bind_camera(camera: Camera3D, hide_layers: int = 0) -> void:
	super.bind_camera(camera, hide_layers)
	_down_view = 0


## Takes the view's state, then sets the lens camera so the glass magnifies: the shared overlay
## spreads the zoomed camera's whole frame over the lens, which on screen is barely bigger than the hip view.
func follow(view: Object) -> void:
	# A weapon's style keys go back to the overlay's own values first, so the next gun does not keep the last one's look.
	var style: Dictionary = view.scope_style()
	var same := _down_view == view.get_instance_id() and is_same(style, _down_style) and not style.has("mode")
	if same and fraction <= 0.0 and view.scope_fraction() <= 0.0:
		mode = view.scope_mode if "scope_mode" in view else mode
		return
	_down_view = view.get_instance_id()
	_down_style = style
	var style_hash := style.hash()
	if style_hash != _own_style_hash:
		_own_style_hash = style_hash
		for key: Variant in style:
			if key is String and key in self and not _own_style.has(key):
				_own_style[key] = get(key)
		for key: String in _own_style:
			set(key, _own_style[key])
	super.follow(view)
	_body_view = view if view.has_method(&"scope_ocular_points") and not (view.scope_ocular_points() as Dictionary).is_empty() else null
	_shade_clear = clear
	if _body_view != null:
		clear = 0.0
	var body := _body_lens() if fraction > 0.0 else NO_LENS
	if is_instance_valid(_source) and size.y > 0.0:
		var share := minf(size.x, size.y) * lens_circle * lens_scale / size.y
		share = share if body.is_empty() else 2.0 * float(body["radius"]) / size.y
		lens_zoom = lens_fov_share(_source.fov, view.aim_fov_scale(), share)
	if _body_view != null and fraction > 0.0:
		queue_redraw()
	# The scope body moves in the 3D hands, so the lens follows its ocular and not the drawn motion.
	var moved: Vector2 = view.scope_offset() if view.has_method(&"scope_offset") and _body_view == null else Vector2.ZERO
	if not moved.is_equal_approx(motion):
		motion = moved
		queue_redraw()


## The shared lens, without the omni and spot shadow atlas a new SubViewport carries: the lens would redraw
## every lit caster into it for a picture a few hundred pixels across.
func _sync_lens() -> void:
	_sync_full_size()
	if _port != null and _port.positional_shadow_atlas_size != 0:
		_port.positional_shadow_atlas_size = 0


## The shared sync, with the full aim's picture size from the first frame: the shared one grows with [member fraction], a new
## and undrawn target on nearly every frame of the raise.
# hot-script: wraps the shared overlay's viewport sync, engine calls with nothing to compute natively
func _sync_full_size() -> void:
	var live := lens_active()
	var before := _port.size if _port != null else Vector2i.ZERO
	var raised := fraction
	if live:
		fraction = 1.0
	super._sync_lens()
	fraction = raised
	# Kept while the scope is down: the target keeps its last picture, so the next raise has one on its first frame.
	if live and (_lens_armed < 0 or _port.size != before):
		_lens_armed = _Glass.drawn_frame()


## The lens's picture, or null until the target it is in has been rendered: before that it shows whatever the memory held.
# hot-script: hands out a viewport texture, nothing to compute natively
func lens_picture() -> Texture2D:
	if _port == null or not lens_active() or _lens_armed < 0 or _Glass.drawn_frame() <= _lens_armed:
		return null
	return _port.get_texture()


## The shared flat lens, drawn here so it waits for its picture too.
# hot-script: one canvas draw call
func _draw_lens() -> void:
	_draw_lens_at(size * 0.5, minf(size.x, size.y) * lens_circle * 0.5 * lens_scale)


## The shared drawing, shifted by [member motion]: lens, rim and reticle move as one, as a scope
## tube does in the hands. A full-screen scope's surround is widened so no edge shows through.
func _draw() -> void:
	var body := _body_lens() if mode == 1 else {}
	if not body.is_empty():
		_draw_shade(body["centre"], body["radius"], BODY_SHADE_REACH)
		_draw_lens_at(body["centre"], body["radius"])
		return
	var shift := motion * minf(size.x, size.y) * 0.5 * lens_scale * (lens_circle if mode == 1 else circle)
	if mode == 1:
		_draw_shade(size * 0.5 + shift, minf(size.x, size.y) * lens_circle * 0.5 * lens_scale, 1.0)
	if shift.is_zero_approx() or fraction <= 0.0 or clear >= 1.0:
		super._draw()
		return
	if mode == 2:
		var surround := Color(surround_colour, surround_colour.a * fraction * (1.0 - clear))
		draw_rect(Rect2(0.0 if shift.x > 0.0 else size.x + shift.x, 0.0, absf(shift.x), size.y), surround)
		draw_rect(Rect2(0.0, 0.0 if shift.y > 0.0 else size.y + shift.y, size.x, absf(shift.y)), surround)
	draw_set_transform(shift)
	super._draw()
	draw_set_transform(Vector2.ZERO)


## The [member shade] outside the lens at [param centre]: from clear (body, [param reach] above 1) or full (flat lens,
## reach 1) at [param radius] out to every corner of the screen.
func _draw_shade(centre: Vector2, radius: float, reach: float) -> void:
	var alpha := shade * fraction * (1.0 - _shade_clear)
	if alpha <= 0.0 or radius <= 0.5:
		return
	var mesh: Dictionary[String, Variant] = shade_mesh(centre, radius, reach, size, alpha)
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), mesh["indices"], mesh["points"], mesh["colors"])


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


## The scope body's ocular on screen this frame, {centre, radius} in pixels, from the view's 3D points through the
## bound camera; empty for the flat lens. Read at draw time too, so the circle sits on the housing drawn in the same frame.
func _body_lens() -> Dictionary:
	if _body_view == null or not is_instance_valid(_body_view) or not is_instance_valid(_source) or not _source.is_inside_tree():
		return {}
	var points: Dictionary = _body_view.scope_ocular_points()
	if points.is_empty() or _source.is_position_behind(points["centre"]):
		return {}
	var centre := _to_overlay(_source.unproject_position(points["centre"]))
	var radius := maxf(centre.distance_to(_to_overlay(_source.unproject_position(points["edge"]))), size.y * body_min_radius)
	return {"centre": centre, "radius": radius} if radius > 0.5 else {}


## A point of the camera's viewport (what unproject_position gives, in window pixels) in this overlay's own units. They differ
## when the canvas is stretched (a window under the base size draws a 1280-wide canvas scaled down), so the point goes by its
## share of the viewport, which holds at any window size, DPI scale or live resize.
func _to_overlay(viewport_point: Vector2) -> Vector2:
	var view := _source.get_viewport().get_visible_rect().size
	if view.x <= 0.0 or view.y <= 0.0:
		return viewport_point
	return viewport_point / view * size


## The pale edge at four diagonals first, then the dark reticle on top, in place.
func _draw_reticle(centre: Vector2, radius: float, unit: float) -> void:
	var dark := reticle_colour
	var reach := maxf(1.0, reticle_halo_width * unit)
	for corner in 4:
		var offset := Vector2(-reach if corner % 2 == 0 else reach, -reach if corner < 2 else reach)
		_draw_reticle_pass(centre + offset, radius, unit, reticle_halo)
	_draw_reticle_pass(centre, radius, unit, dark)
	reticle_colour = dark


## One drawing of the shared reticle in [param colour].
func _draw_reticle_pass(centre: Vector2, radius: float, unit: float, colour: Color) -> void:
	reticle_colour = colour
	super._draw_reticle(centre, radius, unit)


## The lens view's drawing (gs-weapon's _draw_lens) at [param centre] with [param radius] pixels: the scope body's ocular.
func _draw_lens_at(centre: Vector2, radius: float) -> void:
	var unit := size.y / 1080.0
	var alpha := _shown()
	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	var steps := 72
	for i in range(steps):
		var dir := Vector2.from_angle(TAU * float(i) / float(steps))
		points.append(centre + dir * radius)
		uvs.append(Vector2(0.5, 0.5) + dir * 0.5)
	if lens_picture() != null:
		draw_colored_polygon(points, Color(1.0, 1.0, 1.0, alpha), uvs, lens_picture())
	elif not lens_active():
		draw_colored_polygon(points, Color(0.02, 0.03, 0.03, 0.55 * alpha))
	if glass_tint.a > 0.0:
		draw_circle(centre, radius, Color(glass_tint, glass_tint.a * alpha), true, -1.0, true)
	if vignette > 0.0:
		_draw_edge_shadow(centre, radius, alpha)
	_draw_rim(centre, radius, unit)
	_draw_reticle(centre, radius, unit)
