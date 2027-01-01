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
## Follows the screen's camera; without the library there is no pass.
var _drawn: RefCounted = GSNativeHooks.make(&"GSSimViewOverlay", "a wall can cut the first-person gun")

## Multiplies the port's size (0.25 to 1): a host that draws the view model into a picture smaller than the window (or accepts a softer
## gun for the memory) sets it. 1 is the window's 3D picture.
var size_scale: float = 1.0

## Seconds the pass stays off before its port gives its render target back (1x1). A full-size port holds a colour and a depth buffer
## (plus the 3D render buffers once drawn) on the GPU; a client has one per kill-view spare, and a native 2714x1192 window
## measured about 10 of them idle. 0 keeps the port at full size.
static var release_idle_sec: float = 4.0

## True: the pass uses a copy of the camera's environment without glow, SSAO and SSR. The pass holds the gun alone on a transparent
## background, so there is nothing for them to light or reflect, and each adds screen-size render targets to the port (about 80 MB at 1080p).
static var strip_post_fx: bool = true

## At most this many ports hold a full-size render target at once (0 = no limit). A port that would grow past it first shrinks the
## longest-idle one; with every other port live it stays off (the gun is then drawn without the wall-free pass) until one goes idle.
static var max_full_ports: int = 0

## True: a port is sized to the 3D picture of the viewport it copies (its size times its 3D scale, never above the window), not the window.
static var size_to_picture: bool = true

## Ports holding a full-size render target now.
static func full_port_count() -> int:
	return GSSimViewOverlay.full_port_count()

## False on the web. There (Godot 4.7, WebGL2) the SubViewport pass draws the view layer with no directional light and
## no linear-to-sRGB step, so arms come out flat white and the gun black. It would also run nearly all the time: a narrow
## hands_fov with full hands_depth_comp draws the gun past where the floor meets the bottom of the screen.
static func supported() -> bool:
	return not OS.has_feature("web") and ClassDB.class_exists(&"GSSimViewOverlay")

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
	if _drawn != null:
		_drawn.limited = true
		_drawn.hold(_canvas, _viewport, _camera)

## True while the second pass is drawn.
func is_active() -> bool:
	return _canvas != null and _canvas.visible

## Turns the pass on or off and, while on, copies [param source]'s view into it. Only the camera the screen is drawn from gets one.
# native-twin: GSSimViewOverlay.update_driver
func update(active: bool, source: Camera3D) -> void:
	GSSimViewOverlay.update_driver(self, active, source)


func _exit_tree() -> void:
	if _drawn != null:
		_drawn.release_port()
