extends RefCounted
## No weapon has a moment with nothing to play (aw_sound_audit.gd), and docs/sound-audit.tsv says what each one plays.
## A stale table is printed as AUDIT| lines; those, without the prefix, are the new file.

const AwSoundAudit := preload("aw_sound_audit.gd")
const TABLE := "res://docs/sound-audit.tsv"
## Rows still silent in flight: no playback path for a round in the air yet. This list only shrinks.
const NO_FLIGHT_SOUND := 7

var _suite: Node


func _init(suite: Node) -> void:
	_suite = suite


func run() -> void:
	_suite.call(&"_begin", "sound audit")
	var no_flight := 0
	for id: StringName in AwWeaponPack.IDS:
		var silent := PackedStringArray()
		var cells := AwSoundAudit.row(id)
		if str(cells.get("projectile", "")).contains(AwSoundAudit.MISSING):
			no_flight += 1
		for column: String in cells:
			var cell := str(cells[column])
			if column != "projectile" and cell.contains(AwSoundAudit.MISSING):
				silent.append("%s: %s" % [column, cell])
		_suite.call(&"_check", "%s has a sound for every moment %s" % [id, "; ".join(silent)], silent.is_empty())
	_suite.call(&"_check", "%d rounds silent in flight (at most %d)" % [no_flight, NO_FLIGHT_SOUND], no_flight <= NO_FLIGHT_SOUND)
	var table := AwSoundAudit.table()
	var stale := FileAccess.get_file_as_string(TABLE) != table
	if stale:  # the lines to commit, printed so a run on a build box can hand them back
		for line: String in table.strip_edges(false, true).split("\n"):
			print("AUDIT|", line)
	_suite.call(&"_check", "docs/sound-audit.tsv is current", not stale)
	_suite.call(&"_end")
