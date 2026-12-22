class_name AwWeaponArt
extends RefCounted

## The one file with a filename in it: which model each of [AwWeaponPack]'s weapons wears and how it is held.
## A model's origin is at the grip, its muzzle toward -Z, in metres (tools/bake_models.py makes them so).

const MODEL_DIR := "res://addons/fc_weapons/assets/models"
const ID_PREFIX := "aw_"

## One size per tier (all within 2x of each other, the selftest checks it), so the game's life-size hands meet every gun at
## about the same size; per-weapon scales from 0.2 to 1.7 had drawn an 8x spread of gun sizes.
## A gun over a metre long (marksman 1.10 m, lmg 1.05 m), or with a stock 0.47 m behind its grip (drum shotgun), takes 0.6, so it is drawn about a
## rifle's length and its stock stays in front of the eye.
## A tier's roll is a few degrees, as on the judged rows: the old 22-30 degree cant drew every untuned gun on its side
## and its stock across the eye (owner frame, LMG and SMG, 2026-12-02).
const _SIDEARM :={"hold": Vector3(0.14, -0.13, -0.32), "rot": Vector3(0, 5, 4), "scale": 1.15, "zoom": 0.9}
const _LONG := {"hold": Vector3(0.14, -0.08, -0.44), "rot": Vector3(0, 4, 6), "scale": 0.7, "zoom": 0.8}
const _HEAVY := {"hold": Vector3(0.16, -0.09, -0.48), "rot": Vector3(0, 4, 6), "scale": 0.6, "zoom": 0.8}

## weapon id -> {model, muzzle, motion, tier, reload, view}; `reload` is the view model's reload phases, `aim` is tools/measure_sights.py's. `view` without hold/rot/scale/zoom takes its tier's;
## a `scope` style's `ocular` is [x, y, z, radius] of the eye-end glass; `ads` is the row's own AwAdsRules keys; `muzzle_offset` is the bore's end off the grip's axis (AwModelCache.muzzle_bore), written here so no model loads;
## `thrown_span` sizes a grenade in the hand; `mag_node`, `hand_grip`, `bolt_node` and `bolt_travel` name model parts a reload or bolt cycle moves (AwWeaponVisual).
const WEAPONS := {
	&"knife": {"model": "combat_knife", "world_scale": 1.0, "world_rotation": Vector3(130.0, 0.0, 0.0), "world_matte": 0.2, "hands_life": 0.65, "grip_socket": Vector3(0.0, -0.021, 0.0148), "hand_axis": Vector3(0.0, 0.86, -0.51), "muzzle": 0.0, "weight": 1.6, "motion": "melee", "tier": "melee", "view": {"rot": Vector3(4.8, -130.8, -76.1), "scale": 0.52, "hold": Vector3(0.15, -0.14, -0.40)}},
	&"pistol": {"world_matte": 0.2, "world_tints": {"service_pistol": Color(0.5, 0.5, 0.53)}, "view_tints": {"service_pistol": Color(0.5, 0.5, 0.53)}, "model": "pistol_ph", "hands": 2, "measured_grip": true, "mag_node": "magazine", "muzzle": 0.211, "muzzle_offset": Vector3(-0.0007, 0.0619, 0.0000), "tier": "sidearm", "ads": {"hip_fit_grip_x": 0.77, "hip_fit_grip_y": 0.67, "hip_fit_muzzle_y": 0.53, "hip_zero": 3.0, "hip_cant": 1.0}, "reload": {"style": "pistol"}, "support_grip": Vector3(-0.028, -0.004, -0.004), "grip_socket": Vector3(-0.012, 0.002, 0.004), "hand_grip": {"curl": 70.0, "support_curl": 60.0, "support": "side"}, "forearm_scale": 0.85, "bolt_node": "slide", "bolt_travel": 0.030, "cycle_style": "slide", "cycle_time": 0.09, "view": {"hold": Vector3(0.12, -0.06, -0.36), "scale": 0.75, "rot": Vector3(0, 4, 10), "aim": Vector3(-0.001, -0.076, -0.306)}},
	&"revolver": {"world_matte": 0.2, "world_tints": {"revolver": Color(0.5, 0.5, 0.53)}, "view_tints": {"revolver": Color(1.1, 1.08, 1.05)}, "model": "revolver", "measured_grip": true, "grip_socket": Vector3(-0.012, -0.029, 0.0192), "support_grip": Vector3(-0.028, -0.037, 0.0132), "ejects": false, "muzzle": 0.254, "muzzle_offset": Vector3(0.0014, 0.0329, 0.0000), "tier": "sidearm", "ads": {"hip_fit_grip_x": 0.75, "hip_fit_grip_y": 0.625, "hip_fit_muzzle_y": 0.53, "hip_zero": 6.0, "hip_cant": 0.3}, "reload": {"style": "revolver", "hands": {"open": {"left": ["cylinder", [0.0, -0.05, -0.03]]}, "dump": {"left": ["cylinder", [0.0, -0.03, -0.02]]}}}, "hand_grip": {"curl": 70.0, "support_curl": 60.0, "support": "side"}, "view": {"hold": Vector3(0.1, -0.05, -0.48), "scale": 1.0, "rot": Vector3(0, 0, 10), "aim": Vector3(0.000, -0.046, -0.327)}},
	&"machine_pistol": {"world_scale": 1.0, "hands_life": 1.0, "model": "machine_pistol", "grip_socket": Vector3(0.0, -0.038, -0.025), "measured_grip": true, "muzzle": 0.308, "muzzle_offset": Vector3(0.0063, 0.0360, 0.0000), "tier": "sidearm", "reload": {"style": "pistol", "anchors": {"below": [0.0, -0.13, 0.0], "pouch": [-0.06, -0.1, -0.03]}}, "support_grip": Vector3(0.0, -0.065, -0.178), "view": {"hold": Vector3(0.14, -0.125, -0.42), "scale": 0.75, "rot": Vector3(0, 5, 4), "aim": Vector3(0.000, -0.085, -0.262)}, "ads": {"hip_fit_grip_y": 0.71}},
	&"derringer": {"model": "derringer", "grip_socket": Vector3(0.0, -0.025, 0.018), "measured_grip": true, "ejects": false, "muzzle": 0.088, "muzzle_offset": Vector3(0.0000, 0.0124, 0.0000), "tier": "sidearm", "reload": {"style": "launcher", "round": "round", "case": "casing", "prop_scale": 1.2, "anchors": {"breech": [0.0, 0.02, -0.005], "pouch": [-0.07, -0.15, 0.05], "near": [-0.03, -0.08, 0.04]}}, "support_grip": Vector3(-0.016, -0.033, 0.012), "ads": {"hip_cover_h": 0.27}, "view": {"hold": Vector3(0.10, 0.0, -0.36), "aim": Vector3(0.000, -0.0291, -0.303)}},
	&"smg": {"world_matte": 0.2, "world_tints": {"Maglow": Color(0.6, 0.6, 0.6), "material": Color(1.0, 1.0, 1.0)}, "view_tints": {"Maglow": Color(1.53, 1.5, 1.46), "material": Color(1.58, 1.54, 1.48)}, "model": "smg", "measured_grip": true, "grip_socket": Vector3(0.0, -0.036, 0.01), "support_grip": Vector3(0.0, 0.02, -0.30), "mag_node": "magazine", "bolt_node": "bolt", "bolt_travel": 0.05, "fore_along": 0.68, "hands_life": 1.0, "muzzle": 0.387, "muzzle_offset": Vector3(0.0000, 0.0494, 0.0000), "tier": "primary", "reload": {"style": "magazine", "rock": 18.0, "show_turn": [0.0, 75.0, 0.0], "prop_scale": 1.35, "anchors": {"below": [-0.03, -0.09, -0.13], "pouch": [-0.07, -0.11, -0.10]}}, "ads": {"red_dot_hip": false, "hip_cover_w": 0.34, "hip_fit_grip_x": 0.78, "hip_fit_grip_y": 0.82}, "view": {"sight": "red_dot", "aim": Vector3(0.000, -0.1245, -0.443)}},
	&"carbine": {"model": "carbine", "world_support_grip": Vector3(0.0, 0.022, -0.234), "grip_socket": Vector3(0.0, -0.05, 0.03), "measured_grip": true, "hands_life": 1.0, "mag_node": "magazine", "bolt_node": "bolt", "bolt_travel": 0.07, "fore_along": 0.68, "muzzle": 0.477, "muzzle_offset": Vector3(-0.0013, 0.0511, 0.0000), "tier": "primary", "reload": {"style": "magazine", "rock": 22.0, "anchors": {"below": [0.0, -0.12, -0.14], "pouch": [-0.07, -0.2, -0.2]}}, "view": {"aim": Vector3(0.000, -0.1000, -0.433)}},
	&"rifle": {"view_tints": {"own_ak_steel": Color(2.05, 2.0, 1.9)}, "world_matte": 0.2, "world_scale": 1.0, "world_support_grip": Vector3(0.0, 0.0, -0.27), "weight": 1.6, "hands_life": 1.0, "model": "rifle", "mag_node": "magazine", "bolt_node": "bolt", "bolt_travel": 0.07, "grip_socket": Vector3(0.0, -0.06, 0.045), "support_grip": Vector3(-0.006, -0.004, -0.32), "muzzle": 0.573, "muzzle_offset": Vector3(-0.0001, 0.0272, 0.0000), "tier": "primary", "reload": {"style": "magazine", "rock": 22.0, "show_turn": [0.0, 75.0, 0.0], "anchors": {"below": [0.0, -0.12, -0.12], "pouch": [-0.07, -0.2, -0.2]}}, "ads": {"view_scale": 3.0, "view_shift_x": 0.26, "view_shift_y": -0.08, "hip_grip_most_x": 0.78, "hip_grip_most_y": 0.9}, "view": {"scale": 0.42, "rot": Vector3(-6, -2, 0), "hold": Vector3(0.17, -0.15, -0.40), "aim": Vector3(0.000, -0.0744, -0.432)}},
	&"bullpup": {"view_tints": {"04___Default": Color(1.5, 1.5, 1.5), "03___Default": Color(2.15, 2.15, 2.15), "01___Default": Color(1.9, 1.9, 1.9)}, "model": "bullpup", "support_grip": Vector3(0.0, 0.02, -0.165), "grip_socket": Vector3(0.0, 0.02, -0.055), "measured_grip": true, "mag_node": "magazine", "muzzle": 0.403, "muzzle_offset": Vector3(0.0100, 0.0745, 0.0000), "tier": "primary", "reload": {"style": "magazine", "prop_real": true, "gun_scale": 1.6, "anchors": {"below": [0.0, -0.11, -0.06], "pouch": [-0.07, -0.17, -0.16]}}, "ads": {"red_dot_window": 4.0, "red_dot_hip": false, "hip_cover_h": 0.58}, "view": {"sight": "red_dot", "scale": 0.55, "hold": Vector3(0.14, -0.07, -0.52), "aim": Vector3(0.000, -0.204, -0.497)}},
	&"battle_rifle": {"model": "battle_rifle", "world_support_grip": Vector3(0.0, 0.026, -0.283), "grip_socket": Vector3(0.0, -0.05, 0.02), "measured_grip": true, "mag_node": "magazine", "muzzle": 0.672, "muzzle_offset": Vector3(0.0000, 0.0623, 0.0000), "fore_along": 0.62, "tier": "primary", "reload": {"style": "magazine", "rock": 18.0, "anchors": {"below": [0.0, -0.13, -0.14], "pouch": [-0.08, -0.2, -0.2]}}, "view": {"aim": Vector3(0.000, -0.112, -0.503)}, "ads": {"hip_fit_muzzle_x": 0.59, "hip_fit_grip_y": 0.84}},
	&"burst_rifle": {"model": "burst_rifle", "world_support_grip": Vector3(0.0, 0.0, -0.285), "measured_grip": true, "mag_node": "magazine", "bolt_node": "bolt", "bolt_travel": 0.07, "fore_along": 0.68, "muzzle": 0.579, "muzzle_offset": Vector3(0.0000, 0.0146, 0.0000), "tier": "primary", "reload": {"style": "magazine", "rock": 22.0, "show_turn": [0.0, 75.0, 0.0], "anchors": {"below": [0.0, -0.12, -0.12], "pouch": [-0.07, -0.2, -0.2]}}, "view": {"aim": Vector3(0.000, -0.072, -0.487)}},
	&"shotgun": {"model": "pump_shotgun", "hands_life": 1.0, "bolt_node": "shotgunpomp", "bolt_travel": 0.17, "bolt_axis": Vector3(0.0, 0.0, 1.0), "measured_grip": true, "grip_socket": Vector3(0.0, -0.028, 0.074), "fore_along": 0.57, "support_grip": Vector3(0.0, 0.012, -0.31), "cycle_style": "pump", "cycle_time": 0.68, "view_tints": {"R870": Color(1.76, 1.74, 1.7)}, "view_parts": {"shotgunpomp": Color(0.62, 0.42, 0.25)}, "muzzle": 0.648, "muzzle_offset": Vector3(0.0000, 0.0401, 0.0000), "tier": "primary", "ads": {"hip_fit_grip_x": 0.76, "hip_fit_grip_y": 0.78, "hip_grip_most_x": 0.8, "hip_grip_most_y": 0.9}, "reload": {"style": "tube", "prop_scale": 1.0, "prop_real": true, "anchors": {"pouch": [-0.05, -0.15, -0.20], "near": [0.0, -0.03, -0.10]}}, "view": {"hold": Vector3(0.03, 0.04, -0.5), "rot": Vector3(0, 4, 6), "aim": Vector3(0.000, -0.0751, -0.562), "ads_cut": {"node": "body", "z": 0.1}, "scale": 0.66, "arc": 0.06, "draw": [[0.0, Vector3(0.06, -0.42, 0.08), Vector3(22.0, -15.0, 35.0)], [0.4, Vector3(0.03, -0.16, 0.04), Vector3(8.0, -8.0, 16.0)], [0.72, Vector3(0.0, 0.006, 0.0), Vector3(2.0, 0.0, -3.0)], [0.88, Vector3(0.0, -0.002, 0.0), Vector3(-0.6, 0.0, 0.8)], [1.0, Vector3.ZERO, Vector3.ZERO]]}},
	&"drum_shotgun": {"view_tints": {"aa12_polymer": Color(1.7, 1.7, 1.7)}, "forearm_scale": 0.85, "hands_life": 0.75, "model": "drum_shotgun", "support_grip": Vector3(0.0, -0.075, -0.335), "grip_socket": Vector3(0.0, -0.055, 0.03), "measured_grip": true, "muzzle": 0.676, "muzzle_offset": Vector3(0.0000, 0.0395, 0.0000), "fore_along": 0.27, "tier": "primary", "reload": {"style": "magazine", "part": "drum_magazine", "prop_scale": 2.3, "gun_scale": 1.6, "anchors": {"below": [0.0, -0.094, -0.051], "pouch": [-0.06, -0.145, -0.136]}}, "view": {"scale": 0.6, "hold": Vector3(0.14, -0.08, -0.52), "aim": Vector3(0.000, -0.135, -0.464)}},
	&"marksman": {"world_matte": 0.2, "hands_life": 1.0, "model": "marksman", "grip_socket": Vector3(0.0, -0.05, 0.0), "measured_grip": true, "bolt_node": "bolt", "bolt_travel": 0.08, "bolt_lift": 60.0, "bolt_pivot": Vector3(0.0, 0.0415, -0.095), "cycle_style": "bolt", "cycle_time": 0.75, "cycle_at": Vector3(0.05, -0.018, -0.087), "bolt_hand_turn": Vector3(0.0, 0.0, -45.0), "wall": {"wall_max": 0.5}, "muzzle": 0.84, "muzzle_offset": Vector3(0.0, 0.0415, 0.0), "fore_along": 0.5, "tier": "primary", "reload": {"style": "magazine", "anchors": {"below": [0.0, -0.2, -0.1], "pouch": [-0.1, -0.28, -0.2]}}, "ads": {"hip_fit_muzzle_x": 0.61, "hip_fit_grip_y": 0.8, "view_shift_x": 0.26, "view_shift_y": -0.08, "view_shift_z": -0.17}, "view": {"hold": Vector3(0.11, -0.13, -0.45), "rot": Vector3(0, 0, 0), "aim": Vector3(0.0, -0.116, -0.45), "scale": 0.62, "zoom": 0.45, "zoom_levels": [40.0, 15.0], "scoped": true, "scope": {"lens_circle": 0.52, "ocular": [0.0, 0.0855, -0.0365, 0.0155]}}},
	&"lmg": {"world_matte": 0.2, "world_tints": {"M60_Long": Color(0.5, 0.5, 0.52), "M60_bodyBi": Color(0.5, 0.5, 0.52), "M60_TopCover": Color(0.5, 0.5, 0.52), "M60_BIBolts": Color(0.55, 0.55, 0.57)}, "view_tints": {"M60_Long": Color(1.1, 1.06, 1.0), "M60_bodyBi": Color(1.1, 1.06, 1.0), "M60_TopCover": Color(1.1, 1.06, 1.0), "M60_BIBolts": Color(1.1, 1.07, 1.03), "M60_Inside": Color(1.08, 1.04, 1.0)}, "world_scale": 0.9, "hands_life": 1.0, "model": "lmg", "grip_socket": Vector3(0.0, -0.02, 0.01), "measured_grip": true, "wall": {"wall_max": 0.35, "wall_lean": 0.5}, "max_lean": 0.14, "ads": {"hip_fit_muzzle_x": 0.6}, "muzzle": 0.769, "muzzle_offset": Vector3(0.0000, 0.0999, 0.0000), "fore_along": 0.36, "support_grip": Vector3(-0.025, 0.04, -0.36), "belt_feed": true, "tier": "primary", "reload": {"style": "belt", "prop_scale": 0.8, "cover": {"material": "M60_TopCover", "hinge": [0.0, 0.112, -0.115], "open": 50.0}, "anchors": {"cover": [-0.02, 0.15, -0.04], "bolt": [0.045, 0.07, -0.122]}, "hands": {"lift": {"left": ["cover", [-0.02, 0.045, 0.0]]}, "cover_open": {"left": ["cover", [-0.01, 0.075, -0.02]]}, "belt_lay": {"left": ["cover", [-0.02, 0.0, -0.03]]}, "cover_close": {"left": ["cover", [-0.01, 0.08, -0.02]]}, "slap": {"left": ["cover", [-0.02, 0.045, 0.0]]}, "charge_back": {"right": ["bolt", [0.0, 0.0, 0.05]]}}}, "view": {"hold": Vector3(0.17, -0.19, -0.50), "rot": Vector3(0, 4, 1), "scale": 0.5, "aim": Vector3(0.000, -0.168, -0.486), "ads_cut": {"node": "body", "z": -0.02}}},
	&"sniper": {"world_matte": 0.2, "world_tints": {"bolt_action_rifle_7_62": Color(0.52, 0.48, 0.45), "bolt_action_rifle_7_62_accesories": Color(0.45, 0.43, 0.42)}, "view_tints": {"bolt_action_rifle_7_62": Color(0.88, 0.85, 0.82), "bolt_action_rifle_7_62_accesories": Color(0.45, 0.43, 0.42)}, "model": "sniper_ph", "world_scale": 1.0, "world_support_grip": Vector3(0.0, 0.04, -0.26), "world_scope": {"ocular": [-0.004, 0.112, -0.05, 0.016], "housing": [[0.4, 1.0], [0.4, 1.3], [0.0, 1.45], [-2.6, 1.45], [-3.2, 1.05], [-5.4, 1.05], [-5.4, 1.13], [-5.9, 1.13], [-5.9, 1.05], [-9.4, 1.05], [-9.4, 1.13], [-9.9, 1.13], [-9.9, 1.05], [-12.5, 1.05], [-14.0, 1.6], [-17.5, 1.6], [-17.5, 1.1]], "housing_sides": 16, "housing_matte": true}, "hands": 2, "hands_life": 1.0, "bolt_node": "bolt", "eject_speed": 0.5, "bolt_travel": 0.08, "bolt_lift": 75.0, "bolt_pivot": Vector3(0.0006, 0.077, 0.0), "cycle_style": "bolt", "cycle_time": 0.9, "cycle_at": Vector3(0.031, 0.055, -0.107), "bolt_hand_turn": Vector3(0.0, 0.0, -85.0), "muzzle": 0.804, "muzzle_offset": Vector3(-0.0001, 0.0772, 0.0000), "grip_socket": Vector3(0.0, 0.015, 0.045), "support_grip": Vector3(0.0, 0.05, -0.30), "tier": "heavy", "reload": {"style": "bolt", "clip": 1, "part": "cartridge", "gun_scale": 1.4, "anchors": {"pouch": [-0.1, -0.28, -0.2]}}, "ads": {"view_shift_x": 0.26, "view_shift_y": -0.08}, "view": {"hold": Vector3(0.11, -0.09, -0.60), "aim": Vector3(0.000, -0.116, -0.392), "rot": Vector3(0.5, 1.0, 0), "scale": 0.74, "zoom": 0.3, "zoom_levels": [40.0, 10.0], "scoped": true, "scope": {"lens_circle": 0.52, "ocular": [0.0, 0.107, -0.074, 0.0145], "housing": [[-0.06, 0.98, 1], [0.05, 1.02, 1], [0.1, 1.06, 1], [0.12, 1.1], [0.12, 1.3], [0.04, 1.34], [-0.4, 1.34], [-0.55, 1.25], [-3.8, 1.25], [-3.8, 1.33, 1], [-4.3, 1.33, 1], [-4.3, 1.25], [-8.2, 1.25], [-8.2, 1.33, 1], [-8.7, 1.33, 1], [-8.7, 1.25], [-9.6, 1.25], [-10.2, 1.4], [-10.8, 1.45], [-15.6, 1.45], [-16.0, 1.42, 1], [-16.0, 1.3, 1]], "housing_matte": true}}},
	&"minigun": {"world_scale": 1.4, "world_offset": Vector3(0.02, -0.055, -0.035), "hands_life": 1.0, "model": "minigun", "measured_grip": true, "muzzle": 0.908, "muzzle_offset": Vector3(-0.0007, -0.1257, 0.0000), "fore_along": 0.32, "grip_socket": Vector3(0.0, -0.015, -0.002), "support_grip": Vector3(0.0, -0.14, -0.33), "belt_feed": true, "tier": "heavy", "reload": {"style": "belt"}, "view": {"rot": Vector3(0, 4, 6), "scale": 0.42, "aim": Vector3(0.000, -0.072, -0.27)}, "ads": {"hip_fit_clear": 0.07, "hip_grip_most_x": 0.78}},
	&"launcher": {"world_matte": 0.2, "view_tints": {"VR_DefaultMaterial": Color(1.47, 1.45, 1.42)}, "world_scale": 1.45, "world_offset": Vector3(0.02, -0.063, -0.045), "world_rotation": Vector3(0.0, 6.0, 0.0), "hands_life": 1.0, "forearm_scale": 0.7, "model": "rocket_launcher", "ads": {"hip_fit_clear": -0.4, "hip_cover_w": 0.39, "hip_fit_grip_x": 0.85, "hip_fit_grip_y": 0.82, "hip_fit_muzzle_y": 0.52}, "muzzle": 0.406, "muzzle_offset": Vector3(-0.0001, 0.0864, 0.0000), "grip_socket": Vector3(0.0, -0.018, -0.16), "support_grip": Vector3(0.0, 0.03, -0.30), "world_support_grip": Vector3(0.0, -0.062, -0.15), "tier": "heavy", "reload": {"style": "rocket_muzzle", "round": "rocket", "prop_real": true, "eject": "none", "anchors": {"breech": [0.0, 0.09, 0.6], "pouch": [-0.14, -0.04, 0.04], "near": [-0.1, -0.03, 0.04]}}, "view": {"hold": Vector3(-0.03, -0.17, -0.8), "scale": 0.72, "pull_min": 0.9, "aim": Vector3(0.000, -0.175, -0.844)}},
	&"quad_launcher": {"model": "quad_rocket_launcher", "world_matte": 0.2, "world_scale": 0.8, "world_offset": Vector3(0.02, -0.05, -0.03), "world_support_grip": Vector3(0.0, 0.0, -0.195), "world_rotation": Vector3(0.0, 0.0, 0.0), "hands": 2, "hands_life": 1.0, "muzzle": 0.448, "muzzle_offset": Vector3(0.0000, 0.1750, 0.0000), "grip_socket": Vector3(0.0, 0.0, 0.035), "support_grip": Vector3(0.0, 0.005, -0.188), "max_lean": 0.6, "ads": {"hip_fit_grip_x": 0.72, "hip_fit_grip_y": 0.8}, "tier": "heavy", "reload": {"style": "rear_tube", "round": "rocket", "prop_real": true, "prop_scale": 0.95, "eject": "none", "anchors": {"rear": [0.03, 0.18, 0.43], "breech": [0.05, 0.15, 0.38], "pouch": [-0.12, 0.0, 0.12], "near": [-0.08, 0.12, 0.2]}}, "view": {"scale": 0.4, "hold": Vector3(0.18, -0.144, -0.50), "aim": Vector3(0.000, -0.320, -0.679)}},
	&"grenade_launcher": {"view_tints": {"park": Color(1.55, 1.55, 1.55)}, "world_tints": {"park": Color(1.7, 1.7, 1.7)}, "world_matte": 0.2, "model": "grenade_launcher", "world_scale": 1.0, "world_offset": Vector3(0.0, -0.045, 0.0), "hands": 2, "hands_life": 0.8, "grip_socket": Vector3(0.0, -0.066, 0.029), "support_grip": Vector3(0.0, 0.01, -0.404), "measured_grip": true, "muzzle": 0.522, "muzzle_offset": Vector3(-0.0001, 0.1009, 0.0000), "fore_along": 0.31, "fore_up": 0.3, "tier": "heavy", "ads": {"red_dot_hip": false, "hip_fit_grip_x": 0.775, "hip_fit_grip_y": 0.795, "hip_fit_muzzle_y": 0.615}, "reload": {"style": "cylinder", "prop_real": true, "anchors": {"cylinder": [0.059, 0.066, -0.115], "breech": [0.059, 0.066, -0.115], "pouch": [-0.06, -0.15, 0.0], "near": [0.075, 0.04, -0.05]}}, "view": {"scale": 0.4, "sight": "red_dot", "rot": Vector3(0, 0, 2), "hold": Vector3(0.08, -0.06, -0.45), "aim": Vector3(0.000, -0.218, -0.420)}},
	&"beamer": {"model": "plasma_rifle", "support_grip": Vector3(0.0, -0.25, -0.38), "grip_socket": Vector3(0.0, -0.235, 0.025), "measured_grip": true, "muzzle": 0.673, "muzzle_offset": Vector3(0.0004, -0.0858, 0.0000), "fore_along": 0.32, "tier": "heavy", "reload": {"style": "cell"}, "ads": {"red_dot_hip": false, "hip_fit_grip_y": 0.81}, "view": {"sight": "red_dot", "scale": 0.5, "aim": Vector3(0.000, -0.127, -0.498)}},
	&"charge_rifle": {"model": "energy_rifle", "grip_socket": Vector3(0.0, -0.025, -0.0295), "world_scale": 1.0, "hands_life": 1.0, "measured_grip": true, "muzzle": 0.598, "muzzle_offset": Vector3(0.0017, 0.0569, 0.0000), "fore_along": 0.58, "fore_up": 0.4, "wall": {"wall_max": 0.45}, "tier": "heavy", "reload": {"style": "cell", "anchors": {"well": [0.0, 0.0, -0.09], "below": [0.0, -0.15, -0.09], "pouch": [-0.08, -0.22, -0.15]}}, "view": {"aim": Vector3(-0.002, -0.141, -0.452), "zoom": 0.4, "hold": Vector3(0.14, -0.12, -0.42), "rot": Vector3(0, 5, 5), "scoped": true, "scope": {"lens_circle": 0.5, "mil_ticks": false, "ocular": [0.002, 0.1195, -0.029, 0.0155], "housing": [[-0.1, 0.98, 1], [0.12, 1.02, 1], [0.22, 1.1, 1], [0.26, 1.14], [0.28, 1.3], [0.12, 1.34], [-1.2, 1.34], [-1.4, 1.3], [-1.4, 1.1]], "housing_matte": true}}},
	&"frag": {"model": "frag_grenade", "world_scale": 1.0, "world_offset": Vector3(-0.029, -0.068, -0.053), "world_rotation": Vector3(57.2, 30.2, 42.5), "hands_life": 1.0, "muzzle": 0.0, "motion": "throw", "tier": "thrown", "ads": {"thrown_span": 0.053}, "view": {"hold": Vector3(0.17, -0.10, -0.36)}},
	&"sticky": {"model": "frag_grenade_alt", "world_scale": 1.0, "world_offset": Vector3(-0.028, -0.065, -0.055), "world_rotation": Vector3(57.2, 30.2, 42.5), "hands_life": 1.0, "muzzle": 0.0, "motion": "throw", "tier": "thrown", "ads": {"thrown_span": 0.056}, "view": {"hold": Vector3(0.17, -0.10, -0.36)}},
	&"flash": {"model": "flash_grenade", "world_scale": 1.0, "world_offset": Vector3(-0.018, -0.070, -0.056), "world_rotation": Vector3(57.2, 30.2, 42.5), "hands_life": 1.0, "muzzle": 0.0, "motion": "throw", "tier": "thrown", "ads": {"thrown_span": 0.076}, "view": {"hold": Vector3(0.17, -0.10, -0.36)}},
	&"smoke": {"model": "smoke_grenade", "world_scale": 1.0, "world_offset": Vector3(-0.028, -0.066, -0.055), "world_rotation": Vector3(57.2, 30.2, 42.5), "hands_life": 1.0, "muzzle": 0.0, "motion": "throw", "tier": "thrown", "ads": {"thrown_span": 0.08}, "view": {"hold": Vector3(0.17, -0.10, -0.36)}},
	&"incendiary": {"model": "incendiary_grenade", "world_scale": 1.0, "world_offset": Vector3(-0.025, -0.068, -0.055), "world_rotation": Vector3(57.2, 30.2, 42.5), "hands_life": 1.0, "muzzle": 0.0, "motion": "throw", "tier": "thrown", "ads": {"thrown_span": 0.088}, "view": {"hold": Vector3(0.17, -0.10, -0.36)}},
}

## Who made each model ([method AwSpawnProvider.credits]); CREDITS.md says the same for people.
const CREDITS: Array[Dictionary] = [
	{"id": "naudaff3d-aa12", "model": "drum_shotgun", "author": "Naudaff3D", "licence": "CC-BY-4.0", "url": "https://sketchfab.com/3d-models/aa-12-redesign-c68a127798084ca7b302d6066bc23a25"},
	{"id": "manny-ruiz-plasma", "model": "plasma_rifle", "author": "Manny Ruiz", "licence": "CC-BY-4.0", "url": "https://sketchfab.com/3d-models/plasma-rifle-bf439e8a1f8e41888d7e94592c352807"},
	{"id": "paolinorenzo-rpg7", "model": "rocket_launcher", "author": "paolinorenzo", "licence": "CC-BY-4.0", "url": "https://sketchfab.com/3d-models/rpg-7-6c8683f0dbc04d75b610a2e656e639a8"},

	{"id": "ambientcg-metal", "model": "surface detail on every gun (Metal038, Metal027)", "author": "ambientCG", "licence": "CC0-1.0", "url": "https://ambientcg.com/view?id=Metal038"},
	{"id": "polyhaven-guns", "model": "pistol, sniper (service_pistol, bolt_action_rifle_7_62; 2K PBR)", "author": "Mateusz Sadek (Poly Haven)", "licence": "CC0-1.0", "url": "https://polyhaven.com/a/service_pistol"},
	{"id": "lamoot-rifle", "model": "rifle (high-poly AK, rebuilt by tools/build_own_ak.py)", "author": "Lamoot", "licence": "CC0-1.0", "url": "https://opengameart.org/content/high-poly-ak-47"},
	{"id": "firearm-sound-library", "model": "every gun's own report (sounds, cut by tools/make_fire_sounds.py)", "author": "Ben Jaszczak, Brian Nelson, Kevin Heras, Matthew Nanney (The Free Firearm Sound Library)", "licence": "CC0-1.0", "url": "https://opengameart.org/content/the-free-firearm-sound-library"},
	{"id": "oga-rocket-sounds", "model": "launcher and quad_launcher reports (sounds: rocket launch, missile)", "author": "qubodup, mikeask", "licence": "CC0-1.0", "url": "https://opengameart.org/content/rocket-launch"},
	{"id": "freesound-handling", "model": "the handling cues (sounds/handling: magazine, charging handle, slide, bolt, pump, cylinder, dry fire, draw; cut by tools/make_handling_sounds.py)", "author": "wadaltmon, NoonerBear, nikkolaus, Zott820, TotallyPhilip, Guy_Personface, serøutōnin--deprivəd, huddwink (Freesound)", "licence": "CC0-1.0", "url": "https://freesound.org/s/263513/"},
	{"id": "fainclaw-energy", "model": "energy_rifle (high-poly, 2K PBR, rebuilt by tools/build_sf_rifles.py)", "author": "Fainclaw", "licence": "CC-BY-4.0", "url": "https://sketchfab.com/3d-models/gameready-sci-fi-energy-rifle-b50bbacccf794e7fa0bc9c61c80d0315"},
	{"id": "8siandude-burst", "model": "burst_rifle (high-poly, 2K PBR, rebuilt by tools/build_sf_rifles.py)", "author": "8sianDude", "licence": "CC-BY-4.0", "url": "https://sketchfab.com/3d-models/howa-type-89-assault-rifle-40ed169fba7d478190f1ad57a42857a3"},
	{"id": "ulrik-battle", "model": "battle_rifle (high-poly, 2K PBR, rebuilt by tools/build_sf_rifles.py)", "author": "Ulrik Langvandsbråten", "licence": "CC-BY-4.0", "url": "https://sketchfab.com/3d-models/hk-g3-rifle-game-ready-2cd63366353b4e8fbc9eff81b1fe922f"},
	{"id": "tmc-launchers", "model": "launcher, grenade_launcher, quad_launcher and their reload rocket (own work, tools/build_launchers.py)", "author": "TMC", "licence": "CC0-1.0", "url": "https://github.com/zees-games/fc-weapons"},
	{"id": "tmc-thrown-melee", "model": "frag, sticky, flash, smoke and incendiary grenades, knife (own work, tools/build_thrown_melee.py)", "author": "TMC", "licence": "CC0-1.0", "url": "https://github.com/zees-games/fc-weapons"},
	{"id": "rotuma-smg", "model": "smg (2K PBR, rebuilt by tools/build_sf_rifles.py)", "author": "Rotuma", "licence": "CC-BY-4.0", "url": "https://sketchfab.com/3d-models/mp5-submachine-gun-a73b61932a0e4eecb5db5c63c158aa24"},
	{"id": "spatialneglect-carbine", "model": "carbine (2K PBR, rebuilt by tools/build_sf_rifles.py)", "author": "SpatialNeglect", "licence": "CC-BY-4.0", "url": "https://sketchfab.com/3d-models/classic-m4-31a6d8c46eae4750bcf3458dee2d4b45"},
	{"id": "dushkov-derringer", "model": "derringer (2K PBR, rebuilt by tools/build_sf_rifles.py)", "author": "Alexandar Dushkov", "licence": "CC-BY-4.0", "url": "https://sketchfab.com/3d-models/remington-model-95-double-derringer-d5730f07610f4d6586999d7489370d6e"},
	{"id": "sf-minigun", "model": "minigun (2K PBR, rebuilt by tools/build_sf_rifles.py)", "author": "Nik Vega", "licence": "CC-BY-4.0", "url": "https://sketchfab.com/3d-models/minigun-m-134-2961cd5d09844921b045761108956470"},
	{"id": "sf-revolver", "model": "revolver (2K PBR, rebuilt by tools/build_sf_rifles.py)", "author": "Mateusz Woliński", "licence": "CC-BY-4.0", "url": "https://sketchfab.com/3d-models/monster-hunters-666-cal-revolver-7c374cf2cf0a434eb6428bef6a6b495b"},
	{"id": "sf-bullpup", "model": "bullpup (2K PBR, rebuilt by tools/build_sf_rifles.py)", "author": "hunter26", "licence": "CC-BY-4.0", "url": "https://sketchfab.com/3d-models/bullpup-assault-rifle-f46e4deb834c45de9c58474fc0d358c4"},
	{"id": "sf-machine_pistol", "model": "machine_pistol (2K PBR, rebuilt by tools/build_sf_rifles.py)", "author": "8sianDude", "licence": "CC-BY-4.0", "url": "https://sketchfab.com/3d-models/minebea-pm-9-m9-machine-pistol-9f37aafc02f44e07967703c30e0ec22b"},
	{"id": "ondra-lmg", "model": "lmg (2K PBR, rebuilt by tools/build_sf_rifles.py)", "author": "Matej Ondra", "licence": "CC-BY-4.0", "url": "https://sketchfab.com/3d-models/m60-free-game-ready-3bd29c932abf42078d0f757d9553cadf"},
	{"id": "8siandude-spr", "model": "marksman (2K PBR, rebuilt by tools/build_sf_rifles.py)", "author": "8sianDude", "licence": "CC-BY-4.0", "url": "https://sketchfab.com/3d-models/fn-spr-a3g-9931c4b26dab4a878cdff7989731d25b"},
	{"id": "8siandude-r870", "model": "pump_shotgun (2K PBR, rebuilt by tools/build_sf_rifles.py)", "author": "8sianDude", "licence": "CC-BY-4.0", "url": "https://sketchfab.com/3d-models/remington-870-police-magnum-12-gauge-shotgun-eea11de7e9d24b6683962b8388c319eb"},
]

## The view rig's wall response per tier (`wall_*` keys, into each def's `params.ads`): a long gun needs a deeper retreat than a pistol to clear a wall.
const WALL_BY_TIER := {
	"melee": {"wall_reach": 0.6},
	"primary": {"wall_max": 0.7, "wall_push": 1.2},
	"heavy": {"wall_max": 0.8, "wall_push": 1.3},
}


## The ADS keys for [param id]: its tier's wall keys, over-ridden by the row's own `wall` and `ads`; empty for the sidearm, whose defaults suit it.
## A row's own `wall` beats its tier's: the smg, short and drawn near the eye, stops at 0.35 (a long gun's 0.7
## pulled it into the eye running into a wall, both forearms 0.14 m into its receiver's box; 0.35 leaves 0.1 for a frame).
static func wall_row(id: StringName) -> Dictionary:
	if not WEAPONS.has(id):
		return {}
	var out: Dictionary = (WALL_BY_TIER.get(str(WEAPONS[id]["tier"]), {}) as Dictionary).duplicate()
	out.merge(WEAPONS[id].get("wall", {}) as Dictionary, true)
	out.merge(WEAPONS[id].get("ads", {}) as Dictionary, true)
	return out


## The role each tier dresses when a host skins its own weapons by role.
const ROLE_OF := [&"pistol", &"smg", &"carbine", &"rifle", &"shotgun", &"sniper", &"launcher", &"frag"]


static func model_path(file: String) -> String:
	return MODEL_DIR.path_join(file + ".glb")


## The family's hand size (the pistol's, and the game's default for every gun).
const HAND_SCALE := 0.45
## The smallest share of [constant HAND_SCALE] a gun drawn under its tier's size sizes its hands to (1 keeps the family's hand
## on every sidearm). At 0.6 the pistol and revolver were held by hands at 0.54 of life size against grips drawn at life size:
## the revolver's grip ran 1.98 knuckle spans below the firing hand and the pistol's 1.68, against about 1.1 and 0.9 in life
## (FC headless_viewarms grip-vs-hand check, revolver round 12; the judge's "grip about twice too long").
const HAND_SIZE_FLOOR := 1.0

## One row with its model path resolved and its tier's hold filled in.
static func row_of(id: StringName) -> Dictionary:
	var src: Dictionary = WEAPONS[id]
	var out := src.duplicate(true)
	out["model"] = model_path(str(src["model"]))
	out["motion"] = str(src.get("motion", "gun"))

	if out["motion"] == "gun":
		var tier: Dictionary = _SIDEARM if src["tier"] == "sidearm" else (_HEAVY if src["tier"] == "heavy" else _LONG)
		var view: Dictionary = tier.duplicate()
		view.merge(src["view"] as Dictionary, true)
		out["view"] = view
		# The baked models have the origin at the grip, so the palm goes there unless the row is
		# marked measured_grip, which leaves the palm to HandReach's measurement of the mesh.
		if not bool(src.get("measured_grip", false)) and not src.has("grip_socket"):
			out["grip_socket"] = Vector3.ZERO
		if src["tier"] == "sidearm" and not out.has("forearm_scale"):
			out["forearm_scale"] = 0.85
		# A sidearm drawn smaller than its tier gets hands sized to it, never under HAND_SIZE_FLOOR of the family's (at 1, the
		# family's own). Long guns hold at the fore-end and keep the game's hands at any drawn size.
		var ratio := float(view["scale"]) / float(tier["scale"])
		if src["tier"] == "sidearm" and ratio < 1.0 and not out.has("hand_scale"):
			out["hand_scale"] = HAND_SCALE * maxf(ratio, HAND_SIZE_FLOOR)

	return out


## role -> row, for a host that dresses its own weapons by role.
static func role_rows() -> Dictionary:
	var out := {}
	for role: StringName in ROLE_OF:
		out[role] = row_of(role)
	return out


## <prefix><id> -> row, for the weapons this pack defines ([method AwWeaponPack.weapons] with the same prefix).
static func weapon_rows(prefix: String = ID_PREFIX) -> Dictionary:
	var out := {}
	for id: StringName in WEAPONS:
		out[StringName(prefix + String(id))] = row_of(id)
	return out
