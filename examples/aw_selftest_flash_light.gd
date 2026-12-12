extends Node

## Headless suite for the first-person muzzle flash's light: it sits in the fire ahead of the muzzle, so a short gun's slide and
## the hand on it are not lit from a few centimetres on every shot (a pistol washed pale silver on its shot frames and went
## back to dark between them, judge 2026-12-11). Run: godot --headless --path . res://examples/aw_selftest_flash_light.tscn

## A sidearm's slide and the support hand on it: this far behind the muzzle, metres.
const SLIDE_BEHIND := 0.1
## Most a sidearm's flash light may light its slide, as energy over distance (the light's own falloff): at 0.05 m behind the
## muzzle a pistol's 2.2 gave 44 there against a key light of 0.3; a rifle's receiver half a metre back gets about 4.
const SLIDE_LIGHT_MAX := 12.0

## The flash classes of the guns held in one hand at the face.
const SIDEARMS: Array[StringName] = [AwWeaponSound.LIGHT, AwWeaponSound.MAGNUM, &"mpistol", &"derringer", AwWeaponSound.SUPPRESSED]

var _checks := 0
var _failures := 0


func _ready() -> void:
	print("fc-weapons first-person flash light self-test")
	var holder := Node3D.new()
	add_child(holder)
	var muzzle := Transform3D(Basis.looking_at(Vector3(0.0, -0.2, -1.0)), Vector3(0.0, 1.4, -0.4))
	var forward := -muzzle.basis.z.normalized()
	for pack: bool in [false, true]:
		for id: StringName in [AwWeaponIds.PISTOL, AwWeaponIds.REVOLVER, AwWeaponIds.DERRINGER, AwWeaponIds.RIFLE, AwWeaponIds.SHOTGUN]:
			var cls := AwWeaponSound.class_for(id, GSWeaponOutcome.KIND_SHOT)
			var fx := AwShotFx.new()
			fx.first_person = true
			fx.binbun_flash = false
			holder.add_child(fx)
			GSFxLightBudget.reset()
			# A headless run draws no pack flash, so its light is asked for straight, as a drawn one asks.
			var drawn := Node3D.new()
			if pack:
				fx._pack_flash_light(muzzle, 1.0, cls, drawn)
			else:
				fx._flash(muzzle, 1.0, cls, id, true)
			drawn.free()
			var light: OmniLight3D = null
			for live: Dictionary in fx._live:
				if live.get("light") is OmniLight3D:
					light = live["light"]
			_check("%s (%s, pack %s): the first-person shot carries a light" % [id, cls, pack], light != null)
			if light != null:
				var ahead := (light.global_position - muzzle.origin).dot(forward)
				_check("%s (%s, pack %s): its light is in the fire, %.2f m ahead of the muzzle" % [id, cls, pack, ahead], ahead > 0.05)
				var slide := muzzle.origin - forward * SLIDE_BEHIND
				var d := light.global_position.distance_to(slide)
				var lit := light.light_energy / pow(maxf(d, 0.0001), light.omni_attenuation)
				if SIDEARMS.has(cls):
					_check("%s (%s, pack %s): its slide %.2f m behind the muzzle is lit %.1f (energy %.2f at %.2f m), at most %.0f" % [
						id, cls, pack, SLIDE_BEHIND, lit, light.light_energy, d, SLIDE_LIGHT_MAX], lit <= SLIDE_LIGHT_MAX)
			fx.queue_free()
	print("%d checks, %d failed" % [_checks, _failures])
	print("PASS" if _failures == 0 and _checks > 0 else "FAIL")
	get_tree().quit(0 if _failures == 0 else 1)


func _check(what: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		print("  FAIL: %s" % what)
	else:
		print("  ok: %s" % what)
