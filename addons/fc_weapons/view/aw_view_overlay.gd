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
var _env_source: Environment = null
var _env_copy: Environment = null
var _was_live := false
## [method Engine.get_frames_drawn] when the port last went live or was resized, and its size then: until a frame is drawn after that, the
## target holds no picture of now.
var _fresh_from: int = -1
var _fresh_size := Vector2i.ZERO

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

static var _full: Array[AwViewOverlay] = []

## A SubViewport is never smaller than this (a 1x1 request becomes 2x2): at or under it a port holds no real target.
const _MIN_SIDE := 2

## Ports holding a full-size render target now.
static func full_port_count() -> int:
	return _full.size()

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
		_was_live = false
		_set_mode(SubViewport.UPDATE_DISABLED)
		_release_when_idle()
		return
	_idle_since_ms = -1
	var vp := source.get_viewport()
	var size := _picture_size(vp)
	if size.x > 0 and size.y > 0 and _viewport.size != size:
		if not _take_full_slot(size):
			_canvas.visible = false
			_set_mode(SubViewport.UPDATE_DISABLED)
			return
		_viewport.size = size
	_follow_sharpness(vp)
	_camera.projection = source.projection
	_camera.fov = source.fov
	_camera.size = source.size
	_camera.near = source.near
	_camera.far = source.far
	_camera.keep_aspect = source.keep_aspect
	_camera.h_offset = source.h_offset
	_camera.v_offset = source.v_offset
	if not _was_live:
		_env_source = null
	_camera.environment = _environment_for(source.environment)
	_was_live = true
	_camera.attributes = source.attributes
	_camera.global_transform = source.global_transform
	_camera.current = true
	_canvas.visible = true
	_go_live()

## WHEN_VISIBLE also stops with the viewport this canvas draws into, but it leaves a port no canvas has used yet undrawn for its first live
## frame, which then shows whatever that memory held (measured: another gun over this one). So that frame is ALWAYS.
# hot-script: two engine getters and a compare a frame, nothing to compute natively
func _go_live() -> void:
	if _viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED or _viewport.size != _fresh_size:
		_fresh_from = Engine.get_frames_drawn()
		_fresh_size = _viewport.size
	_set_mode(SubViewport.UPDATE_ALWAYS if Engine.get_frames_drawn() == _fresh_from else SubViewport.UPDATE_WHEN_VISIBLE)

## Samples the gun's textures as [param vp] does, or a gun that touches a wall turns sharper or softer. A viewport with a 3D scale under 1
## biases its mips by log2 of it; this port is that small itself, so it is told.
# hot-script: engine getters copied to engine setters, nothing to compute natively
func _follow_sharpness(vp: Viewport) -> void:
	_viewport.msaa_3d = vp.msaa_3d
	var bias := vp.texture_mipmap_bias
	if size_to_picture and vp.scaling_3d_scale < 1.0:
		bias += log(clampf(vp.scaling_3d_scale, 0.25, 1.0)) / log(2.0)
	if not is_equal_approx(_viewport.texture_mipmap_bias, bias):
		_viewport.texture_mipmap_bias = bias
	if _viewport.anisotropic_filtering_level != vp.anisotropic_filtering_level:
		_viewport.anisotropic_filtering_level = vp.anisotropic_filtering_level

## Sets the port's update mode only when it changes (the setter calls the rendering server every time).
func _set_mode(mode: SubViewport.UpdateMode) -> void:
	if _viewport.render_target_update_mode != mode:
		_viewport.render_target_update_mode = mode

## Shrinks an idle full-size port to 1x1 once it has been off for [member release_idle_sec]; [method update] sizes it again on the
## next frame it is live. Time-gated so a gun that touches a wall now and then does not reallocate its target each time.
func _release_when_idle() -> void:
	if release_idle_sec <= 0.0 or _viewport.size.x <= _MIN_SIDE:
		return
	var now := Time.get_ticks_msec()
	if _idle_since_ms < 0:
		_idle_since_ms = now
	elif now - _idle_since_ms >= int(release_idle_sec * 1000.0):
		_shrink()


func _shrink() -> void:
	_viewport.size = Vector2i(1, 1)
	_idle_since_ms = -1
	_full.erase(self)


## The size this port draws at: the 3D picture of [param vp] ([member size_to_picture]) times [member size_scale].
func _picture_size(vp: Viewport) -> Vector2i:
	var window := vp.get_visible_rect().size
	var factor := clampf(size_scale, 0.25, 1.0)
	if size_to_picture:
		factor *= clampf(vp.scaling_3d_scale, 0.25, 1.0)
	if factor < 1.0:
		window = (window * factor).round()
	return Vector2i(window)


## Makes room for this port to be full-size: with [member max_full_ports] reached, the longest-idle other port gives its target back.
## False when every other full-size port is live.
func _take_full_slot(size: Vector2i) -> bool:
	if _viewport.size.x > _MIN_SIDE:
		return true
	if size.x <= _MIN_SIDE:
		return true
	if max_full_ports > 0:
		for i in range(_full.size() - 1, -1, -1):
			if not is_instance_valid(_full[i]):
				_full.remove_at(i)
		while _full.size() >= max_full_ports:
			var oldest: AwViewOverlay = null
			for other in _full:
				if other.is_active():
					continue
				if oldest == null or other._idle_since_ms < oldest._idle_since_ms:
					oldest = other
			if oldest == null:
				return false
			oldest._shrink()
	_full.append(self)
	return true


## The environment the gun pass draws with: [param source], or with [member strip_post_fx] a copy of it without glow, SSAO and SSR.
## The copy is made again when the source is another environment and each time the pass goes live, so a setting changed meanwhile shows.
func _environment_for(source_env: Environment) -> Environment:
	if source_env == null or not strip_post_fx or not (source_env.glow_enabled or source_env.ssao_enabled or source_env.ssr_enabled):
		_env_source = null
		_env_copy = null
		return source_env
	if _env_source != source_env or _env_copy == null:
		_env_source = source_env
		_env_copy = source_env.duplicate() as Environment # perf-lint: allow alloc cached per source environment, rebuilt only when the source changes
		_env_copy.glow_enabled = false
		_env_copy.ssao_enabled = false
		_env_copy.ssr_enabled = false
	return _env_copy


func _exit_tree() -> void:
	_full.erase(self)
