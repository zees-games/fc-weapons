extends RefCounted

## Puts model textures on the `texture_quality` tier through gs-fx's GSFxTextureTiers, when the game has it.
## The files are `tiers/<tier>/` beside `assets/`, made by tools/texture_tiers.py.

const MODULE := "res://addons/gs_fx/runtime/gs_fx_texture_tiers.gd"

## The downloadable tiers, both weapon addons in one pack each: what tools/source_detail_tiers.py writes.
## A tier not published yet fails quietly and High stays on screen.
const PACKS: Dictionary[String, Array] = {
	"very_high": [{"id": "gamemann/fc-weapon-textures-very-high", "version": "1.0.0"}],
	"ultra": [{"id": "gamemann/fc-weapon-textures-ultra", "version": "1.0.0"}],
}

static var _module: Script = null
static var _looked: bool = false


## gs-fx's module, or null in a build whose gs-fx has none.
static func module() -> Script:
	if not _looked:
		_looked = true
		if ResourceLoader.exists(MODULE):
			_module = load(MODULE) as Script
			_declare(_module)
	return _module


## A game that declared its own packs for a tier keeps them.
static func _declare(tiers: Script) -> void:
	var packs: Dictionary = tiers.get(&"packs")
	for tier: String in PACKS:
		if not packs.has(tier):
			packs[tier] = PACKS[tier]


## A material made after its model loaded (a view copy), so a setting change reaches it too.
static func register(material: BaseMaterial3D) -> void:
	var tiers := module()
	if tiers != null:
		tiers.call(&"register", material)


## Every material of a freshly loaded model, and the settings and cloud services as soon as they exist.
static func follow(root: Node) -> void:
	var tiers := module()
	if tiers == null:
		return
	tiers.call(&"watch", GSRegistry.get_service(&"gs_settings"), GSRegistry.get_service(&"gs_cloud_client"))
	tiers.call(&"register_tree", root)
