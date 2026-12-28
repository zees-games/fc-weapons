@tool
extends "aw_view_model_wall_native.gd"

## View-layer materials of AwViewModel, split out for file size.

## How far past the usual distance a view model keeps its full mesh (GeometryInstance3D.lod_bias, 1 = the engine's choice).
const TextureTiers := preload("res://addons/fc_weapons/art/aw_texture_tiers.gd")
const VIEW_LOD_BIAS := 128.0
const OpticMaterials := preload("res://addons/fc_weapons/view/aw_optic_materials.gd")
const DressUndo := preload("aw_attachment_dress.gd")

## The magazine split out of a one-mesh model (MagCarve), a node of the weapon; null when the model has its own or none.
var _carved: Node3D = null

## The render layer (1 to 20) every mesh of the view model and its arms is drawn on, and the
## only one [member view_light_energy]'s light reaches. 0 leaves the meshes on the default
## layer and builds no light. A game whose camera culls this layer does not see its hands.
@export_range(0, 20) var view_layer: int = 20

## Gives each surface of a real-world gun its own metal, polymer, wood or glass shading (see
## [AwWeaponFinish]); off leaves the imported materials as they came.
@export var finish_materials: bool = true

## Metallic factor of bare metal. Kept modest: metal with no reflections to show is black.
@export_range(0.0, 1.0, 0.05) var finish_metal: float = 0.4

## Roughness of metal (low is shiny), polymer and wood.
@export_range(0.0, 1.0, 0.05) var finish_metal_roughness: float = 0.38

@export_range(0.0, 1.0, 0.05) var finish_polymer_roughness: float = 0.6

@export_range(0.0, 1.0, 0.05) var finish_wood_roughness: float = 0.85

## Multiplier on the albedo of finished surfaces (1 as authored).
@export_range(0.5, 4.0, 0.05) var finish_lift: float = 1.4

## How much grain bare metal and wood carry (see [method AwWeaponFinish.grain]): the roughness dips this far below its
## factor in a fine noise, with a normal map of the same strength. 0 draws them flat, as before.
@export_range(0.0, 1.0, 0.05) var finish_grain: float = 0.35

## How many times that grain repeats per model unit.
@export_range(0.5, 64.0, 0.5) var finish_grain_scale: float = 6.0

## The weight of the fine detail layer every finished surface carries (see [method AwWeaponFinish.detail]): pitting and
## scratches in its normal, faint grime in its colour, its own texture kept. 0 draws none, as before.
@export_range(0.0, 1.0, 0.05) var finish_detail: float = 0.35

## How many times that detail repeats per model unit.
@export_range(1.0, 128.0, 0.5) var finish_detail_scale: float = 14.0

## How many grain lines a wood-coloured moving part (`view_parts`, see [method AwWeaponFinish.wood]) holds per model unit
## across its grain. 0 draws it flat, as before.
@export_range(0.0, 400.0, 1.0) var finish_wood_grain: float = 70.0

static var _view_materials: Dictionary = {}

## The held art's `view_tints` (imported material name -> Color multiplied into its base colour); set on equip, before the model's
## materials are made.
var _view_tints: Dictionary[String, Color] = {}

## The held art's `view_regions` (imported material name -> `[Rect2, Color]` pairs painted over its texture); set with the tints.
var _view_regions: Dictionary[String, Array] = {}

## Takes [param art]'s `view_tints` into the typed [member _view_tints].
func _set_view_tints(art: AwWeaponVisual) -> void:
	_view_tints.clear()
	for tint_name: Variant in art.view_tints:
		_view_tints[String(tint_name)] = art.view_tints[tint_name]
	_view_regions.clear()
	for region_name: Variant in art.view_regions:
		_view_regions[String(region_name)] = art.view_regions[region_name]
	_view_parts.clear()
	for part_name: Variant in art.view_parts:
		_view_parts[String(part_name)] = art.view_parts[part_name]

## The held art's `view_parts` (mesh node name -> Color drawn in place of its texture); set with the tints.
var _view_parts: Dictionary[String, Color] = {}

## Parts made for [member _view_parts], by view material and colour; kept for good, as the view materials are.
static var _part_materials: Dictionary = {}

## [param view] (a view material) recoloured flat to [param colour], its normal and roughness kept: a moving part that
## must read apart from the gun it slides on.
## A wood-brown colour is drawn as grained wood ([param wood_grain] lines per model unit, 0 = flat).
static func _part_material(view: Material, colour: Color, wood_grain: float = 0.0) -> Material:
	var key := "%d|%s|%s" % [view.get_instance_id(), colour.to_html(), wood_grain]  # perf-lint: allow string_build once per surface, on equip
	if not _part_materials.has(key):
		var part := view.duplicate() as BaseMaterial3D
		if part == null:
			return view
		part.albedo_texture = null
		part.albedo_color = colour
		if wood_grain > 0.0 and AwWeaponFinish.is_wood_colour(colour):
			AwWeaponFinish.wood(part, wood_grain)
		# Its own wall-free pass on the web, in its colour, toggled with the rest (the copied next_pass was the gun's).
		if _reveal_passes.has(view):
			var hidden := (_reveal_passes[view] as BaseMaterial3D).duplicate() as BaseMaterial3D
			hidden.albedo_texture = null
			hidden.albedo_color = colour
			_reveal_passes[part] = hidden
			part.next_pass = hidden if _reveal_on else null
		_part_materials[key] = part
		_view_made[part] = true
	return _part_materials[key]

static var _view_sources: Array[Material] = []

## The materials [method _view_material] and [method _part_material] made, as a set: one handed back in is already dressed.
static var _view_made: Dictionary[Material, bool] = {}

## Where the wall-free pass cannot run (the web), the gun is drawn again where the world hid it. Set in _ready.
var _reveal: bool = false

## Each view material made for [member _reveal] -> its no-depth-test copy, which draws only where the stencil says the world hid the gun.
static var _reveal_passes: Dictionary = {}

static var _reveal_on: bool = false

## Draws a part so it reads as a view model without breaking its own depth.
## Depth testing stays ON: `no_depth_test` stops a wall clipping but lets the arms and gun paint over each other. A sorting offset biases the order instead.
## It can still clip a wall the player is pressed against; AwViewOverlay draws the layer again, wall-free, while the wall response is active.
func _set_on_top(root: Node) -> void:
	for mesh in HandReach.meshes(root):
		mesh.sorting_offset = 100.0

		# Drawn at full detail: a view model fills a third of the frame, and an automatic level of detail that is right in
		# outline still slides the texture across the seams of a gun whose faces each own their texels (drum_shotgun).
		mesh.lod_bias = VIEW_LOD_BIAS

		# A view model casts no shadow: it is drawn half a metre from the camera at under life size, so its shadow
		# would be a large dark smear ahead of the player with no object; the world model casts the shadow others see.
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

		# Each surface is its own material (one override flattened a rifle to a tan plank), duplicated from the imported one
		# because a fresh StandardMaterial3D turns flat white and the import is shared with the third-person copy.
		# It receives no shadow (the world's shadow map darkened it whenever the head was in shade); sun, ambient and key light still shade it.
		if mesh.mesh != null and mesh.material_override == null:
			var part: Color = _view_parts.get(String(mesh.name), Color(0, 0, 0, 0))
			for surface in mesh.mesh.get_surface_count():
				var view := _view_material(mesh.get_active_material(surface))
				mesh.set_surface_override_material(surface, _part_material(view, part, finish_wood_grain if finish_materials else 0.0) if part.a > 0.0 else view)
		elif mesh.material_override is BaseMaterial3D:
			(mesh.material_override as BaseMaterial3D).disable_receive_shadows = true

		if view_layer > 0:
			mesh.layers = 1 << (view_layer - 1)

## The view copy of [param source], made once per source and finish and kept for good.
## Kept for good: when the last copy dies the engine drops its shader, and recompiling it stalled 60 ms per switch.
## A magazine carved out of the held gun arrives already wearing one: tinted again it was several times paler than its gun.
func _view_material(source: Material) -> Material:
	if source != null and _view_made.has(source):
		return source
	var source_name := String(source.resource_name) if source != null else ""
	var tint: Color = _view_tints.get(source_name, Color(0, 0, 0, 0))
	var regions: Array = _view_regions.get(source_name, [])  # perf-lint: allow untyped_array the row's plain data
	var key := "%d|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s" % [source.get_instance_id() if source != null else 0, finish_materials,  # perf-lint: allow string_build once per surface, on equip
		finish_metal, finish_metal_roughness, finish_polymer_roughness, finish_wood_roughness, finish_lift, _reveal, tint.to_html(), regions,
		finish_grain, finish_grain_scale, finish_detail, finish_detail_scale]
	if _view_materials.has(key):
		return _view_materials[key]
	var material: Material = null
	if source is ShaderMaterial:
		# A shader of its own (an optic's glass) is kept as it is; on the web the glass gets the wall pass too.
		material = source
		if _reveal and OpticMaterials.is_window(source):
			material = OpticMaterials.revealed(source as ShaderMaterial)
			var behind := material.get_meta(&"hidden_pass") as Material
			_reveal_passes[material] = behind
			material.next_pass = behind if _reveal_on else null
	else:
		material = (source as StandardMaterial3D).duplicate() if source is StandardMaterial3D else StandardMaterial3D.new()
	if material is BaseMaterial3D:
		var base := material as BaseMaterial3D
		base.disable_receive_shadows = true
		SightFit.sharpen(base)
		if finish_materials:
			AwWeaponFinish.apply(base, finish_metal, finish_metal_roughness,
				finish_polymer_roughness, finish_wood_roughness, finish_lift)
			AwWeaponFinish.grain(base, finish_grain, finish_grain_scale)
			AwWeaponFinish.detail(base, finish_detail, finish_detail_scale)
		AwWeaponFinish.tint(base, tint)
		AwWeaponFinish.paint_regions(base, regions)
		TextureTiers.register(base)
		if _reveal and base.next_pass == null:
			_add_reveal_pass(base)
	_view_materials[key] = material
	_view_made[material] = true
	# The source is pinned with its copy: an id of a freed material could be handed to another.
	_view_sources.append(source)
	return material

## Drops the view copies made from [param sources] (a model [method AwModelCache.trim] is dropping), and the copies painted
## from their textures, so both are freed once no built gun uses them.
static func clear_sources(sources: Dictionary[Material, bool]) -> void:
	var all := sources.duplicate()
	for source: Material in sources:
		var restyled := OpticMaterials.clear_source(source)
		if restyled != null:
			all[restyled] = true
		load("res://addons/fc_weapons/view/aw_attachment_dress.gd").clear_toned(source)
	var textures: Dictionary[int, bool] = {}
	for source: Material in all:
		var base := source as BaseMaterial3D
		if base == null:
			continue
		for slot in BaseMaterial3D.TEXTURE_MAX:
			var texture := base.get_texture(slot)
			if texture != null:
				textures[texture.get_instance_id()] = true
	# The finish's remapped and painted copies of those textures, and the copies made from those copies.
	for key: String in AwWeaponFinish._remapped.keys():
		if textures.has(key.get_slice("|", 0).to_int()):
			if AwWeaponFinish._remapped[key] != null:
				textures[AwWeaponFinish._remapped[key].get_instance_id()] = true
			AwWeaponFinish._remapped.erase(key)
	for key: String in AwWeaponFinish._painted.keys():
		if textures.has(key.get_slice("|", 0).to_int()):
			AwWeaponFinish._painted.erase(key)
	var views: Dictionary[int, bool] = {}
	for source: Material in all:
		var prefix := "%d|" % source.get_instance_id()  # perf-lint: allow string_build once per dropped model
		for key: String in _view_materials.keys():
			if key.begins_with(prefix):
				var view: Material = _view_materials[key]
				_view_materials.erase(key)
				# A shader material is its own view copy; the source dictionary holds it until here.
				views[view.get_instance_id()] = true
				_view_made.erase(view)
				_reveal_passes.erase(view)
	for key: String in _part_materials.keys():
		if views.has(key.get_slice("|", 0).to_int()):
			var part: Material = _part_materials[key]
			_view_made.erase(part)
			_reveal_passes.erase(part)
			_part_materials.erase(key)
	for i in range(_view_sources.size() - 1, -1, -1):
		if _view_sources[i] != null and all.has(_view_sources[i]):
			_view_sources.remove_at(i)


## Every view material made so far, for a loading cover to draw once so their shaders compile
## under it.
static func prepared_materials() -> Array:
	return _view_materials.values() + _reveal_passes.values() + _part_materials.values()

## Marks the stencil wherever [param base] is seen, after the world, and builds a copy that draws the gun where it is not.
## Marking the hidden part instead also marks the gun's own back faces. A depth reset cannot work on WebGL2.
func _add_reveal_pass(base: BaseMaterial3D) -> void:
	base.render_priority = Material.RENDER_PRIORITY_MAX
	base.stencil_mode = BaseMaterial3D.STENCIL_MODE_CUSTOM
	base.stencil_reference = 1
	base.stencil_compare = BaseMaterial3D.STENCIL_COMPARE_ALWAYS
	base.stencil_flags = BaseMaterial3D.STENCIL_FLAG_WRITE
	var hidden := base.duplicate() as BaseMaterial3D
	# Below the first-person flash, which draws over its own gun.
	hidden.render_priority = 0
	hidden.no_depth_test = true
	hidden.stencil_flags = BaseMaterial3D.STENCIL_FLAG_READ
	hidden.stencil_compare = BaseMaterial3D.STENCIL_COMPARE_NOT_EQUAL
	_reveal_passes[base] = hidden
	base.next_pass = hidden if _reveal_on else null

## Gives the ends closed by the aim's cut, made after the gun was dressed, the hidden-part pass of the gun's other surfaces.
# hot-script: runs once when a gun is dressed on the web, never per frame.
func _reveal_caps(root: Node) -> void:
	for mesh in HandReach.meshes(root):
		for surface in (mesh.mesh.get_surface_count() if mesh.mesh != null else 0):
			var cap := mesh.mesh.surface_get_material(surface) as BaseMaterial3D
			if cap == null or cap.resource_name != "ads_cap" or mesh.get_surface_override_material(surface) != null:
				continue
			if not _reveal_passes.has(cap):
				_add_reveal_pass(cap)
			mesh.set_surface_override_material(surface, cap)


## Turns the hidden-part pass on or off. Only while the drawn gun is in the world, as the wall-free pass:
## it also draws the gun over the hands.
static func _set_reveal(on: bool) -> void:
	if on == _reveal_on:
		return
	_reveal_on = on
	for base: Material in _reveal_passes:
		base.next_pass = _reveal_passes[base] if on else null


## The magazine the reload carries out and back in, or null: the gun's own (carved, or the row's `mag_node`), or the fitted one
## that replaces it.
# hot-script: once per reload or fitting change; per frame only on a gun without reload props, as before
func _own_magazine() -> Node3D:
	var own: Node3D = _carved if _carved != null and is_instance_valid(_carved) else null
	if own == null and _art.hide_during_reload != &"" and _weapon != null:
		own = _weapon.find_child(String(_art.hide_during_reload), true, false) as Node3D
	return DressUndo.carried_magazine(own, _dressed)
