extends RefCounted

## Puts model textures on the `texture_quality` tier through gs-fx's GSFxTextureTiers, when the game has it.
## The files are `tiers/<tier>/` beside `assets/`, made by tools/texture_tiers.py.

const MODULE := "res://addons/gs_fx/runtime/gs_fx_texture_tiers.gd"

static var _module: Script = null
static var _looked: bool = false


## gs-fx's module, or null in a build whose gs-fx has none.
static func module() -> Script:
	if not _looked:
		_looked = true
		if ResourceLoader.exists(MODULE):
			_module = load(MODULE) as Script
	return _module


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
