extends RefCounted

## How hot each gun's barrel runs and what it smokes, and how hard the gun shoves whoever holds it as others see it. Data
## only: gs-sim's GSSimBarrelSmoke counts the heat and draws the smoke, its GSSimCarryState the shove.

const Ballistics := preload("aw_ballistics.gd")

## Columns: heat a shot (1 is as hot as it gets), heat lost a second, the heat it smokes at, how thick that smoke is, the
## puff every shot leaves whatever the heat, and the shove's weight on a figure.
## Automatics smoke after a long burst and keep at it once the trigger is let go; heavy singles puff with every shot.
const CLASSES: Dictionary[StringName, Array] = {
	&"pistol": [0.06, 0.1, 0.5, 0.45, 0.12, 1.0],
	&"magnum": [0.12, 0.09, 0.5, 0.7, 0.6, 1.25],
	&"machine_pistol": [0.04, 0.1, 0.5, 0.6, 0.05, 1.0],
	&"derringer": [0.2, 0.12, 0.6, 0.5, 0.6, 1.2],
	&"smg": [0.036, 0.085, 0.5, 0.65, 0.05, 1.0],
	&"carbine": [0.042, 0.085, 0.5, 0.75, 0.07, 1.0],
	&"rifle": [0.045, 0.085, 0.5, 0.8, 0.08, 1.0],
	&"battle": [0.06, 0.085, 0.5, 0.9, 0.2, 1.1],
	&"lmg": [0.03, 0.07, 0.45, 1.25, 0.1, 1.4],
	&"minigun": [0.011, 0.08, 0.45, 1.3, 0.03, 1.3],
	&"shotgun": [0.12, 0.08, 0.5, 0.9, 1.0, 1.15],
	&"marksman": [0.12, 0.08, 0.5, 0.8, 0.8, 1.15],
	&"sniper": [0.14, 0.07, 0.5, 0.9, 1.2, 1.2],
	&"launcher": [0.0, 1.0, 1.0, 0.0, 1.5, 1.2],
	&"grenade_launcher": [0.0, 1.0, 1.0, 0.0, 0.9, 1.1],
}
## Columns [method figures] hands on, in GSSimBarrelSmoke.configure's order.
const SMOKE_COLUMNS := 5
const WEIGHT := 5
## Guns that fire no bullet but still smoke, by the class they smoke as.
const LAUNCHERS: Dictionary[StringName, StringName] = {
	&"launcher": &"launcher", &"quad_launcher": &"launcher", &"grenade_launcher": &"grenade_launcher"}


## The class [param def] heats as, or empty: a blade, a thrown thing and an energy gun burn no powder.
static func class_for(def: GSWeaponDef) -> StringName:
	if def == null:
		return &""
	var id := StringName(String(def.id).trim_prefix(Ballistics.PREFIX))
	if LAUNCHERS.has(id):
		return LAUNCHERS[id]
	return Ballistics.class_of(def) if Ballistics.fires_bullets(def) else &""


## [method class_for] as a row number of [method figures], -1 for a gun that does not smoke.
static func index_for(def: GSWeaponDef) -> int:
	return CLASSES.keys().find(class_for(def))


## Every class's smoke columns in one array, for GSSimBarrelSmoke.configure.
static func figures() -> PackedFloat64Array:
	var out := PackedFloat64Array()
	for row: Array in CLASSES.values():
		for column in SMOKE_COLUMNS:
			out.append(row[column])
	return out


## The shove a shot of [param def] gives the figure holding it, as [strength, roll in degrees, seconds to settle], from the
## recoil the bullets have: a sniper throws the shoulder and is slow to come back, an SMG shivers.
static func shove(def: GSWeaponDef) -> Array[float]:
	var b := def.tuning as GSWeaponBallistics if def != null else null
	if b == null:
		return [1.0, 0.0, 0.18]
	var recoil := maxf(b.recoil_pitch, 0.0)
	var kind := class_for(def)
	var weight: float = CLASSES[kind][WEIGHT] if kind != &"" else 1.0
	return [(0.9 + 0.2 * recoil) * weight, 0.4 + 0.7 * recoil, 0.14 + 0.05 * recoil]
