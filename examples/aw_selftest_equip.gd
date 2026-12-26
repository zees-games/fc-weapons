extends Node

## The kept view-model builds alone (aw_selftest_equip_cache.gd), without the full self-test's minutes before them.
## Run: godot --headless --path . res://examples/aw_selftest_equip.tscn

var _checks := 0
var _failures := 0


func _ready() -> void:
	AwAttachmentPack.register_art()
	await preload("aw_selftest_equip_cache.gd").new(self).run()
	print("equip cache self-test: %d checks, %d failed" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)


func _begin(title: String) -> void:
	print("\n-- ", title)


func _end() -> void:
	pass


func _check(what: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("  ok   " if ok else "  FAIL ", what)
