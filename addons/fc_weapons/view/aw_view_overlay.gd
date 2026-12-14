class_name AwViewOverlay
extends Node

## Draws the view model's layer a second time, from a camera of its own in a transparent SubViewport, composited under the HUD.
## That pass has no world in it, so a wall the player stands against cannot hide the gun; only a SubViewport has a depth buffer of its own on every renderer.
## Not on the web: see [method supported].

var _canvas: CanvasLayer
var _rect: TextureRect
var _viewport: SubViewport
var _camera: Camera3D
var _layer_mask: int = 0
var _idle_since_ms: int = -1

## Seconds the pass stays off before its port gives its render target back (1x1). A full-size port holds a colour and a depth buffer
## (plus the 3D render buffers once drawn) on the GPU; a client has one per kill-view spare, and a native 2714x1192 window
## measured about 10 of them idle. 0 keeps the port at full size.
static var release_idle_sec: float = 4.0

## False on the web. There (Godot 4.7, WebGL2) the SubViewport pass draws the view layer with no directional light and
## no linear-to-sRGB step, so arms come out flat white and the gun black. It would also run nearly all the time: a narrow
## hands_fov with full hands_depth_comp draws the gun past where the floor meets the bottom of the screen.
static func supported() -> bool:
	return not OS.has_feature("web")

## Builds the nodes under [param host], showing render layer [param layer] (1 to 20).
func setup(host: Node, layer: int) -> void:
	_layer_mask = 1 << (layer - 1)
	_canvas = CanvasLayer.new()
	_canvas.name = "ViewOverlay"
	# Below the default layer, so the HUD draws over the gun.
	_canvas.layer = -1
	_canvas.visible = false
	_viewport = SubViewport.new()
	_viewport.transparent_bg = true
	_viewport.disable_3d = false
	# Born small: [method update] sizes it to the screen the first frame it is live, so a parked spare never holds a full-size target.
	_viewport.size = Vector2i(1, 1)
	# Off until [method update] turns the pass on. A hidden canvas would already stop a WHEN_VISIBLE port (its texture is not drawn),
	# but parked rigs (the kill views' spare hands) then still show as live ports in a render census; DISABLED says what they cost.
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_camera = Camera3D.new()
	_camera.cull_mask = _layer_mask
	_viewport.add_child(_camera)
	_rect = TextureRect.new()
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_rect.texture = _viewport.get_texture()
	_canvas.add_child(_rect)
	_canvas.add_child(_viewport)
	host.add_child(_canvas)

## True while the second pass is drawn.
func is_active() -> bool:
	return _canvas != null and _canvas.visible

## Turns the pass on or off and, while on, copies [param source]'s view into it.
func update(active: bool, source: Camera3D) -> void:
	if _canvas == null:
		return
	# Only from the camera on screen: from any other it draws the view layer (the shown gun) small, somewhere in the world.
	if not active or source == null or not source.is_inside_tree() or not source.current:
		_canvas.visible = false
		_set_mode(SubViewport.UPDATE_DISABLED)
		_release_when_idle()
		return
	_idle_since_ms = -1
	var vp := source.get_viewport()
	var size := Vector2i(vp.get_visible_rect().size)
	if size.x > 0 and size.y > 0 and _viewport.size != size:
		_viewport.size = size
	_viewport.msaa_3d = vp.msaa_3d
	_camera.projection = source.projection
	_camera.fov = source.fov
	_camera.size = source.size
	_camera.near = source.near
	_camera.far = source.far
	_camera.keep_aspect = source.keep_aspect
	_camera.h_offset = source.h_offset
	_camera.v_offset = source.v_offset
	_camera.environment = source.environment
	_camera.attributes = source.attributes
	_camera.global_transform = source.global_transform
	_camera.current = true
	_canvas.visible = true
	# WHEN_VISIBLE, not ALWAYS: it also stops while the viewport this canvas draws into does (a kill view's picture that is off).
	_set_mode(SubViewport.UPDATE_WHEN_VISIBLE)

## Sets the port's update mode only when it changes (the setter calls the rendering server every time).
func _set_mode(mode: SubViewport.UpdateMode) -> void:
	if _viewport.render_target_update_mode != mode:
		_viewport.render_target_update_mode = mode

## Shrinks an idle full-size port to 1x1 once it has been off for [member release_idle_sec]; [method update] sizes it again on the
## next frame it is live. Time-gated so a gun that touches a wall now and then does not reallocate its target each time.
func _release_when_idle() -> void:
	if release_idle_sec <= 0.0 or _viewport.size.x <= 1:
		return
	var now := Time.get_ticks_msec()
	if _idle_since_ms < 0:
		_idle_since_ms = now
	elif now - _idle_since_ms >= int(release_idle_sec * 1000.0):
		_viewport.size = Vector2i(1, 1)
		_idle_since_ms = -1
