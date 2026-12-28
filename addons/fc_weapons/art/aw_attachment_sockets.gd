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
	&"smg": {"bare": ["canted"], "muzzle": Vector3(0.0, 0.0695, -0.3804), "optic": Vector3(0.0, 0.1045, -0.078), "optic_scale": 1.2, "underbarrel": Vector3(0.0, 0.047, -0.255), "side": Vector3(0.022, 0.07, -0.23), "magazine": Vector3(0.0, -0.126, -0.190), "mag": "magazine", "mag_size": Vector2(0.0264, 0.032), "magazine_tilt": 29.0, "replaces": ["rear_base", "rear_ring", "front_post", "front_bead"], "barrel": Vector3(0.000, 0.0695, -0.335), "barrel_fit": Vector3(0.0085, 0.033, 0.049), "grip": Vector3(0.000, -0.046, 0.012), "grip_tilt": -28.0, "grip_size": Vector2(0.0269, 0.0490), "stock": Vector3(0.000, 0.069, 0.030), "stock_size": Vector2(0.048, 0.080)},  # 0.680 long
	&"mp5a5": {"bare": ["canted"], "muzzle": Vector3(0.0, 0.0695, -0.3804), "optic": Vector3(0.0, 0.1045, -0.078), "optic_scale": 1.2, "underbarrel": Vector3(0.0, 0.047, -0.255), "side": Vector3(0.022, 0.07, -0.23), "magazine": Vector3(0.0, -0.126, -0.190), "mag": "magazine", "mag_size": Vector2(0.0264, 0.032), "magazine_tilt": 29.0, "replaces": ["rear_base", "rear_ring", "front_post", "front_bead"], "barrel": Vector3(0.000, 0.0695, -0.335), "barrel_fit": Vector3(0.0085, 0.033, 0.049), "grip": Vector3(0.000, -0.046, 0.012), "grip_tilt": -28.0, "grip_size": Vector2(0.0269, 0.0490), "stock": Vector3(0.000, 0.069, 0.030), "stock_size": Vector2(0.048, 0.080)},  # 0.680 long
	&"carbine": {"bare": ["canted"], "muzzle": Vector3(-0.001, 0.051, -0.477), "optic": Vector3(-0.001, 0.086, -0.036), "optic_scale": 1.1, "replaces": ["rear_base", "rear_ring"], "underbarrel": Vector3(-0.001, 0.022, -0.280), "side": Vector3(0.028, 0.051, -0.249), "magazine": Vector3(-0.001, -0.093, -0.123), "mag": "magazine", "mag_size": Vector2(0.025, 0.065), "barrel": Vector3(-0.001, 0.0510, -0.362), "barrel_fit": Vector3(0.0102, 0.065, 0.119), "grip": Vector3(-0.001, -0.046, 0.010), "grip_tilt": -31.0, "grip_size": Vector2(0.0280, 0.0463), "stock": Vector3(-0.001, 0.040, 0.052), "stock_size": Vector2(0.038, 0.049)},  # 0.760 long
	&"rifle": {"bare": ["canted"], "muzzle": Vector3(0.0, 0.029, -0.573), "optic": Vector3(0.0, 0.058, -0.077), "optic_scale": 1.4, "underbarrel": Vector3(0.0, 0.003, -0.330), "side": Vector3(0.017, 0.029, -0.316), "magazine": Vector3(0.0, -0.151, -0.210), "mag": "magazine", "mag_size": Vector2(0.029, 0.065), "magazine_tilt": 48.0, "barrel": Vector3(0.000, 0.0290, -0.363), "barrel_fit": Vector3(0.0085, 0.165, 0.214), "grip": Vector3(-0.000, -0.054, 0.037), "grip_tilt": -22.0, "grip_size": Vector2(0.0300, 0.0469), "stock": Vector3(-0.000, 0.012, 0.079), "stock_size": Vector2(0.036, 0.029)},
	&"bullpup": {"bare": ["canted", "stock", "grip"], "muzzle": Vector3(0.0075, 0.0745, -0.403), "optic": Vector3(0.010, 0.134, -0.050), "optic_scale": 1.4, "replaces": ["front_bead"], "magazine": Vector3(0.012, -0.070, 0.117), "mag": "magazine", "mag_size": Vector2(0.036, 0.066), "magazine_tilt": -10.0, "mag_loop": 0.016, "underbarrel": Vector3(0.0, 0.049, -0.286), "side": Vector3(0.034, 0.078, -0.226), "barrel": Vector3(0.007, 0.0745, -0.238), "barrel_fit": Vector3(0.0113, 0.110, 0.169)},
	&"battle_rifle": {"bare": ["canted"], "muzzle": Vector3(0.000, 0.062, -0.672), "optic": Vector3(0.000, 0.095, -0.078), "optic_scale": 1.35, "underbarrel": Vector3(0.000, 0.035, -0.406), "side": Vector3(0.024, 0.062, -0.365), "magazine": Vector3(0.000, -0.122, -0.167), "mag": "magazine", "mag_size": Vector2(0.028, 0.075), "magazine_tilt": 11.0, "barrel": Vector3(0.000, 0.0620, -0.527), "barrel_fit": Vector3(0.0083, 0.095, 0.149), "grip": Vector3(-0.000, -0.038, 0.001), "grip_tilt": -24.0, "grip_size": Vector2(0.0324, 0.0548), "stock": Vector3(-0.000, 0.053, 0.093), "stock_size": Vector2(0.042, 0.079)},  # 1.025 long
	&"burst_rifle": {"bare": ["canted"], "muzzle": Vector3(-0.000, 0.015, -0.579), "optic": Vector3(-0.000, 0.045, -0.062), "optic_scale": 1.5, "underbarrel": Vector3(-0.000, 0.004, -0.341), "side": Vector3(0.017, 0.015, -0.304), "magazine": Vector3(-0.000, -0.104, -0.070), "mag": "magazine", "mag_size": Vector2(0.026, 0.068), "magazine_tilt": 7.0, "barrel": Vector3(-0.000, 0.0150, -0.399), "barrel_fit": Vector3(0.0088, 0.130, 0.184), "grip": Vector3(-0.000, -0.050, 0.048), "grip_tilt": -18.0, "grip_size": Vector2(0.0277, 0.0565), "stock": Vector3(0.000, 0.013, 0.090), "stock_size": Vector2(0.034, 0.063)},  # 0.916 long
	&"pump_shotgun": {"muzzle": Vector3(0.0, 0.057, -0.648), "optic": Vector3(0.0, 0.070, -0.08), "optic_scale": 1.5, "side": Vector3(0.023, 0.025, -0.37), "replaces": ["rear_base", "rear_ring", "front_post", "front_bead"], "grip": Vector3(0.000, -0.050, 0.082), "grip_tilt": -23.0, "grip_size": Vector2(0.0306, 0.0402), "stock": Vector3(0.000, 0.021, 0.102), "stock_size": Vector2(0.035, 0.041)},
	&"drum_shotgun": {"bare": ["stock"], "muzzle": Vector3(0.0, 0.040, -0.676), "optic": Vector3(0.0, 0.111, -0.004), "optic_scale": 1.3, "underbarrel": Vector3(0.0, -0.015, -0.41), "side": Vector3(0.025, 0.040, -0.300), "grip": Vector3(-0.000, -0.054, 0.031), "grip_tilt": -31.0, "grip_size": Vector2(0.0258, 0.0540)},
	&"marksman": {"bare": ["canted", "stock", "grip"], "optic": Vector3(0.0, 0.064, -0.168), "optic_scale": 1.4, "scope_scale": 1.15, "replaces": ["own_scope"], "magazine": Vector3(0.0, -0.037, -0.189), "mag": "magazine", "mag_size": Vector2(0.025, 0.082), "muzzle": Vector3(0.0, 0.0415, -0.840), "underbarrel": Vector3(0.0, 0.004, -0.50), "side": Vector3(0.022, 0.04, -0.45), "barrel": Vector3(0.000, 0.0415, -0.420), "barrel_fit": Vector3(0.0118, 0.400, 0.424)},
	&"lmg": {"bare": ["canted", "stock"], "muzzle": Vector3(0.000, 0.100, -0.769), "optic": Vector3(0.000, 0.148, -0.03), "optic_scale": 1.4, "underbarrel": Vector3(0.000, 0.035, -0.38), "side": Vector3(0.025, 0.100, -0.400), "barrel": Vector3(0.000, 0.1000, -0.429), "barrel_fit": Vector3(0.0095, 0.295, 0.344), "grip": Vector3(0.000, -0.038, 0.002), "grip_tilt": -10.0, "grip_size": Vector2(0.0294, 0.0471)},
	&"m249": {"bare": ["canted"], "muzzle": Vector3(0.000, 0.091, -0.595), "optic": Vector3(0.000, 0.159, -0.078), "optic_scale": 1.4, "underbarrel": Vector3(0.000, 0.007, -0.363), "side": Vector3(0.026, 0.091, -0.328), "magazine": Vector3(-0.007, -0.109, -0.162), "mag": "magazine", "mag_size": Vector2(0.090, 0.070), "barrel": Vector3(0.000, 0.0910, -0.530), "barrel_fit": Vector3(0.0109, 0.035, 0.069), "grip": Vector3(0.000, -0.038, -0.018), "grip_tilt": -26.0, "grip_size": Vector2(0.0296, 0.0535), "stock": Vector3(0.001, 0.079, 0.084), "stock_size": Vector2(0.033, 0.062)},  # 0.891 long
	&"m250": {"bare": ["canted", "barrel"], "muzzle": Vector3(0.000, 0.104, -0.836), "optic": Vector3(0.000, 0.153, -0.198), "optic_scale": 1.4, "underbarrel": Vector3(0.000, 0.065, -0.550), "side": Vector3(0.010, 0.104, -0.506), "magazine": Vector3(-0.001, -0.081, -0.215), "mag": "magazine", "mag_size": Vector2(0.110, 0.110), "grip": Vector3(-0.000, -0.042, 0.023), "grip_tilt": -16.0, "grip_size": Vector2(0.0301, 0.0468), "stock": Vector3(-0.002, 0.112, 0.064), "stock_size": Vector2(0.030, 0.045)},  # 1.100 long
	&"negev_ng7": {"bare": ["canted"], "muzzle": Vector3(0.000, 0.082, -0.714), "optic": Vector3(0.000, 0.102, -0.076), "optic_scale": 1.4, "underbarrel": Vector3(0.000, -0.005, -0.360), "side": Vector3(0.040, 0.082, -0.360), "magazine": Vector3(0.008, -0.146, -0.159), "mag": "magazine", "mag_size": Vector2(0.150, 0.100), "barrel": Vector3(0.000, 0.0820, -0.444), "barrel_fit": Vector3(0.0087, 0.205, 0.274), "grip": Vector3(-0.000, -0.054, 0.009), "grip_tilt": -24.0, "grip_size": Vector2(0.0349, 0.0480), "stock": Vector3(-0.000, 0.068, 0.094), "stock_size": Vector2(0.065, 0.064)},  # 1.100 long
	&"pkp": {"bare": ["canted"], "muzzle": Vector3(0.000, 0.053, -0.821), "optic": Vector3(0.000, 0.104, -0.148), "optic_scale": 1.4, "side": Vector3(0.016, 0.053, -0.473), "magazine": Vector3(-0.002, -0.141, -0.203), "mag": "magazine", "mag_size": Vector2(0.245, 0.092)},  # 1.160 long
	&"m4a1": {"bare": ["canted"], "optic": Vector3(0.000, 0.096, -0.070), "optic_scale": 1.1, "replaces": ["iron_rear"], "muzzle": Vector3(0.000, 0.062, -0.541), "underbarrel": Vector3(0.000, 0.032, -0.280), "side": Vector3(0.029, 0.062, -0.280), "magazine": Vector3(0.000, -0.120, -0.125), "mag": "magazine", "magazine_tilt": 7.0, "mag_size": Vector2(0.022, 0.062), "barrel": Vector3(0.000, 0.0620, -0.341), "barrel_fit": Vector3(0.0091, 0.150, 0.204), "grip": Vector3(0.000, -0.050, 0.037), "grip_tilt": -34.0, "grip_size": Vector2(0.0272, 0.0435), "stock": Vector3(-0.000, 0.060, 0.046), "stock_size": Vector2(0.035, 0.042)},  # 0.840 long
	&"ak12": {"bare": ["canted"], "optic": Vector3(0.000, 0.111, -0.050), "optic_scale": 1.2, "muzzle": Vector3(0.000, 0.061, -0.644), "underbarrel": Vector3(0.000, 0.029, -0.300), "side": Vector3(0.021, 0.061, -0.300), "magazine": Vector3(-0.000, -0.146, -0.206), "mag": "magazine", "magazine_tilt": 27.0, "mag_size": Vector2(0.036, 0.055), "barrel": Vector3(0.000, 0.0610, -0.379), "barrel_fit": Vector3(0.0080, 0.180, 0.269), "grip": Vector3(-0.000, -0.054, 0.023), "grip_tilt": -16.0, "grip_size": Vector2(0.0329, 0.0546), "stock": Vector3(0.001, 0.036, 0.060), "stock_size": Vector2(0.028, 0.030)},  # 0.940 long
	&"hk416a5": {"bare": ["canted"], "optic": Vector3(0.000, 0.103, -0.060), "optic_scale": 1.1, "replaces": ["iron_rear"], "muzzle": Vector3(0.000, 0.067, -0.569), "underbarrel": Vector3(0.000, 0.031, -0.280), "side": Vector3(0.029, 0.067, -0.280), "magazine": Vector3(-0.000, -0.117, -0.129), "mag": "magazine", "magazine_tilt": 10.0, "mag_size": Vector2(0.021, 0.061), "barrel": Vector3(0.000, 0.0670, -0.404), "barrel_fit": Vector3(0.0077, 0.100, 0.169), "grip": Vector3(-0.000, -0.054, 0.035), "grip_tilt": -21.0, "grip_size": Vector2(0.0287, 0.0529), "stock": Vector3(-0.000, 0.067, 0.060), "stock_size": Vector2(0.033, 0.033)},  # 0.900 long
	&"mrad": {"bare": ["canted"], "muzzle": Vector3(0.000, 0.0354, -0.939), "optic": Vector3(0.000, 0.085, -0.160), "optic_scale": 1.4, "replaces": ["rear_base", "rear_ring", "front_base", "front_ear-1", "front_ear1", "front_post"], "underbarrel": Vector3(0.000, 0.019, -0.500), "side": Vector3(0.023, 0.042, -0.520), "magazine": Vector3(0.000, -0.073, -0.149), "mag": "magazine", "mag_size": Vector2(0.024, 0.106), "barrel": Vector3(0.000, 0.0354, -0.634), "barrel_fit": Vector3(0.0121, 0.240, 0.309), "stock": Vector3(0.004, 0.027, 0.102), "stock_size": Vector2(0.057, 0.057)},  # 1.260 long
	&"axmc": {"bare": ["canted", "stock"], "muzzle": Vector3(-0.002, 0.040, -0.885), "optic": Vector3(-0.002, 0.068, -0.172), "optic_scale": 1.4, "replaces": ["rear_base", "rear_ring", "front_base", "front_ear-1", "front_ear1", "front_post"], "underbarrel": Vector3(-0.002, 0.029, -0.565), "side": Vector3(0.008, 0.040, -0.516), "magazine": Vector3(0.005, -0.064, -0.163), "mag": "magazine", "mag_size": Vector2(0.030, 0.098), "barrel": Vector3(-0.002, 0.0400, -0.485), "barrel_fit": Vector3(0.0116, 0.345, 0.404)},  # 1.230 long
	&"dvl10": {"bare": ["canted", "barrel"], "muzzle": Vector3(0.000, 0.055, -0.788), "optic": Vector3(0.000, 0.086, -0.140), "optic_scale": 1.3, "replaces": ["rear_base", "rear_ring", "front_base", "front_ear-1", "front_ear1", "front_post"], "underbarrel": Vector3(0.000, 0.031, -0.502), "side": Vector3(0.019, 0.055, -0.458), "magazine": Vector3(0.000, -0.024, -0.146), "mag": "magazine", "stock": Vector3(0.004, 0.023, 0.052), "stock_size": Vector2(0.043, 0.027)},
	&"mgl_m32": {"optic": Vector3(0.000, 0.114, -0.150), "replaces": ["rear_base", "rear_ring", "front_base", "front_ear-1", "front_ear1", "front_post"]},
	&"m107a1": {"bare": ["canted", "stock"], "muzzle": Vector3(0.000, 0.056, -1.105), "optic": Vector3(0.000, 0.103, -0.180), "optic_scale": 1.4, "replaces": ["rear_notch-1", "rear_notch1", "front_bead"], "underbarrel": Vector3(0.000, 0.006, -0.480), "side": Vector3(0.031, 0.070, -0.480), "magazine": Vector3(0.000, -0.101, -0.161), "mag": "magazine", "magazine_tilt": 6.0, "mag_size": Vector2(0.033, 0.128)},  # 1.450 long
	&"aug_a3": {"bare": ["canted", "stock"], "optic": Vector3(0.000, 0.097, -0.080), "optic_scale": 1.1, "replaces": ["rear_base", "rear_ring", "front_base", "front_ear-1", "front_ear1", "front_post"], "muzzle": Vector3(0.000, 0.057, -0.397), "underbarrel": Vector3(0.000, 0.011, -0.280), "side": Vector3(0.027, 0.057, -0.180), "magazine": Vector3(-0.000, -0.134, 0.135), "mag": "magazine", "magazine_tilt": 20.0, "mag_size": Vector2(0.030, 0.076), "barrel": Vector3(0.000, 0.0570, -0.187), "barrel_fit": Vector3(0.0095, 0.125, 0.214), "grip": Vector3(-0.000, -0.038, 0.028), "grip_tilt": -26.0, "grip_size": Vector2(0.0301, 0.0490)},  # 0.790 long
	&"m1014": {"bare": ["canted"], "muzzle": Vector3(0.000, 0.053, -0.716), "optic": Vector3(0.000, 0.075, -0.175), "side": Vector3(0.019, 0.045, -0.400), "grip": Vector3(0.000, -0.054, 0.003), "grip_tilt": -21.0, "grip_size": Vector2(0.0259, 0.0485), "stock": Vector3(0.000, 0.017, 0.014), "stock_size": Vector2(0.038, 0.034)},  # 1.010 long
	&"rfb": {"bare": ["canted", "stock"], "optic": Vector3(0.000, 0.101, -0.110), "optic_scale": 1.1, "replaces": ["rear_base", "rear_ring", "front_base", "front_ear-1", "front_ear1", "front_post"], "muzzle": Vector3(0.000, 0.054, -0.541), "underbarrel": Vector3(0.000, 0.029, -0.400), "side": Vector3(0.025, 0.054, -0.400), "magazine": Vector3(0.000, -0.106, 0.145), "mag": "magazine", "mag_size": Vector2(0.027, 0.083), "barrel": Vector3(0.000, 0.0540, -0.456), "barrel_fit": Vector3(0.0094, 0.035, 0.089), "grip": Vector3(-0.000, -0.046, 0.021), "grip_tilt": -21.0, "grip_size": Vector2(0.0294, 0.0481)},  # 0.850 long
	&"m590a1": {"bare": ["canted", "grip"], "muzzle": Vector3(0.000, 0.047, -0.718), "optic": Vector3(0.000, 0.063, -0.060), "side": Vector3(0.015, 0.030, -0.585), "stock": Vector3(0.000, -0.010, 0.083), "stock_size": Vector2(0.031, 0.073)},  # 1.030 long
	&"m17": {"bare": ["barrel"], "muzzle": Vector3(0.000, 0.040, -0.137), "optic": Vector3(0.000, 0.060, 0.000), "optic_scale": 0.65, "underbarrel": Vector3(0.000, 0.010, -0.100), "magazine": Vector3(0.000, -0.092, 0.033), "mag": "magazine", "mag_size": Vector2(0.036, 0.048), "grip": Vector3(-0.000, -0.054, 0.032), "grip_tilt": -14.0, "grip_size": Vector2(0.0269, 0.0546)},  # 0.203 long
	&"vss": {"bare": ["canted", "barrel"], "optic": Vector3(0.000, 0.074, -0.120), "side": Vector3(0.019, 0.054, -0.300), "magazine": Vector3(0.000, -0.070, -0.120), "mag": "magazine", "mag_size": Vector2(0.029, 0.076), "grip": Vector3(0.001, -0.042, 0.026), "grip_tilt": -13.0, "grip_size": Vector2(0.0252, 0.0530), "stock": Vector3(0.000, -0.024, 0.058), "stock_size": Vector2(0.026, 0.128)},  # 0.890 long, integral suppressor
	&"saiga12k": {"bare": ["canted", "barrel"], "muzzle": Vector3(0.000, 0.047, -0.572), "optic": Vector3(0.000, 0.093, -0.110), "underbarrel": Vector3(0.000, 0.006, -0.370), "side": Vector3(0.024, 0.045, -0.400), "magazine": Vector3(0.000, -0.150, -0.188), "mag": "magazine", "mag_size": Vector2(0.036, 0.090), "grip": Vector3(-0.000, -0.050, 0.015), "grip_tilt": -25.0, "grip_size": Vector2(0.0321, 0.0547), "stock": Vector3(-0.000, 0.021, 0.078), "stock_size": Vector2(0.025, 0.070)},  # 0.850 long
	&"g28": {"bare": ["canted"], "optic": Vector3(0.000, 0.112, -0.080), "replaces": ["rear_base", "rear_ring", "front_base", "front_ear-1", "front_ear1", "front_post"], "muzzle": Vector3(0.000, 0.073, -0.705), "underbarrel": Vector3(0.000, 0.039, -0.350), "side": Vector3(0.031, 0.073, -0.450), "magazine": Vector3(0.000, -0.114, -0.135), "mag": "magazine", "magazine_tilt": 11.0, "mag_size": Vector2(0.040, 0.093), "barrel": Vector3(0.000, 0.0730, -0.605), "barrel_fit": Vector3(0.0102, 0.080, 0.104), "grip": Vector3(-0.000, -0.054, 0.037), "grip_tilt": -18.0, "grip_size": Vector2(0.0337, 0.0561), "stock": Vector3(-0.000, 0.073, 0.075), "stock_size": Vector2(0.039, 0.039)},  # 1.080 long
	&"sniper_ph": {"bare": ["canted", "grip"], "optic": Vector3(0.0, 0.088, -0.102), "optic_scale": 1.2, "replaces": ["scope", "scope_lens", "scope_reticle", "scope_eyecup", "scope_eyecup_lip"], "muzzle": Vector3(0.0, 0.078, -0.804), "underbarrel": Vector3(0.0, 0.042, -0.285), "side": Vector3(0.013, 0.078, -0.490), "barrel": Vector3(0.000, 0.0780, -0.454), "barrel_fit": Vector3(0.0096, 0.270, 0.354), "stock": Vector3(0.000, 0.023, 0.052), "stock_size": Vector2(0.030, 0.050)},
	&"grenade_launcher": {"optic": Vector3(0.0, 0.1865, -0.100), "optic_scale": 1.7, "replaces": ["front_tower", "front_post", "front_bead"], "side": Vector3(0.052, 0.100, -0.410)},
	&"plasma_rifle": {"optic": Vector3(0.0, 0.2657, -0.380), "optic_scale": 1.8, "underbarrel": Vector3(0.0, 0.025, -0.47), "side": Vector3(0.066, 0.155, -0.45)},
	&"energy_rifle": {"optic": Vector3(0.002, 0.0915, -0.135), "optic_scale": 1.25, "scope_scale": 1.0, "replaces": ["own_scope"], "underbarrel": Vector3(0.0, 0.039, -0.45), "side": Vector3(0.012, 0.06, -0.45)},
	&"rocket_launcher": {"warhead": Vector3(0.0, 0.086, -0.406)},
	&"vector45": {"bare": ["canted"], "optic": Vector3(0.000, 0.068, -0.033), "muzzle": Vector3(0.000, 0.018, -0.374), "underbarrel": Vector3(0.000, -0.007, -0.200), "side": Vector3(0.019, 0.018, -0.213), "magazine": Vector3(0.000, -0.197, -0.094), "mag": "magazine", "mag_size": Vector2(0.0312, 0.0353), "replaces": ["rear_base", "rear_ring", "front_post"], "barrel": Vector3(0.000, 0.0180, -0.279), "barrel_fit": Vector3(0.0095, 0.070, 0.099), "grip": Vector3(-0.001, -0.038, 0.019), "grip_tilt": -15.0, "grip_size": Vector2(0.0271, 0.0452), "stock": Vector3(-0.001, 0.051, 0.036), "stock_size": Vector2(0.040, 0.032)},  # 0.620 long
	&"p90": {"bare": ["canted", "magazine"], "optic": Vector3(0.000, 0.064, 0.080), "muzzle": Vector3(0.000, 0.027, -0.195), "side": Vector3(0.013, 0.027, -0.065), "replaces": ["rear_base", "rear_ring", "front_post"]},  # 0.500 long
	&"vityaz": {"bare": ["canted"], "optic": Vector3(0.000, 0.088, -0.022), "muzzle": Vector3(0.000, 0.046, -0.407), "underbarrel": Vector3(0.000, 0.017, -0.211), "side": Vector3(0.017, 0.046, -0.225), "magazine": Vector3(0.000, -0.165, -0.173), "mag": "magazine", "magazine_tilt": 18.0, "mag_size": Vector2(0.034, 0.047), "barrel": Vector3(0.000, 0.0460, -0.332), "barrel_fit": Vector3(0.0103, 0.050, 0.079), "grip": Vector3(-0.000, -0.038, 0.023), "grip_tilt": -23.0, "grip_size": Vector2(0.0327, 0.0431), "stock": Vector3(0.000, 0.022, 0.056), "stock_size": Vector2(0.025, 0.036)},  # 0.700 long
	&"apc9k": {"bare": ["canted"], "optic": Vector3(0.000, 0.123, 0.011), "muzzle": Vector3(0.000, 0.080, -0.303), "underbarrel": Vector3(0.000, 0.010, -0.143), "side": Vector3(0.013, 0.080, -0.155), "magazine": Vector3(0.000, -0.116, -0.124), "mag": "magazine", "mag_size": Vector2(0.0156, 0.0352), "replaces": ["rear_base", "rear_ring", "front_post"], "stock": Vector3(0.000, 0.078, 0.061), "stock_size": Vector2(0.016, 0.061)},  # 0.570 long
	&"m27": {"bare": ["canted"], "muzzle": Vector3(0.002, 0.069, -0.594), "optic": Vector3(0.002, 0.105, -0.060), "underbarrel": Vector3(0.002, 0.032, -0.354), "side": Vector3(0.023, 0.069, -0.318), "magazine": Vector3(0.002, -0.120, -0.139), "mag": "magazine", "magazine_tilt": 10.0, "mag_size": Vector2(0.021, 0.052), "replaces": ["rear_base", "rear_ring", "front_post"], "barrel": Vector3(0.002, 0.0690, -0.429), "barrel_fit": Vector3(0.0077, 0.100, 0.169), "grip": Vector3(0.002, -0.054, 0.023), "grip_tilt": -21.0, "grip_size": Vector2(0.0293, 0.0541), "stock": Vector3(0.002, 0.069, 0.052), "stock_size": Vector2(0.034, 0.034)},  # 0.920 long
	&"mp7a2": {"bare": ["canted"], "optic": Vector3(0.000, 0.101, -0.017), "muzzle": Vector3(0.000, 0.052, -0.245), "underbarrel": Vector3(0.000, 0.025, -0.129), "side": Vector3(0.024, 0.052, -0.137), "magazine": Vector3(0.000, -0.151, -0.006), "mag": "magazine", "mag_size": Vector2(0.0236, 0.0494), "replaces": ["rear_base", "rear_ring", "front_post"], "barrel": Vector3(0.000, 0.0520, -0.195), "barrel_fit": Vector3(0.0072, 0.025, 0.054), "grip": Vector3(-0.000, -0.038, 0.017), "grip_tilt": 3.0, "grip_size": Vector2(0.0196, 0.0579), "stock": Vector3(-0.000, 0.057, 0.139), "stock_size": Vector2(0.038, 0.066)},  # 0.415 long
	&"five_seven": {"bare": ["barrel"], "optic": Vector3(0.000, 0.054, -0.048), "muzzle": Vector3(0.000, 0.040, -0.162), "underbarrel": Vector3(0.000, 0.012, -0.104), "magazine": Vector3(0.000, -0.081, 0.011), "mag": "magazine", "mag_size": Vector2(0.0383, 0.0600), "optic_scale": 0.65, "grip": Vector3(0.000, -0.042, 0.007), "grip_tilt": -15.0, "grip_size": Vector2(0.0383, 0.0633)},  # 0.208 long
	&"mk23": {"bare": ["barrel"], "optic": Vector3(0.000, 0.058, -0.060), "muzzle": Vector3(0.000, 0.046, -0.195), "underbarrel": Vector3(0.000, 0.017, -0.126), "magazine": Vector3(0.000, -0.083, 0.015), "mag": "magazine", "mag_size": Vector2(0.0305, 0.0517), "optic_scale": 0.65, "grip": Vector3(0.000, -0.038, 0.011), "grip_tilt": -18.0, "grip_size": Vector2(0.0306, 0.0564)},  # 0.246 long
	&"desert_eagle": {"bare": ["barrel"], "optic": Vector3(0.000, 0.076, -0.058), "muzzle": Vector3(0.000, 0.053, -0.208), "magazine": Vector3(0.000, -0.074, 0.000), "mag": "magazine", "mag_size": Vector2(0.0256, 0.0548), "optic_scale": 0.65, "grip": Vector3(0.000, -0.038, 0.009), "grip_tilt": -15.0, "grip_size": Vector2(0.0385, 0.0595)},  # 0.273 long
	&"rhino60": {"optic": Vector3(0.000, 0.068, -0.075), "underbarrel": Vector3(0.000, 0.021, -0.143), "optic_scale": 0.65, "grip": Vector3(-0.000, -0.034, 0.017), "grip_tilt": -4.0, "grip_size": Vector2(0.0273, 0.0429)},  # 0.255 long
	&"scar_h": {"bare": ["canted"], "replaces": ["iron_rear"], "optic": Vector3(0.000, 0.117, -0.142), "muzzle": Vector3(0.000, 0.065, -0.670), "underbarrel": Vector3(0.000, 0.053, -0.401), "side": Vector3(0.012, 0.065, -0.420), "magazine": Vector3(0.000, -0.111, -0.127), "mag": "magazine", "mag_size": Vector2(0.0331, 0.0600), "barrel": Vector3(0.000, 0.0650, -0.435), "barrel_fit": Vector3(0.0068, 0.120, 0.239), "grip": Vector3(-0.000, -0.054, 0.029), "grip_tilt": -32.0, "grip_size": Vector2(0.0308, 0.0453), "stock": Vector3(-0.004, 0.065, 0.097), "stock_size": Vector2(0.047, 0.092)},  # 0.960 long
	&"m7": {"bare": ["canted"], "optic": Vector3(0.000, 0.106, -0.061), "muzzle": Vector3(0.000, 0.062, -0.539), "underbarrel": Vector3(0.000, 0.041, -0.296), "side": Vector3(0.021, 0.062, -0.313), "magazine": Vector3(0.000, -0.099, -0.108), "mag": "magazine", "mag_size": Vector2(0.0278, 0.0600), "barrel": Vector3(0.000, 0.0620, -0.439), "barrel_fit": Vector3(0.0072, 0.055, 0.104), "grip": Vector3(-0.000, -0.046, 0.027), "grip_tilt": -16.0, "grip_size": Vector2(0.0279, 0.0456), "stock": Vector3(0.000, 0.074, 0.103), "stock_size": Vector2(0.018, 0.020)},  # 0.870 long
	&"mcx_rattler": {"bare": ["canted"], "optic": Vector3(0.000, 0.102, 0.014), "muzzle": Vector3(0.000, 0.062, -0.327), "underbarrel": Vector3(0.000, 0.038, -0.154), "side": Vector3(0.018, 0.062, -0.166), "magazine": Vector3(0.000, -0.116, -0.121), "mag": "magazine", "magazine_tilt": 7.0, "mag_size": Vector2(0.023, 0.061), "barrel": Vector3(0.000, 0.0620, -0.272), "barrel_fit": Vector3(0.0085, 0.050, 0.059), "grip": Vector3(0.000, -0.046, 0.029), "grip_tilt": -25.0, "grip_size": Vector2(0.0378, 0.0504), "stock": Vector3(-0.002, 0.057, 0.072), "stock_size": Vector2(0.035, 0.047)},  # 0.620 long
	&"mk14_ebr": {"bare": ["canted"], "optic": Vector3(0.000, 0.110, -0.252), "muzzle": Vector3(0.000, 0.067, -0.774), "underbarrel": Vector3(0.000, 0.037, -0.508), "side": Vector3(0.010, 0.067, -0.527), "magazine": Vector3(0.000, -0.083, -0.151), "mag": "magazine", "magazine_tilt": 8.0, "mag_size": Vector2(0.026, 0.074), "replaces": ["rear_base", "rear_ring", "front_post"], "barrel": Vector3(0.000, 0.0670, -0.479), "barrel_fit": Vector3(0.0068, 0.225, 0.299), "grip": Vector3(0.000, -0.054, 0.047), "grip_tilt": -33.0, "grip_size": Vector2(0.0284, 0.0424), "stock": Vector3(-0.000, 0.035, 0.075), "stock_size": Vector2(0.070, 0.035)},  # 0.950 long
	&"sr25": {"bare": ["canted"], "optic": Vector3(0.000, 0.105, -0.119), "muzzle": Vector3(0.000, 0.071, -0.647), "underbarrel": Vector3(0.000, 0.046, -0.378), "side": Vector3(0.025, 0.071, -0.397), "magazine": Vector3(0.000, -0.088, -0.112), "mag": "magazine", "mag_size": Vector2(0.0265, 0.0600), "barrel": Vector3(0.000, 0.0710, -0.497), "barrel_fit": Vector3(0.0110, 0.095, 0.154), "grip": Vector3(0.000, -0.050, 0.038), "grip_tilt": -33.0, "grip_size": Vector2(0.0334, 0.0510), "stock": Vector3(0.000, 0.073, 0.083), "stock_size": Vector2(0.027, 0.026)},  # 0.960 long
	&"mpx": {"bare": ["canted"], "optic": Vector3(0.000, 0.094, 0.044), "muzzle": Vector3(0.000, 0.042, -0.319), "underbarrel": Vector3(0.000, 0.019, -0.134), "side": Vector3(0.024, 0.042, -0.147), "magazine": Vector3(-0.000, -0.161, -0.115), "mag": "magazine", "magazine_tilt": 22.0, "mag_size": Vector2(0.021, 0.039), "barrel": Vector3(0.000, 0.0420, -0.279), "barrel_fit": Vector3(0.0070, 0.032, 0.044), "grip": Vector3(-0.000, -0.054, 0.073), "grip_tilt": -28.0, "grip_size": Vector2(0.0308, 0.0441), "stock": Vector3(0.001, 0.048, 0.127), "stock_size": Vector2(0.020, 0.020)},  # 0.660 long
	&"bren2": {"bare": ["canted"], "optic": Vector3(0.000, 0.110, -0.093), "muzzle": Vector3(0.000, 0.063, -0.583), "underbarrel": Vector3(0.000, 0.038, -0.334), "side": Vector3(0.020, 0.063, -0.352), "magazine": Vector3(0.000, -0.115, -0.173), "mag": "magazine", "magazine_tilt": 32.0, "mag_size": Vector2(0.025, 0.074), "barrel": Vector3(0.000, 0.0630, -0.338), "barrel_fit": Vector3(0.0078, 0.205, 0.249), "grip": Vector3(0.000, -0.050, 0.024), "grip_tilt": -20.0, "grip_size": Vector2(0.0227, 0.0490), "stock": Vector3(0.000, 0.072, 0.092), "stock_size": Vector2(0.033, 0.074)},  # 0.890 long
	&"famas_g2": {"bare": ["canted"], "optic": Vector3(0.000, 0.138, 0.010), "muzzle": Vector3(0.000, 0.041, -0.407), "underbarrel": Vector3(0.000, 0.008, -0.195), "side": Vector3(0.026, 0.041, -0.210), "magazine": Vector3(-0.000, -0.163, 0.122), "mag": "magazine", "magazine_tilt": 20.0, "mag_size": Vector2(0.025, 0.069), "grip": Vector3(-0.000, -0.038, 0.023), "grip_tilt": -23.0, "grip_size": Vector2(0.0320, 0.0563)},  # 0.757 long
	&"glock18c": {"bare": ["barrel"], "optic": Vector3(0.000, 0.057, -0.017), "muzzle": Vector3(0.000, 0.040, -0.139), "underbarrel": Vector3(0.000, 0.015, -0.077), "magazine": Vector3(0.000, -0.093, 0.053), "mag": "magazine", "mag_size": Vector2(0.0330, 0.0593), "optic_scale": 0.65, "grip": Vector3(0.000, -0.038, 0.033), "grip_tilt": -22.0, "grip_size": Vector2(0.0300, 0.0475)},  # 0.221 long
	&"m2010": {"bare": ["canted"], "replaces": ["rear_base", "rear_ring", "front_base", "front_ear-1", "front_ear1", "front_post"], "optic": Vector3(0.000, 0.074, -0.180), "muzzle": Vector3(0.000, 0.048, -0.823), "underbarrel": Vector3(0.000, 0.014, -0.495), "side": Vector3(0.029, 0.048, -0.519), "magazine": Vector3(0.000, -0.082, -0.103), "mag": "magazine", "mag_size": Vector2(0.0320, 0.0600), "stock": Vector3(-0.000, 0.020, 0.079), "stock_size": Vector2(0.026, 0.041)},  # 1.168 long
	&"carl_gustaf": {"warhead": Vector3(0.000, 0.085, -0.430), "optic": Vector3(0.000, 0.138, 0.096)},  # 0.957 long
	&"m26_mass": {"bare": ["canted"], "optic": Vector3(0.000, 0.083, -0.005), "muzzle": Vector3(0.000, 0.052, -0.356), "side": Vector3(0.015, 0.052, -0.190), "magazine": Vector3(0.000, -0.112, -0.095), "mag": "magazine", "mag_size": Vector2(0.0360, 0.0600), "grip": Vector3(0.000, -0.038, 0.028), "grip_tilt": -18.0, "grip_size": Vector2(0.0300, 0.0433), "stock": Vector3(0.000, 0.040, 0.067), "stock_size": Vector2(0.030, 0.030)},  # 0.638 long
	&"ksg": {"bare": ["canted"], "optic": Vector3(0.000, 0.090, -0.011), "underbarrel": Vector3(0.000, -0.071, -0.190), "side": Vector3(0.013, 0.052, -0.203), "grip": Vector3(0.000, -0.038, 0.028), "grip_tilt": -18.0, "grip_size": Vector2(0.0300, 0.0429)},  # 0.662 long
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


## The barrel parts as modelled, barrel radius and length; a row's `barrel_fit` is its gun's own: radius, bare length up to the muzzle device, and length to past the muzzle.
const BARREL_PART := Vector2(0.010, 0.2)
## A barrel this thick (metres) or thinner fits inside the full-length suppressor at its true width.
const SUPPRESSED_BORE := 0.0116


## The scale of a barrel part: [param whole] is a suppressor that covers the muzzle too, and keeps its own width.
static func barrel_scale(model_path: String, whole: bool) -> Vector3:
	var row: Dictionary = SOCKETS.get(model_key(model_path), {})
	var fit: Vector3 = row.get("barrel_fit", Vector3(BARREL_PART.x, BARREL_PART.y, BARREL_PART.y))
	var wide := maxf(1.0, fit.x / SUPPRESSED_BORE) if whole else fit.x / BARREL_PART.x
	return Vector3(wide, wide, (fit.z if whole else fit.y) / BARREL_PART.y)


## The stock parts' receiver end as modelled, width (X) and height (Y); a row's `stock_size` is the face left where its gun's own stock comes off.
const STOCK_PART := Vector2(0.036, 0.045)


## The scale that seats a stock part on the gun's own receiver; its length stays true.
static func stock_scale(model_path: String) -> Vector3:
	var row: Dictionary = SOCKETS.get(model_key(model_path), {})
	var size: Vector2 = row.get("stock_size", STOCK_PART)
	return Vector3(clampf(size.x / STOCK_PART.x, 0.7, 1.5), clampf(size.y / STOCK_PART.y, 0.7, 1.5), 1.0)


## The grip sleeve as modelled, width (X) and depth (Z); a row's `grip_size` is its gun's own grip, `grip_tilt` (degrees) its rake.
const GRIP_PART := Vector2(0.030, 0.048)


## The scale that wraps the grip sleeve round the gun's own grip.
static func grip_scale(model_path: String) -> Vector3:
	var row: Dictionary = SOCKETS.get(model_key(model_path), {})
	var size: Vector2 = row.get("grip_size", GRIP_PART)
	return Vector3(size.x / GRIP_PART.x, 1.0, size.y / GRIP_PART.y)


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
		var at := Transform3D(Basis(Vector3.RIGHT, deg_to_rad(float(row.get(String(mount) + "_tilt", 0.0)))), row[String(mount)])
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
