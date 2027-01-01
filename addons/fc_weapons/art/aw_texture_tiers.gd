extends RefCounted

## Puts model textures on the `texture_quality` tier through gs-fx's GSFxTextureTiers, when the game has it.
## The files are `tiers/<tier>/` beside `assets/`, made by tools/texture_tiers.py.

const MODULE := "res://addons/gs_fx/runtime/gs_fx_texture_tiers.gd"

## The downloadable tiers, both weapon addons in one pack each, written by tools/texture_tiers.py (High) and
## tools/source_detail_tiers.py. Very High and Ultra list High after their own: a map they have no file for is drawn
## from it. A tier not published yet fails quietly and the shipped Medium stays on screen.
const HIGH := {"id": "gamemann/fc-weapon-textures-high", "version": "1.2.0"}
const PACKS: Dictionary[String, Array] = {
	"high": [HIGH],
	"very_high": [{"id": "gamemann/fc-weapon-textures-very-high", "version": "1.2.0"}, HIGH],
	"ultra": [{"id": "gamemann/fc-weapon-textures-ultra", "version": "1.2.1"}, HIGH],
}
## These addons' `assets/` are Medium. Needs gs-fx level 26.
const FOLDERS: Array[String] = ["fc_weapons", "fc_weapons_ww2"]

static var _module: Script = null
static var _looked: bool = false


## gs-fx's module, or null in a build whose gs-fx has none.
# hot-script: rules runs once at load or setup: per model load. Per-tick work here: WRITE IT IN RUST.
static func module() -> Script:
	if not _looked:
		_looked = true
		if ResourceLoader.exists(MODULE):
			_module = load(MODULE) as Script
			_declare(_module)
	return _module


## A game that declared its own packs for a tier keeps them.
# hot-script: rules runs at load, on an event or for tools. Per-tick work here: WRITE IT IN RUST.
static func _declare(tiers: Script) -> void:
	var packs: Dictionary = tiers.get(&"packs")
	for tier: String in PACKS:
		if not packs.has(tier):
			packs[tier] = PACKS[tier]
	var bases: Variant = tiers.get(&"base_tiers")
	if bases is Dictionary:
		for folder: String in FOLDERS:
			bases[folder] = "medium"


## A material made after its model loaded (a view copy), so a setting change reaches it too.
static func register(material: BaseMaterial3D) -> void:
	var tiers := module()
	if tiers != null:
		tiers.call(&"register", material)


## Marks a repainted or remapped copy so it is made again from each tier's texture; gs-fx below level 27 keeps it.
# hot-script: hook texture tier change, once per copy on model load or a settings change
static func derived(result: Texture2D, source: Texture2D, make: Callable) -> Texture2D:
	var tiers := module()
	if tiers != null and tiers.has_method(&"derived"):
		tiers.call(&"derived", result, source, make)
	return result


## The largest side such a copy keeps on the wanted tier; [param base] at Medium and below, twice that above. The copy
## is uncompressed (4096 is about 85 MB) and kept for good, so no tier keeps the full 4096 source: at Ultra that was
## about 10 GB for the arsenal and the process was killed for memory.
# hot-script: hook texture tier change, once per copy on model load or a settings change
static func copy_side(base: int) -> int:
	var tiers := module()
	match str(tiers.get(&"wanted")) if tiers != null else "":  # perf-lint: allow string_build once per copy
		"high", "very_high", "ultra":
			return base * 2
	return base


## Every material of a freshly loaded model, and the settings and cloud services as soon as they exist.
# hot-script: rules runs once at load or setup: per model load. Per-tick work here: WRITE IT IN RUST.
static func follow(root: Node) -> void:
	var tiers := module()
	if tiers == null:
		return
	tiers.call(&"watch", GSRegistry.get_service(&"gs_settings"), GSRegistry.get_service(&"gs_cloud_client"))
	tiers.call(&"register_tree", root)
