extends "aw_shot_fx_surface.gd"

## What the Rail Rifle's shot is drawn by, split out of [AwShotFx] for file size. gs-sim's shot crowd draws the beam.

## The charged weapon's draw when the shot left, for the beam. The rig sets it before play_use.
const CHARGE_READY := 0.98
## The game's sound class for the Rail Rifle (AwWeaponPack.SOUND_CLASSES); a shot of it draws the beam like [constant AwWeaponSound.CHARGE].
const RAIL := &"rail"
var rail_charge := 0.0
