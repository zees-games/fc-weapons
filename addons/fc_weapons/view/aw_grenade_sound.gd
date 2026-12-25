class_name AwGrenadeSound
extends RefCounted

## The detonation recordings of the thrown grenades, which gs-audio's stock has no set for.
## Every grenade of the pack has a sound of its own here, recordings from the credited sources in CREDITS.md (a frag and a sticky blast, a flash bang, a steam release, a flame whoosh), cut and levelled by hand with ffmpeg to the loudness the stock explosion has.
## A host plays [method stream] where a grenade goes off.

const DIR := "res://addons/fc_weapons/assets/grenade_sounds/"

## Grenade id -> file stem of its detonation recordings (`<stem>_<n>.ogg`).
const STEMS := {
	&"frag": "frag_blast",
	&"sticky": "sticky_blast",
	&"flash": "flash_bang",
	&"smoke": "smoke_hiss",
	&"incendiary": "incendiary_ignite",
}

static var _streams: Dictionary = {}
## Grenade or launcher id -> another pack's detonation takes, and its burning loop.
static var _takes: Dictionary = {}  # perf-lint: allow untyped_array keyed by grenade id
static var _fire: Dictionary = {}  # perf-lint: allow untyped_array keyed by grenade id


## Gives [param id] its own detonation takes (loaded resources, a host reads their paths); empty removes them.
# hot-script: registration by a pack at load
static func set_takes(id: StringName, takes: Array) -> void:  # perf-lint: allow all a pack registers once at load
	if takes.is_empty():
		_takes.erase(id)
	else:
		_takes[id] = takes.duplicate()  # perf-lint: allow alloc registration at load


## The loop heard where [param id]'s fire burns (AwGrenadeFx); null removes it.
# hot-script: registration by a pack at load
static func set_fire_loop(id: StringName, audio: AudioStream) -> void:
	if audio == null:
		_fire.erase(id)
	else:
		_fire[id] = audio


# hot-script: one lookup per fire cloud
static func fire_loop(id: StringName) -> AudioStream:
	return _fire.get(id) as AudioStream


## Number of takes grenade [param id] has; 0 means it uses the host's explosion.
# hot-script: one lookup per detonation, not per tick
static func count(id: StringName) -> int:
	if _takes.has(id):
		return (_takes[id] as Array).size()
	if not STEMS.has(id):
		return 0
	var n := 0
	while ResourceLoader.exists("%s%s_%d.ogg" % [DIR, STEMS[id], n]):
		n += 1
	return n


## One take of [param id]'s detonation chosen by [param roll], or null when the id is not a grenade of the pack.
static func stream(id: StringName, roll: int = 0) -> AudioStream:
	var n := count(id)
	if n == 0:
		return null
	if _takes.has(id):
		return _takes[id][absi(roll) % n] as AudioStream
	var path := "%s%s_%d.ogg" % [DIR, STEMS[id], absi(roll) % n]
	if not _streams.has(path):
		_streams[path] = load(path) as AudioStream
	return _streams[path]
