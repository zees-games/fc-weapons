class_name AwAttachmentSockets
extends RefCounted

## `bare` mounts take parts that only change numbers until they get a position. Mount `ammo` is never here: a bullet gun gets it in [AwWeaponPack].
## Model name -> mount -> position in model space (origin at the grip, muzzle toward -Z), from tools/measure_sockets.gd; a mount a gun lacks is left out (built-in sight, pump, tube; a launcher has only `warhead`). `replaces` names parts an optic hides; `mag` is the magazine node the socket rides on, `magazine_tilt` (degrees) its floorplate slope toward the muzzle, `mag_loop` how far a pull loop hangs past that floorplate (metres; the extension encloses it).
## `optic_scale` is raised on a long gun until its window reads (examples/aw_selftest_ads_optics.gd); `scope_scale` is the long scope's own, where that size would put its eyepiece in the face.
## Rows are hand-corrected where the measured point was off the gun; examples/aw_selftest_attach_contact.gd holds every one to the surface, so check a re-measured row with it.
const SOCKETS := {
	&"pistol_ph": {"bare": ["grip"], "muzzle": Vector3(0.0, 0.058, -0.211), "optic": Vector3(0.0, 0.067, -0.072), "optic_scale": 0.65, "side": Vector3(0.014, 0.058, -0.121), "magazine": Vector3(0.0, -0.042, -0.003), "mag": "magazine", "mag_size": Vector2(0.016, 0.038)},
	&"revolver": {"bare": ["grip"], "optic": Vector3(0.0, 0.041, -0.09), "optic_scale": 0.72, "side": Vector3(0.0105, 0.031, -0.135)},
	&"machine_pistol": {"bare": ["grip"], "muzzle": Vector3(0.0055, 0.037, -0.308), "optic": Vector3(0.0, 0.067, 0.0), "optic_scale": 1.2, "side": Vector3(0.032, 0.042, -0.144)},
	&"derringer": {"bare": ["grip"], "optic": Vector3(-0.000, 0.0248, -0.041), "optic_scale": 0.55, "side_scale": 0.5, "side": Vector3(0.007, 0.011, -0.050)},  # 0.124 long
	&"smg": {"bare": ["canted", "barrel", "stock", "grip"], "muzzle": Vector3(0.0, 0.0695, -0.3804), "optic": Vector3(0.0, 0.1045, -0.078), "optic_scale": 1.2, "underbarrel": Vector3(0.0, 0.047, -0.255), "side": Vector3(0.022, 0.07, -0.23), "magazine": Vector3(0.0, -0.126, -0.190), "mag": "magazine", "mag_size": Vector2(0.0264, 0.032), "magazine_tilt": 29.0, "replaces": ["rear_base", "rear_ring", "front_post", "front_bead"]},  # 0.680 long
	&"carbine": {"bare": ["canted", "barrel", "stock", "grip"], "muzzle": Vector3(-0.001, 0.051, -0.477), "optic": Vector3(-0.001, 0.086, -0.036), "optic_scale": 1.1, "replaces": ["rear_base", "rear_ring"], "underbarrel": Vector3(-0.001, 0.022, -0.280), "side": Vector3(0.028, 0.051, -0.249), "magazine": Vector3(-0.001, -0.093, -0.123), "mag": "magazine", "mag_size": Vector2(0.025, 0.065)},  # 0.760 long
	&"rifle": {"bare": ["canted", "barrel", "stock", "grip"], "muzzle": Vector3(0.0, 0.029, -0.573), "optic": Vector3(0.0, 0.058, -0.077), "optic_scale": 1.4, "underbarrel": Vector3(0.0, 0.003, -0.330), "side": Vector3(0.017, 0.029, -0.316), "magazine": Vector3(0.0, -0.151, -0.210), "mag": "magazine", "mag_size": Vector2(0.029, 0.065), "magazine_tilt": 48.0},
	&"bullpup": {"bare": ["canted", "barrel", "stock", "grip"], "muzzle": Vector3(0.0075, 0.0745, -0.403), "optic": Vector3(0.010, 0.134, -0.050), "optic_scale": 1.4, "replaces": ["front_bead"], "magazine": Vector3(0.012, -0.070, 0.117), "mag": "magazine", "mag_size": Vector2(0.036, 0.066), "magazine_tilt": -10.0, "mag_loop": 0.016, "underbarrel": Vector3(0.0, 0.049, -0.286), "side": Vector3(0.034, 0.078, -0.226)},
	&"battle_rifle": {"bare": ["canted", "barrel", "stock", "grip"], "muzzle": Vector3(0.000, 0.062, -0.672), "optic": Vector3(0.000, 0.095, -0.078), "optic_scale": 1.35, "underbarrel": Vector3(0.000, 0.035, -0.406), "side": Vector3(0.024, 0.062, -0.365), "magazine": Vector3(0.000, -0.122, -0.167), "mag": "magazine", "mag_size": Vector2(0.028, 0.075), "magazine_tilt": 11.0},  # 1.025 long
	&"burst_rifle": {"bare": ["canted", "barrel", "stock", "grip"], "muzzle": Vector3(-0.000, 0.015, -0.579), "optic": Vector3(-0.000, 0.045, -0.062), "optic_scale": 1.5, "underbarrel": Vector3(-0.000, 0.004, -0.341), "side": Vector3(0.017, 0.015, -0.304), "magazine": Vector3(-0.000, -0.104, -0.070), "mag": "magazine", "mag_size": Vector2(0.026, 0.068), "magazine_tilt": 7.0},  # 0.916 long
	&"pump_shotgun": {"bare": ["stock", "grip"], "muzzle": Vector3(0.0, 0.057, -0.648), "optic": Vector3(0.0, 0.070, -0.08), "optic_scale": 1.5, "side": Vector3(0.023, 0.025, -0.37), "replaces": ["rear_base", "rear_ring", "front_post", "front_bead"]},
	&"drum_shotgun": {"bare": ["stock", "grip"], "muzzle": Vector3(0.0, 0.040, -0.676), "optic": Vector3(0.0, 0.111, -0.004), "optic_scale": 1.3, "underbarrel": Vector3(0.0, -0.015, -0.41), "side": Vector3(0.025, 0.040, -0.300)},
	&"marksman": {"bare": ["canted", "barrel", "stock", "grip"], "optic": Vector3(0.0, 0.064, -0.168), "optic_scale": 1.4, "scope_scale": 1.15, "replaces": ["own_scope"], "magazine": Vector3(0.0, -0.037, -0.189), "mag": "magazine", "mag_size": Vector2(0.025, 0.082), "muzzle": Vector3(0.0, 0.0415, -0.840), "underbarrel": Vector3(0.0, 0.004, -0.50), "side": Vector3(0.022, 0.04, -0.45)},
	&"lmg": {"bare": ["canted", "barrel", "stock", "grip"], "muzzle": Vector3(0.000, 0.100, -0.769), "optic": Vector3(0.000, 0.148, -0.03), "optic_scale": 1.4, "underbarrel": Vector3(0.000, 0.035, -0.38), "side": Vector3(0.025, 0.100, -0.400)},
	&"m249": {"bare": ["canted", "barrel", "stock", "grip"], "muzzle": Vector3(0.000, 0.091, -0.595), "optic": Vector3(0.000, 0.159, -0.078), "optic_scale": 1.4, "underbarrel": Vector3(0.000, 0.007, -0.363), "side": Vector3(0.026, 0.091, -0.328), "magazine": Vector3(-0.007, -0.109, -0.162), "mag": "magazine", "mag_size": Vector2(0.090, 0.070)},  # 0.891 long
	&"m250": {"bare": ["canted", "barrel", "stock", "grip"], "muzzle": Vector3(0.000, 0.104, -0.836), "optic": Vector3(0.000, 0.153, -0.198), "optic_scale": 1.4, "underbarrel": Vector3(0.000, 0.065, -0.550), "side": Vector3(0.010, 0.104, -0.506), "magazine": Vector3(-0.001, -0.081, -0.215), "mag": "magazine", "mag_size": Vector2(0.110, 0.110)},  # 1.100 long
	&"negev_ng7": {"bare": ["canted", "barrel", "stock", "grip"], "muzzle": Vector3(0.000, 0.082, -0.714), "optic": Vector3(0.000, 0.102, -0.076), "optic_scale": 1.4, "underbarrel": Vector3(0.000, -0.005, -0.360), "side": Vector3(0.040, 0.082, -0.360), "magazine": Vector3(0.008, -0.146, -0.159), "mag": "magazine", "mag_size": Vector2(0.150, 0.100)},  # 1.100 long
	&"pkp": {"bare": ["canted"], "muzzle": Vector3(0.000, 0.053, -0.821), "optic": Vector3(0.000, 0.104, -0.148), "optic_scale": 1.4, "side": Vector3(0.016, 0.053, -0.473), "magazine": Vector3(-0.002, -0.141, -0.203), "mag": "magazine", "mag_size": Vector2(0.245, 0.092)},  # 1.160 long
	&"m4a1": {"bare": ["canted", "barrel", "stock", "grip"], "optic": Vector3(0.000, 0.096, -0.070), "optic_scale": 1.1, "replaces": ["iron_rear"], "muzzle": Vector3(0.000, 0.062, -0.541), "underbarrel": Vector3(0.000, 0.032, -0.280), "side": Vector3(0.029, 0.062, -0.280), "magazine": Vector3(0.000, -0.120, -0.125), "mag": "magazine", "magazine_tilt": 7.0, "mag_size": Vector2(0.022, 0.062)},  # 0.840 long
	&"ak12": {"bare": ["canted", "barrel", "stock", "grip"], "optic": Vector3(0.000, 0.111, -0.050), "optic_scale": 1.2, "muzzle": Vector3(0.000, 0.061, -0.644), "underbarrel": Vector3(0.000, 0.029, -0.300), "side": Vector3(0.021, 0.061, -0.300), "magazine": Vector3(-0.000, -0.146, -0.206), "mag": "magazine", "magazine_tilt": 27.0, "mag_size": Vector2(0.036, 0.055)},  # 0.940 long
	&"hk416a5": {"bare": ["canted", "barrel", "stock", "grip"], "optic": Vector3(0.000, 0.103, -0.060), "optic_scale": 1.1, "replaces": ["iron_rear"], "muzzle": Vector3(0.000, 0.067, -0.569), "underbarrel": Vector3(0.000, 0.031, -0.280), "side": Vector3(0.029, 0.067, -0.280), "magazine": Vector3(-0.000, -0.117, -0.129), "mag": "magazine", "magazine_tilt": 10.0, "mag_size": Vector2(0.021, 0.061)},  # 0.900 long
	&"mrad": {"bare": ["canted", "barrel", "stock"], "muzzle": Vector3(0.000, 0.0354, -0.939), "optic": Vector3(0.000, 0.085, -0.160), "optic_scale": 1.4, "replaces": ["rear_base", "rear_ring", "front_base", "front_ear-1", "front_ear1", "front_post"], "underbarrel": Vector3(0.000, 0.019, -0.500), "side": Vector3(0.023, 0.042, -0.520), "magazine": Vector3(0.000, -0.073, -0.149), "mag": "magazine", "mag_size": Vector2(0.024, 0.106)},  # 1.260 long
	&"axmc": {"bare": ["canted", "barrel", "stock"], "muzzle": Vector3(-0.002, 0.040, -0.885), "optic": Vector3(-0.002, 0.068, -0.172), "optic_scale": 1.4, "replaces": ["rear_base", "rear_ring", "front_base", "front_ear-1", "front_ear1", "front_post"], "underbarrel": Vector3(-0.002, 0.029, -0.565), "side": Vector3(0.008, 0.040, -0.516), "magazine": Vector3(0.005, -0.064, -0.163), "mag": "magazine", "mag_size": Vector2(0.030, 0.098)},  # 1.230 long
	&"dvl10": {"bare": ["canted", "barrel", "stock"], "muzzle": Vector3(0.000, 0.055, -0.788), "optic": Vector3(0.000, 0.086, -0.140), "optic_scale": 1.3, "replaces": ["rear_base", "rear_ring", "front_base", "front_ear-1", "front_ear1", "front_post"], "underbarrel": Vector3(0.000, 0.016, -0.502), "side": Vector3(0.019, 0.055, -0.458), "magazine": Vector3(0.000, -0.024, -0.146), "mag": "magazine"},
	&"mgl_m32": {"optic": Vector3(0.000, 0.114, -0.150), "replaces": ["rear_base", "rear_ring", "front_base", "front_ear-1", "front_ear1", "front_post"]},
	&"m107a1": {"bare": ["canted", "stock"], "muzzle": Vector3(0.000, 0.056, -1.105), "optic": Vector3(0.000, 0.103, -0.180), "optic_scale": 1.4, "replaces": ["rear_notch-1", "rear_notch1", "front_bead"], "underbarrel": Vector3(0.000, 0.006, -0.480), "side": Vector3(0.031, 0.070, -0.480), "magazine": Vector3(0.000, -0.101, -0.161), "mag": "magazine", "magazine_tilt": 6.0, "mag_size": Vector2(0.033, 0.128)},  # 1.450 long
	&"aug_a3": {"bare": ["canted", "barrel", "stock", "grip"], "optic": Vector3(0.000, 0.097, -0.080), "optic_scale": 1.1, "replaces": ["rear_base", "rear_ring", "front_base", "front_ear-1", "front_ear1", "front_post"], "muzzle": Vector3(0.000, 0.057, -0.397), "underbarrel": Vector3(0.000, 0.011, -0.280), "side": Vector3(0.027, 0.057, -0.180), "magazine": Vector3(-0.000, -0.134, 0.135), "mag": "magazine", "magazine_tilt": 20.0, "mag_size": Vector2(0.030, 0.076)},  # 0.790 long
	&"m1014": {"bare": ["canted", "stock", "grip"], "muzzle": Vector3(0.000, 0.053, -0.716), "optic": Vector3(0.000, 0.075, -0.175), "side": Vector3(0.019, 0.045, -0.400)},  # 1.010 long
	&"rfb": {"bare": ["canted", "barrel", "stock", "grip"], "optic": Vector3(0.000, 0.101, -0.110), "optic_scale": 1.1, "replaces": ["rear_base", "rear_ring", "front_base", "front_ear-1", "front_ear1", "front_post"], "muzzle": Vector3(0.000, 0.054, -0.541), "underbarrel": Vector3(0.000, 0.029, -0.400), "side": Vector3(0.025, 0.054, -0.400), "magazine": Vector3(0.000, -0.106, 0.145), "mag": "magazine", "mag_size": Vector2(0.027, 0.083)},  # 0.850 long
	&"m590a1": {"bare": ["canted", "stock", "grip"], "muzzle": Vector3(0.000, 0.047, -0.718), "optic": Vector3(0.000, 0.063, -0.060), "side": Vector3(0.015, 0.030, -0.585)},  # 1.030 long
	&"m17": {"bare": ["barrel", "grip"], "muzzle": Vector3(0.000, 0.040, -0.137), "optic": Vector3(0.000, 0.060, 0.000), "optic_scale": 0.65, "underbarrel": Vector3(0.000, 0.010, -0.100), "magazine": Vector3(0.000, -0.092, 0.033), "mag": "magazine", "mag_size": Vector2(0.036, 0.048)},  # 0.203 long
	&"vss": {"bare": ["canted", "barrel", "stock", "grip"], "optic": Vector3(0.000, 0.074, -0.120), "side": Vector3(0.019, 0.054, -0.300), "magazine": Vector3(0.000, -0.070, -0.120), "mag": "magazine", "mag_size": Vector2(0.029, 0.076)},  # 0.890 long, integral suppressor
	&"saiga12k": {"bare": ["canted", "barrel", "stock", "grip"], "muzzle": Vector3(0.000, 0.047, -0.572), "optic": Vector3(0.000, 0.093, -0.110), "underbarrel": Vector3(0.000, 0.006, -0.370), "side": Vector3(0.024, 0.045, -0.400), "magazine": Vector3(0.000, -0.150, -0.188), "mag": "magazine", "mag_size": Vector2(0.036, 0.090)},  # 0.850 long
	&"g28": {"bare": ["canted", "barrel", "stock", "grip"], "optic": Vector3(0.000, 0.112, -0.080), "replaces": ["rear_base", "rear_ring", "front_base", "front_ear-1", "front_ear1", "front_post"], "muzzle": Vector3(0.000, 0.073, -0.705), "underbarrel": Vector3(0.000, 0.039, -0.350), "side": Vector3(0.031, 0.073, -0.450), "magazine": Vector3(0.000, -0.114, -0.135), "mag": "magazine", "magazine_tilt": 11.0, "mag_size": Vector2(0.040, 0.093)},  # 1.080 long
	&"sniper_ph": {"bare": ["canted", "barrel", "stock", "grip"], "optic": Vector3(0.0, 0.088, -0.102), "optic_scale": 1.2, "replaces": ["scope", "scope_lens", "scope_reticle", "scope_eyecup", "scope_eyecup_lip"], "muzzle": Vector3(0.0, 0.078, -0.804), "underbarrel": Vector3(0.0, 0.042, -0.285), "side": Vector3(0.013, 0.078, -0.490)},
	&"grenade_launcher": {"optic": Vector3(0.0, 0.1865, -0.100), "optic_scale": 1.7, "replaces": ["front_tower", "front_post", "front_bead"], "side": Vector3(0.052, 0.100, -0.410)},
	&"plasma_rifle": {"optic": Vector3(0.0, 0.2657, -0.380), "optic_scale": 1.8, "underbarrel": Vector3(0.0, 0.025, -0.47), "side": Vector3(0.066, 0.155, -0.45)},
	&"energy_rifle": {"optic": Vector3(0.002, 0.0915, -0.135), "optic_scale": 1.25, "scope_scale": 1.0, "replaces": ["own_scope"], "underbarrel": Vector3(0.0, 0.039, -0.45), "side": Vector3(0.012, 0.06, -0.45)},
	&"rocket_launcher": {"warhead": Vector3(0.0, 0.086, -0.406)},
	&"vector45": {"bare": ["canted", "barrel", "stock", "grip"], "optic": Vector3(0.000, 0.068, -0.033), "muzzle": Vector3(0.000, 0.018, -0.374), "underbarrel": Vector3(0.000, -0.007, -0.200), "side": Vector3(0.019, 0.018, -0.213), "magazine": Vector3(0.000, -0.197, -0.094), "mag": "magazine", "mag_size": Vector2(0.0312, 0.0353), "replaces": ["rear_base", "rear_ring", "front_post"]},  # 0.620 long
	&"p90": {"bare": ["canted", "magazine"], "optic": Vector3(0.000, 0.064, 0.080), "muzzle": Vector3(0.000, 0.027, -0.195), "side": Vector3(0.013, 0.027, -0.065), "replaces": ["rear_base", "rear_ring", "front_post"]},  # 0.500 long
	&"vityaz": {"bare": ["canted", "barrel", "stock", "grip"], "optic": Vector3(0.000, 0.088, -0.022), "muzzle": Vector3(0.000, 0.046, -0.407), "underbarrel": Vector3(0.000, 0.017, -0.211), "side": Vector3(0.017, 0.046, -0.225), "magazine": Vector3(0.000, -0.165, -0.173), "mag": "magazine", "magazine_tilt": 18.0, "mag_size": Vector2(0.034, 0.047)},  # 0.700 long
	&"apc9k": {"bare": ["canted", "stock"], "optic": Vector3(0.000, 0.123, 0.011), "muzzle": Vector3(0.000, 0.080, -0.303), "underbarrel": Vector3(0.000, 0.010, -0.143), "side": Vector3(0.013, 0.080, -0.155), "magazine": Vector3(0.000, -0.116, -0.124), "mag": "magazine", "mag_size": Vector2(0.0156, 0.0352), "replaces": ["rear_base", "rear_ring", "front_post"]},  # 0.570 long
	&"m27": {"bare": ["canted", "barrel", "stock", "grip"], "muzzle": Vector3(0.002, 0.069, -0.594), "optic": Vector3(0.002, 0.105, -0.060), "underbarrel": Vector3(0.002, 0.032, -0.354), "side": Vector3(0.023, 0.069, -0.318), "magazine": Vector3(0.002, -0.120, -0.139), "mag": "magazine", "magazine_tilt": 10.0, "mag_size": Vector2(0.021, 0.052), "replaces": ["rear_base", "rear_ring", "front_post"]},  # 0.920 long
	&"mp7a2": {"bare": ["canted", "barrel", "stock", "grip"], "optic": Vector3(0.000, 0.101, -0.017), "muzzle": Vector3(0.000, 0.052, -0.245), "underbarrel": Vector3(0.000, 0.025, -0.129), "side": Vector3(0.024, 0.052, -0.137), "magazine": Vector3(0.000, -0.151, -0.006), "mag": "magazine", "mag_size": Vector2(0.0236, 0.0494), "replaces": ["rear_base", "rear_ring", "front_post"]},  # 0.415 long
	&"five_seven": {"bare": ["grip", "barrel"], "optic": Vector3(0.000, 0.054, -0.048), "muzzle": Vector3(0.000, 0.040, -0.162), "underbarrel": Vector3(0.000, 0.012, -0.104), "magazine": Vector3(0.000, -0.081, 0.011), "mag": "magazine", "mag_size": Vector2(0.0383, 0.0600), "optic_scale": 0.65},  # 0.208 long
	&"mk23": {"bare": ["grip", "barrel"], "optic": Vector3(0.000, 0.058, -0.060), "muzzle": Vector3(0.000, 0.046, -0.195), "underbarrel": Vector3(0.000, 0.017, -0.126), "magazine": Vector3(0.000, -0.083, 0.015), "mag": "magazine", "mag_size": Vector2(0.0305, 0.0517), "optic_scale": 0.65},  # 0.246 long
	&"desert_eagle": {"bare": ["grip", "barrel"], "optic": Vector3(0.000, 0.076, -0.058), "muzzle": Vector3(0.000, 0.053, -0.208), "magazine": Vector3(0.000, -0.074, 0.000), "mag": "magazine", "mag_size": Vector2(0.0256, 0.0548), "optic_scale": 0.65},  # 0.273 long
	&"rhino60": {"bare": ["grip"], "optic": Vector3(0.000, 0.068, -0.075), "underbarrel": Vector3(0.000, 0.021, -0.143), "optic_scale": 0.65},  # 0.255 long
	&"scar_h": {"bare": ["canted", "barrel", "stock", "grip"], "optic": Vector3(0.000, 0.117, -0.142), "muzzle": Vector3(0.000, 0.065, -0.670), "underbarrel": Vector3(0.000, 0.053, -0.401), "side": Vector3(0.012, 0.065, -0.420), "magazine": Vector3(0.000, -0.111, -0.127), "mag": "magazine", "mag_size": Vector2(0.0331, 0.0600)},  # 0.960 long
	&"m7": {"bare": ["canted", "barrel", "stock", "grip"], "optic": Vector3(0.000, 0.106, -0.061), "muzzle": Vector3(0.000, 0.062, -0.539), "underbarrel": Vector3(0.000, 0.041, -0.296), "side": Vector3(0.021, 0.062, -0.313), "magazine": Vector3(0.000, -0.099, -0.108), "mag": "magazine", "mag_size": Vector2(0.0278, 0.0600)},  # 0.870 long
	&"mcx_rattler": {"bare": ["canted", "barrel", "stock", "grip"], "optic": Vector3(0.000, 0.102, 0.014), "muzzle": Vector3(0.000, 0.062, -0.327), "underbarrel": Vector3(0.000, 0.038, -0.154), "side": Vector3(0.018, 0.062, -0.166), "magazine": Vector3(0.000, -0.116, -0.121), "mag": "magazine", "magazine_tilt": 7.0, "mag_size": Vector2(0.023, 0.061)},  # 0.620 long
	&"mk14_ebr": {"bare": ["canted", "barrel", "stock", "grip"], "optic": Vector3(0.000, 0.110, -0.252), "muzzle": Vector3(0.000, 0.067, -0.774), "underbarrel": Vector3(0.000, 0.037, -0.508), "side": Vector3(0.010, 0.067, -0.527), "magazine": Vector3(0.000, -0.083, -0.151), "mag": "magazine", "magazine_tilt": 8.0, "mag_size": Vector2(0.026, 0.074), "replaces": ["rear_base", "rear_ring", "front_post"]},  # 0.950 long
	&"sr25": {"bare": ["canted", "barrel", "stock", "grip"], "optic": Vector3(0.000, 0.105, -0.119), "muzzle": Vector3(0.000, 0.071, -0.647), "underbarrel": Vector3(0.000, 0.046, -0.378), "side": Vector3(0.025, 0.071, -0.397), "magazine": Vector3(0.000, -0.088, -0.112), "mag": "magazine", "mag_size": Vector2(0.0265, 0.0600)},  # 0.960 long
	&"mpx": {"bare": ["canted", "barrel", "stock", "grip"], "optic": Vector3(0.000, 0.094, 0.044), "muzzle": Vector3(0.000, 0.042, -0.319), "underbarrel": Vector3(0.000, 0.019, -0.134), "side": Vector3(0.024, 0.042, -0.147), "magazine": Vector3(-0.000, -0.161, -0.115), "mag": "magazine", "magazine_tilt": 22.0, "mag_size": Vector2(0.021, 0.039)},  # 0.660 long
	&"bren2": {"bare": ["canted", "barrel", "stock", "grip"], "optic": Vector3(0.000, 0.110, -0.093), "muzzle": Vector3(0.000, 0.063, -0.583), "underbarrel": Vector3(0.000, 0.038, -0.334), "side": Vector3(0.020, 0.063, -0.352), "magazine": Vector3(0.000, -0.115, -0.173), "mag": "magazine", "magazine_tilt": 32.0, "mag_size": Vector2(0.025, 0.074)},  # 0.890 long
	&"famas_g2": {"bare": ["canted", "grip"], "optic": Vector3(0.000, 0.138, 0.010), "muzzle": Vector3(0.000, 0.041, -0.407), "underbarrel": Vector3(0.000, 0.008, -0.195), "side": Vector3(0.026, 0.041, -0.210), "magazine": Vector3(-0.000, -0.163, 0.122), "mag": "magazine", "magazine_tilt": 20.0, "mag_size": Vector2(0.025, 0.069)},  # 0.757 long
	&"glock18c": {"bare": ["grip", "barrel"], "optic": Vector3(0.000, 0.057, -0.017), "muzzle": Vector3(0.000, 0.040, -0.139), "underbarrel": Vector3(0.000, 0.015, -0.077), "magazine": Vector3(0.000, -0.093, 0.053), "mag": "magazine", "mag_size": Vector2(0.0330, 0.0593), "optic_scale": 0.65},  # 0.221 long
	&"m2010": {"bare": ["canted", "stock"], "optic": Vector3(0.000, 0.074, -0.180), "muzzle": Vector3(0.000, 0.048, -0.823), "underbarrel": Vector3(0.000, 0.014, -0.495), "side": Vector3(0.029, 0.048, -0.519), "magazine": Vector3(0.000, -0.082, -0.103), "mag": "magazine", "mag_size": Vector2(0.0320, 0.0600)},  # 1.168 long
	&"carl_gustaf": {"warhead": Vector3(0.000, 0.085, -0.430), "optic": Vector3(0.000, 0.138, 0.096)},  # 0.957 long
	&"m26_mass": {"bare": ["canted", "stock", "grip"], "optic": Vector3(0.000, 0.083, -0.005), "muzzle": Vector3(0.000, 0.052, -0.356), "side": Vector3(0.015, 0.052, -0.190), "magazine": Vector3(0.000, -0.112, -0.095), "mag": "magazine", "mag_size": Vector2(0.0360, 0.0600)},  # 0.638 long
	&"ksg": {"bare": ["canted", "grip"], "optic": Vector3(0.000, 0.090, -0.011), "underbarrel": Vector3(0.000, -0.071, -0.190), "side": Vector3(0.013, 0.052, -0.203)},  # 0.662 long
}

## The built-in optic nodes of [param model_path]'s gun that a fitted optic replaces (`replaces` in its row); empty for a gun without.
static func replaced_by_optic(model_path: String) -> Array:
	return (SOCKETS.get(model_key(model_path), {}) as Dictionary).get("replaces", [])


## The scale of a gun's optic part (`optic_scale` in its row, 1 when absent): a small gun gets a smaller sight than a rifle.
## [param scoped] is a long scope, which takes the row's `scope_scale` when it has one.
static func optic_scale(model_path: String, scoped: bool = false) -> float:
	var row: Dictionary = SOCKETS.get(model_key(model_path), {})
	var size := float(row.get("optic_scale", 1.0))
	return float(row.get("scope_scale", size)) if scoped else size


## The scale of a gun's side part (`side_scale` in its row): absent, a gun small enough to shrink its optic shrinks its laser
## alike, and a long gun, whose optic is only enlarged to read, keeps the laser at its own size.
static func side_scale(model_path: String) -> float:
	var row: Dictionary = SOCKETS.get(model_key(model_path), {})
	return float(row.get("side_scale", minf(1.0, optic_scale(model_path))))


## The extended magazine part as modelled, width (X) and depth (Z); a row's `mag_size` is its gun's own magazine.
const MAG_PART := Vector2(0.030, 0.034)


## The scale that makes the extended magazine part as wide and deep as the gun's magazine, so it reads as one piece with it.
static func magazine_scale(model_path: String) -> Vector3:
	var row: Dictionary = SOCKETS.get(model_key(model_path), {})
	var size: Vector2 = row.get("mag_size", MAG_PART)
	return Vector3(size.x / MAG_PART.x, 1.0, size.y / MAG_PART.y)


## The tip of a launcher's loaded missile: the Rocketjump goes there.
const MOUNT_WARHEAD := &"warhead"
const MOUNTS: Array[StringName] = [&"optic", &"canted", &"muzzle", &"barrel", &"underbarrel", &"side", &"magazine", &"stock", &"grip", &"ammo", MOUNT_WARHEAD]


## The model name a model path or a model's scene file names: `res://…/carbine.glb` -> `carbine`.
static func model_key(path: String) -> StringName:
	return StringName(path.get_file().get_basename())


## The mounts [param model_path]'s gun has, in [constant MOUNTS] order; empty for a model with none.
static func mounts_of(model_path: String) -> Array[StringName]:
	var row: Dictionary = SOCKETS.get(model_key(model_path), {})
	var out: Array[StringName] = []
	for mount in MOUNTS:
		if row.has(String(mount)) or (row.get("bare", []) as Array).has(String(mount)):
			out.append(mount)
	return out


## Adds the `socket_<mount>` nodes [param weapon] lacks, from its scene file's row; a model that ships its own sockets keeps them.
static func ensure(weapon: Node3D) -> void:
	if weapon == null:
		return
	var row: Dictionary = SOCKETS.get(model_key(weapon.scene_file_path), {})
	for mount in MOUNTS:
		if not row.has(String(mount)):
			continue
		var name := String(AwAttachmentArt.socket_name(mount))
		if weapon.find_child(name, true, false) != null:
			continue
		var socket := Node3D.new()
		socket.name = name
		var at := Transform3D(Basis.IDENTITY, row[String(mount)])
		if mount == GSWeaponAttachment.MOUNT_MAGAZINE:
			at.basis = Basis(Vector3.RIGHT, deg_to_rad(float(row.get("magazine_tilt", 0.0))))
		var parent: Node3D = weapon
		if mount == GSWeaponAttachment.MOUNT_MAGAZINE:
			# On the magazine itself, so a reload hides and carries the extension with it.
			var mag_name := str(row.get("mag", ""))
			var mag: Node3D = null
			if mag_name != "":
				mag = weapon.find_child(mag_name, true, false) as Node3D
			if mag != null:
				parent = mag
				at = _to_weapon(mag, weapon).affine_inverse() * at
		parent.add_child(socket)
		socket.transform = at


static func _to_weapon(node: Node3D, weapon: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var up: Node = node
	while up != null and up != weapon:
		if up is Node3D:
			xf = (up as Node3D).transform * xf
		up = up.get_parent()
	return xf
