class_name AwWeaponPreview
extends Node

## A weapon's model rendered once into a smooth texture (MSAA, transparent) for a menu card, cached per id. Add it to
## the tree; a weapon with no model returns null so the caller keeps its sprite.
##
## [method texture] on an id nobody warmed builds that id its own viewport (fine for the odd one; 27 of them at once is
## 144 MB of MSAA render targets and a long first frame the first time B is pressed). [method warm] is the way to do many:
## ONE viewport, one model a frame, each picture read back into a plain [ImageTexture] and the viewport freed at the end.

## Emitted when [method warm] has resolved every id it was given.
signal warmed()

## Texture size in pixels; set before the first [method texture] call.
@export var size := Vector2i(512, 256)
@export var msaa: Viewport.MSAA = Viewport.MSAA_4X

var _textures: Dictionary = {}
var _queue: Array = []
var _port: SubViewport = null
var _camera: Camera3D = null
var _model: Node3D = null
var _rendering: StringName = &""
var _ports_made := 0
var _warm_usec := 0


var _native := GSSimRigHooks.new()


## The cached picture of [param id]'s model, or null when it has no art.
func texture(id: StringName) -> Texture2D:
	return GSSimRigHooks.aw_preview_texture(self, id)


var _cached_pending := false


## How many ids have been resolved, null results included.
func cached_count() -> int:
	return _textures.size()


## How many viewports this has made in all (one per [method texture] on a cold id, one per [method warm] run).
func ports_made() -> int:
	return _ports_made


## CPU milliseconds [method warm] has spent in its frame ticks (the readback included, the GPU's draw not).
func warm_msec() -> float:
	return _warm_usec / 1000.0


## Whether [method warm] still has ids to resolve.
# hot-script: rules runs at load, on an event or for tools. Per-tick work here: WRITE IT IN RUST.
func is_warming() -> bool:
	return not _queue.is_empty() or _rendering != &""


## Resolves [param ids] (every weapon with art when empty) one a frame through a single shared viewport, so the first
## [method texture] of each is a cache hit. Without a display (headless draws nothing to read back) each id gets the
## viewport [method texture] makes instead, a frame at a time. Emits [signal warmed] at the end.
func warm(ids: Array = []) -> void:
	_native.aw_preview_warm(self, ids)
