class_name AwAttachmentArt
extends RefCounted

## How a pack draws its attachments: a lookup each pack fills, as [AwWeaponArtTable.add_source] does for guns.
## An entry is `{path, hides, aim, zoom}`: the model put on the gun's `socket_<mount>` node with no offset, the gun's nodes it replaces,
## and for an optic `aim` of `&"glass"` (look through its `*_glass` mesh) or `&"scoped"` (the same, with the scope overlay) and the `zoom` it gives.
## `suppressed: true` on a muzzle part gives its gun the small suppressed flash.

## name -> Callable(id: StringName) -> Dictionary. A static method's Callable, never a lambda, or the process aborts at exit.
static var _sources: Dictionary = {}


## name -> Callable() -> Array[String]: the models a pack's attachments draw with, so a prewarm that reads
## [method AwWeaponArtTable.model_paths] has them cached before a player fits one.
static var _models: Dictionary = {}


static func add_models(name: StringName, paths: Callable) -> void:
	_models[name] = paths


static func remove_models(name: StringName) -> void:
	_models.erase(name)


## Every registered pack's attachment models.
static func models() -> Array[String]:
	var out: Array[String] = []
	for name: StringName in _models:
		var paths: Callable = _models[name]
		if paths.is_valid():
			out.append_array(paths.call())
	return out


static func add_source(name: StringName, source: Callable) -> void:
	_sources[name] = source


static func remove_source(name: StringName) -> void:
	_sources.erase(name)


## The first pack's entry for [param id], or empty when no pack draws it.
# hot-script: rules runs when a weapon, its art or its effects are built, picked or used. Per-tick work here: WRITE IT IN RUST.
static func of(id: StringName) -> Dictionary:
	for name: StringName in _sources:
		var source: Callable = _sources[name]
		if source.is_valid():
			var entry: Dictionary = source.call(id)
			if not entry.is_empty():
				return entry
	return {}


## The node of a gun's model an attachment on [param mount] is parented to.
static func socket_name(mount: StringName) -> StringName:
	return StringName("socket_" + String(mount))
