@tool
extends "aw_view_model_hands.gd"

## The hand placement, in gs-sim's GSSimViewHands: it reads the view model, places both hands and tells the arms and
## [signal AwViewModel.hands_reached]. A subclass's own [code]_support_hand[/code] still decides where the support hand is.
## Without gs-sim the hands and arms are not placed.

const _HooksPath := "res://addons/gs_core/core/gs_native_hooks.gd"
const _BasePath := "res://addons/fc_weapons/view/aw_view_model.gd"

var _own_support := false
var _support_asked := false


## Whether a subclass has its own version of any of [param hooks], so its script must run ([param what] names the pass in the log).
# hot-script: hook asks once per view model whether a subclass has its own
func _own_version_of(hooks: PackedStringArray, what: String) -> bool:
	var base: Script = load(_BasePath)
	if get_script() == base:
		return false
	if not ResourceLoader.exists(_HooksPath):
		return true
	return load(_HooksPath).overridden(self, base, hooks, what)


## Both hands and the arms at their places for this frame.
# native-twin: GSSimViewHands.drive
func _place_hands() -> void:
	if _art == null or _aim_node == null or Stow.native == null:
		return
	if not _support_asked:
		_support_asked = true
		_own_support = _own_version_of(["_support_hand"], "view model support hand")
	Stow.native.drive(self)  # perf-lint: allow dynamic_call one native call does the whole step
