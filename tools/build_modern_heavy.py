"""Builds the shipped GLB of a modern heavy weapon (machine guns, anti-materiel and precision rifles, shotguns, service pistol)
from a textured CC-BY source (credited in CREDITS.md, licence.json and AwWeaponArt.CREDITS):
  blender -b -P tools/build_modern_heavy.py -- <recipe> <source scene.gltf> <out .glb> [tex px]
A recipe gives the source frame (Blender, after import): the axis the muzzle points along, the grip point that becomes the
origin, the real length in metres and whether the source is drawn left-handed (`mirror`). `boxes` cuts the welded meshes into
their loose pieces; a piece wholly inside a box (source units) goes to that node, or is left out when the node is `drop`.
The first box that holds a piece wins. `parts` gives a whole mesh, by name prefix, to a node. The rest is `body`.
A mirrored source has its geometry flipped, its u coordinate and textures flipped with it (every shell keeps its winding, so
later skins read the right way round) and the normal map's X negated.
`detail` bakes over the source's roughness, metal and normal maps instead of replacing them.
`bake` is for a source painted in flat colours: every part is unwrapped into one new atlas (no overlap, nothing mirrored) and
base colour (the source's colour with grain, blotches and worn edges), roughness, metal and normal are baked from procedural
materials with Cycles. `tint` recolours a source texture set by name prefix: (base colour multiplier, metalness multiplier),
for a coating the source painted as bare metal. `finish` boxes (source units, by face centre) say what a surface is made of: `steel` or `polymer`; the
rest is coated alloy. Steel is blacked.
Frame written: muzzle -Z, up +Y, origin at the top of the pistol grip.
After a rebuild run `python3 -I tools/seat_floating_parts.py <name>`: it seats the few pieces the source leaves hanging in the air.
Run tools/atlas_pad.py on every baked gun afterwards: it paints the unused and unbaked texels of the new atlas."""
import bpy, bmesh, sys, math
import numpy as np
from mathutils import Matrix, Vector

RECIPES = {
	# IWI Negev by GoldbergR (CC-BY-4.0): the NG-5 body, standing in for the near identical 7.62 NG7. Muzzle -Y, flat source
	# colours, so it is baked. Bag, belt and links leave together; the splayed foregrip is dropped (underbarrel socket).
	'negev_ng7': {'length': 1.10, 'muzzle': '-Y', 'grip': (0.0, -0.005, 0.05), 'bake': True, 'parts': {
		'drop': ['IWI Negev NG-5 2 Grip 1'], 'magazine': ['IWI Negev NG-5 2 Ammo Bag', '5.56', 'M27 Link'],
		'bipod': ['IWI Negev NG-5 2 Bipod Leg'], 'bolt': ['IWI Negev NG-5 2 Charging Handle'],
		'trigger': ['IWI Negev NG-5 2 Trigger'],
	}, 'finish': [
		('steel', (-0.05, -0.86, 0.09), (0.05, -0.45, 0.22)),
		('polymer', (-0.05, 0.0, -0.09), (0.05, 0.09, 0.045)),
		('polymer', (-0.05, 0.4, -0.02), (0.05, 0.46, 0.17)),
		('steel', (-0.1, -0.4, 0.09), (-0.02, -0.1, 0.14)),
	]},
	# SIG M250 by GoldbergR (CC-BY-4.0). Muzzle -Y, suppressor fitted, flat source colours, so it is baked. The pouch and
	# the linked belt leave together as the magazine; the flip-up irons are the source's own.
	'm250': {'length': 1.10, 'muzzle': '-Y', 'grip': (0.0, -0.022, 0.034), 'bake': True,
		'boxes': [
			('magazine', (-0.1, -0.335, -0.07), (0.1, -0.19, 0.182)),
			('trigger', (-0.015, -0.11, 0.028), (0.015, -0.055, 0.078)),
		], 'finish': [
			('steel', (-0.04, -0.83, 0.09), (0.04, -0.58, 0.2)),
			('polymer', (-0.05, 0.03, -0.06), (0.05, 0.276, 0.2)),
			('polymer', (-0.1, -0.335, -0.07), (0.1, -0.19, 0.06)),
		]},
	# AXMC, from "L115A3" by Mortavex (CC-BY-4.0): the Accuracy International rifle in the same calibre, standing in for the
	# folding chassis. Muzzle +Y, yawed two degrees in the source. The scope and suppressor are attachments: left out.
	# The source is also canted 12.4 degrees about the bore: after a rebuild run tools/unroll_glb.py (--deg -12.42
	# --pivot -0.008 0.041, the four moving/body nodes), or an optic sits beside the rail.
	'axmc': {'length': 1.23, 'muzzle': '+Y', 'yaw': -1.95, 'grip': (-0.092, -0.75, 0.40), 'parts': {'drop': ['Scope']},
		'boxes': [
			('drop', (-0.4, 2.2, 0.4), (0.1, 3.0, 0.66)),
			('bolt', (-0.068, -0.67, 0.41), (0.15, -0.47, 0.545)),
			('trigger', (-0.115, -0.6, 0.25), (-0.04, -0.53, 0.385)),
			('magazine', (-0.19, -0.37, 0.17), (0.03, -0.03, 0.525)),
		]},
	# M27 IAR, from "HK 416 A7" by r4m (CC-BY-4.0). Muzzle -X; 0.92 m with the stock out. Its loose rounds and spare magazine
	# are left out. Both flip-up irons are the source's.
	'm27': {'length': 0.92, 'muzzle': '-X', 'grip': (10.6, -0.17, 11.8), 'boxes': [
		('drop', (-50.0, 4.0, -2.0), (50.0, 20.0, 27.0)),
		('magazine', (-5.8, -3.0, -2.0), (2.7, 3.0, 17.5)),
		('trigger', (4.0, -1.5, 9.6), (8.2, 1.5, 13.0)),
	]},
	# H&K MP7 by Trinitite_Studio (CC-BY-4.0). Muzzle -X; 0.415 m with the stock in. The source is an A1: the A2 is the same
	# gun with a plain lower rail where the folding foregrip was, so the foregrip is left out. The suppressor, weapon light
	# and its wire, the holographic sight and the folded irons are left out too (mounts; add_sights builds the irons).
	'mp7a2': {'scale': 0.351, 'muzzle': '-X', 'grip': (0.10, -0.097, 0.50), 'parts': {
		'drop': ['polySurface114_Supp', 'pCylinder72_Supp', 'polySurface82_Handle', 'polySurface83_Handle', 'pDisc1_',
			'polySurface84_', 'polySurface85_', 'pPlane12_', 'pPlane13_', 'pCube11_', 'pCylinder89_', 'pCylinder90_',
			'pCylinder91_', 'pCube5_', 'pCylinder103_', 'pCylinder104_', 'pCylinder105_', 'pCylinder106_', 'pCylinder107_',
			'pCylinder108_', 'pCylinder109_', 'pCylinder110_', 'pCylinder111_', 'pCube14_', 'pCube15_', 'polySurface147_',
			'pSphere7_', 'pPlane16_', 'polySurface151_', 'Glass_Eotech', 'Sight_Eotech', 'polySurface104_', 'pCube4_',
			'polySurface137_', 'pCube10_', 'polySurface138_', 'pCylinder74_', 'pCylinder76_', 'pCylinder55_', 'pCylinder73_',
			'pCylinder77_', 'MP7_assembly_pCylinder57', 'pCylinder86_', 'pCylinder87_', 'pCylinder88_'],
		'magazine': ['polySurface65_'], 'bolt': ['Crossplate3_ORANGE', 'Crossplate7_ORANGE'], 'trigger': ['polySurface39_']}},
	# B&T APC9K by Falxxx (CC-BY-4.0). Muzzle +Y; 0.57 m with the stock out. Its red dot and vertical grip are left out
	# (both mounts). The source is the first APC9K, not the Pro.
	'apc9k': {'length': 0.57, 'muzzle': '+Y', 'grip': (0.0, -0.7, -0.9), 'parts': {
		'drop': ['Cylinder.003_Test_0', 'Cylinder.002_Test_0'], 'magazine': ['Cube.006_Test_0'],
		'trigger': ['Cube.004_Test_0'], 'bolt': ['Cube.011_Test_0']}},
	# M249 (Para stock, railed handguard) from "M249 DIY builds (2)" by Nortenko Dmytro (CC-BY-4.0): two dressed builds in one
	# file, the first one used. Muzzle +X, metres, presented nose-up on its bipod (`pitch` levels it). Its holographic sight,
	# magnifier, suppressor and vertical grip are left out (all mounts); a slotted flash hider and the rear aperture sight are
	# built here. `cover` is the feed cover with its rail, `magazine` the belt box, `bolt` the charging handle, `bipod` the legs.
	'm249': {'scale': 1.055, 'muzzle': '+X', 'pitch': 15.0, 'opaque': True, 'lid': True, 'grip': (-0.095, 0.197, 0.118), 'parts': {
		'drop': ['m249_diy_mod_2'],
	}, 'boxes': [
		('drop', (0.425, 0.16, 0.17), (0.6, 0.24, 0.24)),
		('drop', (-0.16, 0.14, 0.2475), (0.075, 0.26, 0.36)),
		('drop', (-0.075, 0.14, 0.235), (-0.03, 0.26, 0.36)),
		('drop', (0.105, 0.11, -0.02), (0.265, 0.25, 0.136)),
		('magazine', (0.02, 0.095, 0.0), (0.095, 0.3, 0.1575)),
		('bolt', (0.005, 0.12, 0.185), (0.11, 0.205, 0.222)),
		('cover', (-0.155, 0.158, 0.213), (0.11, 0.246, 0.275)),
		('bipod', (0.3, 0.03, -0.12), (0.4, 0.37, 0.137)),
	], 'cut': [('trigger', (-0.062, 0.17, 0.098), (-0.03, 0.23, 0.129))],
		'hider': ((0.427, 0.197, 0.204), 0.042, 0.0115, 0.0042), 'aperture': ((-0.135, 0.1953), 0.214, 0.2762),
		# The front sight stands taller than the source's, so the sight line clears the cover's rail.
		'raise': ((0.37, 0.165, 0.2554), (0.43, 0.225, 0.30), 0.0114),
		# The box carries lettering in its texture: it becomes a plain olive-drab box (the source normal map stays) with
		# pressed ribs on its two broad faces.
		'repaint': ('magazine', (0.22, 0.23, 0.16), 0.66),
		# Legs folded back under the handguard, as carried and fired from the shoulder. The source paint is near black
		# (median 18 of 255); parkerized steel reads near 50.
		'fold': 'bipod', 'tint': {'m249_diy_2_1_': (3.0, 1.0)},
		'ribs': [((0.0886, 0.115, z), (0.0904, 0.265, z + 0.007)) for z in (0.035, 0.062, 0.089)]
			+ [((0.0266, 0.115, z), (0.0284, 0.265, z + 0.007)) for z in (0.035, 0.062, 0.089)]},
	# PKP Pecheneg by chipmunkman (CC-BY-4.0). Muzzle -Y, 21.72 units; 1.16 m real. Right-handed already. The source's scope
	# (polySurface38) is left out; its other meshes are the belt box, the charging handle, the trigger and the bipod.
	'pkp': {'length': 1.16, 'muzzle': '-Y', 'lid': True, 'grip': (0.0, 4.4, 2.95), 'parts': {
		'drop': ['polySurface38'], 'magazine': ['polySurface16'], 'bolt': ['polySurface32'], 'trigger': ['polySurface30'],
		'bipod': ['polySurface40'],
	}, 'fold': 'bipod', 'boxes': [
		# Two pieces of a raised sight leaf float 3 cm above the receiver in the source.
		('drop', (-0.3, 3.4, 5.45), (0.3, 3.75, 6.0)),
		('cover', (-1.15, -0.6, 4.0), (0.62, 5.45, 5.2)),
	], 'swivels': (18.72, [(0.0, 10.02, 1.677), (0.0, -6.46, 2.875)])},
	# Barrett MRAD by OBurgosH (CC-BY-4.0). Muzzle +Y, 0.158 units; 1.26 m real. The scope is left out (optics are mounts);
	# the bipod legs are the third mesh. `bolt` is the handle and knob on the right. Flat-colour source: baked.
	'mrad': {'length': 1.26, 'muzzle': '+Y', 'grip': (-0.137, -0.3755, 0.047), 'bake': True, 'parts': {'bipod': ['Snioer_lambert2']},
		'boxes': [
			('drop', (-0.146, -0.39, 0.05675), (-0.128, -0.32, 0.076)),
			('magazine', (-0.1386, -0.3637, 0.0377), (-0.1355, -0.3502, 0.0487)),
			('bolt', (-0.135, -0.3706, 0.0473), (-0.1295, -0.366, 0.0519)),
			('trigger', (-0.1383, -0.3716, 0.0414), (-0.1357, -0.3701, 0.0453)),
		], 'finish': [
			('polymer', (-0.141, -0.3839, 0.0328), (-0.135, -0.3738, 0.0478)),
			('polymer', (-0.145, -0.417, 0.035), (-0.130, -0.4095, 0.056)),
			('steel', (-0.141, -0.2967, 0.048), (-0.133, -0.257, 0.055)),
			('steel', (-0.1387, -0.345, 0.0498), (-0.1353, -0.257, 0.054)),
			('steel', (-0.135, -0.3706, 0.0473), (-0.1295, -0.366, 0.0519)),
			('steel', (-0.1383, -0.3716, 0.0414), (-0.1357, -0.3701, 0.0453)),
		]},
	# Barrett M107A1 by Harberth (CC-BY-4.0). Muzzle -Y. Its scope, carry handle and suppressor are left out (mounts, and the
	# handle stands in the iron sights' line); the A1's cylindrical brake is built in their place (`brake`: rear end, length,
	# radius, bore radius, barrel axis height). Flat source colours, so it is baked: coyote Cerakote over black steel.
	'm107a1': {'length': 1.342, 'muzzle': '-Y', 'grip': (0.0, 3.0, -0.2), 'bake': True, 'parts': {
		'drop': ['Object_%s' % n for n in (46, 48, 50, 52, 54, 56, 57, 59, 61, 63, 65, 67, 69, 71, 73, 74, 76, 77, 79, 81, 83, 87, 89,
			115, 117, 119, 121, 123, 125, 127, 129)],
		'magazine': ['Object_35', 'Object_37', 'Object_38', 'Object_40', 'Object_41', 'Object_43', 'Object_44'],
		'bipod': ['Object_%s' % n for n in (99, 100, 101, 105, 106, 107)], 'bolt': ['Object_8'],
	}, 'boxes': [('trigger', (-0.05, 2.4, -0.5), (0.05, 2.65, -0.08))],
	'brake': (-6.2, 1.08, 0.36, 0.11, 0.32),
	'paint': (['Object_27', 'Object_149', 'Object_31', 'Object_6', 'Object_145', 'Object_137'], (0.30, 0.22, 0.13), 0.5),
	'finish': [('steel', (-0.6, -8.0, -0.1), (0.6, -2.76, 0.75))]},
	# Semi-auto tube gun: no detachable magazine. The source's weapon light, its cable, the angled foregrip and a stray shell
	# are dropped (they are attachments, mounted through the sockets); the ghost-ring sights are the source's own.
	'm1014': {'length': 1.01, 'muzzle': '+Y', 'grip': (-0.141, -0.9, -0.03), 'boxes': [
		('bolt', (-0.19, -0.245, 0.11), (0.0, 0.14, 0.24)),
		('trigger', (-0.153, -0.715, -0.115), (-0.123, -0.53, 0.016)),
		('drop', (-0.1, 0.86, 0.18), (0.05, 1.36, 0.31)),
		('drop', (-0.22, 0.78, -0.02), (0.01, 0.975, 0.275)),
		('drop', (-0.215, 0.3, -0.28), (-0.06, 0.66, 0.0)),
		('drop', (0.5, -1.0, -1.0), (1.5, 1.0, 1.0)),
		('drop', (-0.1, 0.14, 0.19), (0.01, 0.29, 0.3)),
	]},
	# Mossberg 590 Mariner by haoliu95 (CC-BY-4.0), standing in for the 590A1; its nickel coat is darkened to parkerised black.
	# Muzzle +Y, 9.684 units; 1.03 m. `pump` is the fore-end with its two action bars, `bolt` what shows in the ejection port.
	'm590a1': {'length': 1.03, 'muzzle': '+Y', 'grip': (0.0, -1.85, 0.22), 'boxes': [
		('pump', (-0.23, 1.1, 0.1), (0.23, 3.05, 0.6)),
		('pump', (-0.127, -0.74, 0.44), (0.127, 1.51, 0.55)),
		('bolt', (-0.125, -0.75, 0.55), (0.125, 0.03, 0.8)),
		('trigger', (-0.04, -1.39, 0.02), (0.04, -1.23, 0.33)),
	], 'tint': {'m590_receiver': ((0.68, 0.69, 0.68), 0.6)},
	# The 590A1 ventilated heat shield: (y from, y to, barrel axis z, inner radius, outer radius) in source units.
	'shield': (1.0, 3.75, 0.664, 0.128, 0.146)},
	# Komrad 12 (Saiga-12) by dsamuta (CC-BY-4.0). Muzzle +X, 345 units; 0.85 m. Its light, vertical foregrip, red dot and the
	# side rail that stands above the iron sights are dropped (all mounts). `bolt` is the carrier with its handle. The source
	# maps are 2048 and smaller, so it is rebaked into one atlas with grain, scratches and edge wear over the source's maps.
	'saiga12k': {'length': 0.85, 'muzzle': '+X', 'grip': (-63.0, 0.0, -14.0), 'bake': True, 'detail': True, 'parts': {
		'drop': ['lamp', 'handle2', 'skope', 'kronshteyn', 'butt'], 'magazine': ['skore1'], 'bolt': ['gate'], 'trigger': ['trigger'],
	},
	# The source wears a pistol brace; the Saiga-12K has a side-folding skeleton stock, built here (hinge block, comb, strut,
	# butt plate as (x, z) side profiles and half widths). `scale` holds the size the brace gave.
	'scale': 0.85 / 345.04, 'prisms': [
		([(-78, 12), (-94, 11), (-94, -16), (-78, -14)], 7.0),
		([(-90, 9), (-167, 4), (-167, -10), (-90, -3)], 5.0),
		([(-84, -6), (-84, -15), (-165, -51), (-165, -39)], 4.0),
		([(-163, 6), (-176, 4), (-174, -55), (-163, -51)], 6.5),
	], 'finish': [('polymer', (-0.05, -0.4, -0.2), (0.05, -0.05, 0.08))],
	'unmirror': ((0.281, 0.057), (0.364, 0.079))},  # the handguard logo, mirrored on the left in the source
	# SIG M17 by paxantriu (CC-BY-4.0), 4096 maps. The file holds a second, suppressed gun with its light and optic (dropped).
	# It lies turned 35 degrees about Z (`yaw`). The source has no magazine body inside the grip, so one is added.
	'm17': {'length': 0.203, 'yaw': -35.0, 'muzzle': '+X', 'grip': (-0.138, 0.0872, 0.074), 'parts': {
		'drop': ['_%02d_black' % i for i in range(22)] + ['_%02d_kits' % i for i in range(22)] + ['Object002'],
		'magazine': ['_01_main'], 'trigger': ['_12_main'],
		'slide': ['_05_main', '_07_main', '_15_main', '_16_main', '_17_main', '_18_main'],
	}, 'blocks': [('magazine', (-0.187, 0.081, -0.008), (-0.163, 0.093, 0.075), 0.22)]},
	# FN Five-seveN by simon_fischer (CC-BY-4.0). Muzzle +X, 208 mm. The source has no magazine body inside the grip, so one
	# is added under the floorplate (`blocks`: node, lo, hi, x lean per unit of height) to be seen when it drops.
	'five_seven': {'length': 0.208, 'muzzle': '+X', 'grip': (-24.0, 2.09, 50.0), 'boxes': [
		('magazine', (-48.0, -9.0, 4.0), (-12.0, 13.0, 15.0)),
		('slide', (-49.0, -8.0, 64.0), (67.0, 12.0, 85.0)),
		('trigger', (-4.0, -1.5, 44.0), (6.0, 5.5, 58.0)),
	], 'blocks': [('magazine', (-42.0, -3.0, 12.0), (-18.0, 7.0, 60.0), 0.17)]},
	# H&K Mk 23 by Firewarden (CC-BY-4.0). Muzzle +Y, metres, 245 mm. The file holds a second, laid-out copy (`.0`) and loose
	# rounds, both left out with the LAM and suppressor (mounts).
	'mk23': {'scale': 1.0, 'muzzle': '+Y', 'grip': (0.0, -0.055, 0.084), 'parts': {
		'drop': ['LAM', 'Suppressor', 'Bullet_1.', 'Bullet_2.', 'MK23_Frame.', 'MK23_Slide.', 'MK23_Trigger.', 'MK23_Barrel.',
			'MK23_Magazine.', 'MK23_MagRelease.', 'MK23_SlideStop.', 'MK23_Hammer.', 'MK23_CockingLever.', 'MK23_Safety.'],
		'magazine': ['MK23_Magazine_', 'Bullet_1_', 'Bullet_2_'], 'slide': ['MK23_Slide_'], 'trigger': ['MK23_Trigger_']}},
	# Desert Eagle by ELIZION (CC-BY-4.0): muzzle -Y, 273 mm. The barrel and its front sight are fixed (only the rear
	# assembly slides, as on the real gun); the loose cartridge is left out.
	'desert_eagle': {'length': 0.273, 'muzzle': '-Y', 'grip': (0.0, 10.2, 18.0), 'parts': {
		'drop': ['Bullet'], 'magazine': ['Magazine_', 'MagazineBase_', 'BaseInside_'],
		'slide': ['Slide_', 'Safety_', 'BoltMain_', 'BoltAdd_', 'BoltButton_', 'BoltBack_', 'RearSight_'], 'trigger': ['Trigger_']}},
	# Chiappa Rhino 60DS by Sasima (CC-BY-4.0): muzzle -Y, metres. The barrel is in line with the bottom chamber, as on the
	# real gun. `cylinder` is the drum with its crane and ejector, which swings out left about the crane pin.
	'rhino60': {'scale': 1.0, 'muzzle': '-Y', 'grip': (0.0, 0.088, -0.005), 'parts': {
		'cylinder': ['magazine_', 'Cylinder_', 'CylinderAram_', 'CylinderRotationAxle_', 'CylinderHook_', 'CylinderPin_',
			'ExtractorRodHead_', 'ExtractorPlunger_', 'Extractor_'], 'trigger': ['trigger_']}},
	# Kriss Vector by RobinVandenberghe (CC-BY-4.0): muzzle -X, stock out, 620 mm. The vertical grip is an
	# underbarrel mount (left out); `bolt` is the folding charging handle on the left.
	'vector45': {'length': 0.62, 'muzzle': '-X', 'grip': (93.0, -0.7, 18.0), 'parts': {
		'drop': ['FrontHolder'], 'magazine': ['Magazine'], 'bolt': ['FrontPiece1_'], 'trigger': ['Trigger'],
	}},
	# FN P90 by selfishly_gray (CC-BY-4.0): muzzle -Y, 2 units; 500 mm. One welded mesh: the sling, the spare magazines and
	# loose rounds beside it are dropped, a third party's logo sticker on the butt is peeled off.
	# `magazine` lies on top, `bolt` is the pair of cocking handles.
	'p90': {'peel': ((0.678, 0.918), (0.748, 1.002)), 'length': 0.50, 'muzzle': '-Y', 'grip': (0.465, -0.22, -0.08), 'boxes': [
		('drop', (-0.6, -1.0, -0.4), (0.1, 1.0, 0.2)),
		('drop', (0.388, 0.16, -0.21), (0.578, 1.001, -0.079)),
		('magazine', (0.37, -0.70, 0.068), (0.56, 0.41, 0.192)),
		('bolt', (0.39, -0.72, -0.04), (0.445, -0.26, 0.052)),
		('bolt', (0.485, -0.72, -0.04), (0.535, -0.26, 0.052)),
		('trigger', (0.44, -0.49, -0.175), (0.49, -0.25, -0.05)),
	]},
	# PP-19-01 Vityaz by suspensy (CC-BY-4.0): muzzle -Y, already to scale (700 mm, stock open). A second dust cover lies above
	# the gun (dropped); `bolt` is the carrier with its handle. The source maps are 2048 at most and stay that size.
	'vityaz': {'scale': 1.0, 'muzzle': '-Y', 'grip': (0.0, 0.435, -0.045), 'parts': {
		'drop': ['pp19dc'], 'magazine': ['pp19mag'], 'bolt': ['pp19a.001_low.040'], 'trigger': ['pp19a.003_low.139'],
	}},
	# Original meshes from tools/build_modern_own.py (our own work, modelled from photo references): real size already, one
	# object per node, origin at the grip. `mat_finish` bakes each material's own colour, metal and roughness.
	'glock18c': {'scale': 1.0, 'muzzle': '+Y', 'grip': (0.0, 0.0, 0.0), 'bake': True, 'mat_finish': True,
		'parts': {'body': ['body'], 'slide': ['slide'], 'magazine': ['magazine'], 'trigger': ['trigger']}},
	'carl_gustaf': {'scale': 1.0, 'muzzle': '+Y', 'grip': (0.0, 0.0, 0.0), 'bake': True, 'mat_finish': True,
		'parts': {'body': ['body'], 'breech': ['breech']}},
	'm2010': {'scale': 1.0, 'muzzle': '+Y', 'grip': (0.0, 0.0, 0.0), 'bake': True, 'mat_finish': True,
		'parts': {'body': ['body'], 'bolt': ['bolt'], 'magazine': ['magazine'], 'trigger': ['trigger']}},
	'm26_mass': {'scale': 1.0, 'muzzle': '+Y', 'grip': (0.0, 0.0, 0.0), 'bake': True, 'mat_finish': True,
		'parts': {'body': ['body'], 'bolt': ['bolt'], 'magazine': ['magazine'], 'trigger': ['trigger']}},
	'ksg': {'scale': 1.0, 'muzzle': '+Y', 'grip': (0.0, 0.0, 0.0), 'bake': True, 'mat_finish': True,
		'parts': {'body': ['body'], 'pump': ['pump'], 'trigger': ['trigger']}},
	# DVL-10M1 Saboteur by Narni_Tchereskov (CC-BY-4.0), millimetres, muzzle +Y, integrally suppressed. The file also holds two
	# recoloured copies, spare magazines (all off the centre line) and loose cartridges, dropped. Many 4096 maps: rebaked
	# into one atlas over the source's own maps.
	'dvl10': {'scale': 0.001, 'muzzle': '+Y', 'grip': (0.0, -108.0, -55.0), 'bake': True, 'detail': True, 'parts': {
		'drop': ['Object_28', 'Object_30'], 'magazine': ['Object_32'], 'bolt': ['Object_42'],
	}, 'boxes': [
		('drop', (60.0, -500.0, -400.0), (700.0, 700.0, 300.0)),
		('drop', (-80.0, -10.0, -130.0), (-31.0, 90.0, 0.0)),
		('trigger', (-6.0, -68.0, -82.0), (6.0, -36.0, -48.0)),
	]},
	# Milkor MGL (M32) by jesamabin (CC-BY-4.0). Muzzle +X; 0.81 m with the stock out. The second, posed copy is dropped.
	# `cylinder` is the six-shot drum, which the reload swings and turns.
	'mgl_m32': {'length': 0.81, 'muzzle': '+X', 'grip': (-3.7, 0.0, 0.2), 'parts': {'drop': ['back 2', 'front 2']}, 'boxes': [
		('cylinder', (-2.05, -1.45, -1.2), (0.6, 1.45, 1.55)),
		('trigger', (-3.1, -0.25, -0.65), (-2.5, 0.25, 0.2)),
	]},
	# FGM-148 Javelin by rociomichiojeda (CC-BY-4.0): tube, caps and command launch unit, muzzle -Y, 1.2 m tube. The source
	# has no hand grips under the unit: the two are added. 2048 px source maps, so no tier goes above 2048.
	'javelin': {'length': 1.2, 'muzzle': '-Y', 'grip': (2.25, -3.6, -2.3), 'grips': [
		((2.25, -3.62, -1.3), 2.0, 0.3), ((4.15, -3.62, -1.3), 2.0, 0.3),
	], 'blocks': [('body', (1.9, -3.95, -1.5), (4.5, -3.3, -1.2), 0.0)]},
	# FIM-92 Stinger by xFORTUNAx (CC-BY-4.0), metres, muzzle +Y. The loose display missile beside the launcher is dropped.
	'stinger': {'scale': 1.0, 'muzzle': '+Y', 'grip': (0.0, 0.3, -0.11), 'parts': {'drop': ['Object_18', 'Object_20']}},
	# M18A1 Claymore by Tnkii (CC-BY-4.0), scaled to its real 216 mm width. Held by its right edge, face forward.
	'claymore': {'scale': 0.108, 'muzzle': '-Y', 'grip': (-0.85, 0.0, 0.2)},
}

args = sys.argv[sys.argv.index('--') + 1:]
R = RECIPES[args[0]]
SRC, OUT = args[1], args[2]
TEX = int(args[3]) if len(args) > 3 else 4096

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
dg = bpy.context.evaluated_depsgraph_get()
meshes = [o for o in bpy.context.scene.objects if o.type == 'MESH']
# The hierarchy and any skin baked into plain meshes in source space.
for o in meshes:
	me = bpy.data.meshes.new_from_object(o.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
	world = Matrix.Rotation(math.radians(R.get('yaw', 0.0)), 4, 'Z') @ o.matrix_world
	o.modifiers.clear()
	o.data = me
	o.parent = None
	o.matrix_world = Matrix.Identity(4)
	me.transform(world)
	if world.determinant() < 0:
		me.flip_normals()
	if 'peel' in R:  # a sticker laid on the surface as its own faces, found by where it sits in the texture
		(u0, v0), (u1, v1) = R['peel']
		bm = bmesh.new()
		bm.from_mesh(me)
		uv = bm.loops.layers.uv.active
		bmesh.ops.delete(bm, geom=[f for f in bm.faces if all(u0 < l[uv].uv.x < u1 and v0 < l[uv].uv.y < v1 for l in f.loops)], context='FACES')
		bm.to_mesh(me)
		bm.free()


def islands(me, eps):
	"""Face indices of each loose piece, vertices closer than `eps` counted as one."""
	root = list(range(len(me.vertices)))

	def find(i):
		while root[i] != i:
			root[i] = root[root[i]]
			i = root[i]
		return i

	cells = {}
	for v in me.vertices:
		key = tuple(round(c / eps) for c in v.co)
		if key in cells:
			root[find(v.index)] = find(cells[key])
		else:
			cells[key] = v.index
	for e in me.edges:
		root[find(e.vertices[0])] = find(e.vertices[1])
	out = {}
	for p in me.polygons:
		out.setdefault(find(p.vertices[0]), []).append(p.index)
	return out.values()


def box_node(me, faces):
	pts = [me.vertices[i].co for f in faces for i in me.polygons[f].vertices]
	for node, lo, hi in R.get('boxes', []):
		if all(lo[i] <= p[i] <= hi[i] for p in pts for i in range(3)):
			return node
	return 'body'


def cut_node(me, faces):
	"""Splits `faces` of one piece by the `cut` boxes: a face wholly inside a box goes to that node, for a part the source
	welded into its neighbour."""
	out = {}
	for f in faces:
		pts = [me.vertices[i].co for i in me.polygons[f].vertices]
		node = next((name for name, lo, hi in R.get('cut', []) if all(lo[i] <= p[i] <= hi[i] for p in pts for i in range(3))), 'body')
		out.setdefault(node, set()).add(f)
	return out


def solid(name, rings, sides, start=0.0, sweep=math.tau):
	"""A bevelled solid of revolution about +X from a closed profile of (x, radius) points, whole or an arc of it."""
	bm = bmesh.new()
	whole = sweep >= math.tau - 1e-6
	steps = sides if whole else sides + 1
	grid = [[bm.verts.new((x, r * math.cos(start + sweep * i / sides), r * math.sin(start + sweep * i / sides)))
		for x, r in rings] for i in range(steps)]
	for i in range(sides):
		a, b = grid[i], grid[(i + 1) % steps]
		for j in range(len(rings)):
			k = (j + 1) % len(rings)
			bm.faces.new((a[j], b[j], b[k], a[k]))
	if not whole:
		bm.faces.new(grid[0])
		bm.faces.new(list(reversed(grid[-1])))
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
	bmesh.ops.bevel(bm, geom=[e for e in bm.edges if e.calc_face_angle(0.0) > 0.6], offset=0.00035, segments=2,
		affect='EDGES', profile=0.5, clamp_overlap=True)
	me = bpy.data.meshes.new(name)
	bm.to_mesh(me)
	bm.free()
	ob = bpy.data.objects.new(name, me)
	bpy.context.scene.collection.objects.link(ob)
	return ob


def block(name, lo, hi, bevel=0.0007):
	bm = bmesh.new()
	bmesh.ops.create_cube(bm, size=1.0)
	for v in bm.verts:
		v.co = Vector([lo[i] if v.co[i] < 0 else hi[i] for i in range(3)])
	bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=2, affect='EDGES', profile=0.5, clamp_overlap=True)
	me = bpy.data.meshes.new(name)
	bm.to_mesh(me)
	bm.free()
	ob = bpy.data.objects.new(name, me)
	bpy.context.scene.collection.objects.link(ob)
	return ob


def prism(profile, half):
	"""A bevelled slab: a side profile of (x, z) corners extruded `half` to each side."""
	bm = bmesh.new()
	sides = [[bm.verts.new((x, y, z)) for x, z in profile] for y in (-half, half)]
	bm.faces.new(sides[0])
	bm.faces.new(list(reversed(sides[1])))
	for i in range(len(profile)):
		j = (i + 1) % len(profile)
		bm.faces.new((sides[0][j], sides[0][i], sides[1][i], sides[1][j]))
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
	bmesh.ops.bevel(bm, geom=list(bm.edges), offset=half * 0.35, segments=3, affect='EDGES', profile=0.5, clamp_overlap=True)
	me = bpy.data.meshes.new('prism')
	bm.to_mesh(me)
	bm.free()
	ob = bpy.data.objects.new('prism', me)
	bpy.context.scene.collection.objects.link(ob)
	polymer = bpy.data.materials.new('prism_polymer')
	polymer.use_nodes = True
	bsdf = next(n for n in polymer.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
	bsdf.inputs['Base Color'].default_value = (0.014, 0.014, 0.015, 1.0)
	bsdf.inputs['Metallic'].default_value = 0.0
	bsdf.inputs['Roughness'].default_value = 0.55
	me.materials.append(polymer)
	ob.select_set(False)
	return ob


def fittings():
	"""Parts the source lacks once its mounts are off, built in source space: a five-prong flash hider and a rear aperture
	sight (base, two protective ears, ring, windage drum)."""
	steel = bpy.data.materials.new('fittings_steel')
	steel.use_nodes = True
	bsdf = next(n for n in steel.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
	bsdf.inputs['Base Color'].default_value = (0.012, 0.012, 0.013, 1.0)
	bsdf.inputs['Metallic'].default_value = 0.75
	bsdf.inputs['Roughness'].default_value = 0.46
	made = []
	if 'hider' in R:
		at, length, r, bore = R['hider']
		# A collar with two wrench grooves, five prongs, a crown ring.
		made.append(solid('hider', [(0.0, bore), (0.0, r * 0.9), (0.004, r * 0.9), (0.0045, r * 0.78), (0.0065, r * 0.78),
			(0.007, r * 1.04), (length * 0.34, r * 1.04), (length * 0.34, bore)], 32))
		for i in range(5):
			made.append(solid('prong', [(length * 0.33, bore * 1.15), (length * 0.33, r), (length * 0.9, r), (length * 0.9, bore * 1.15)],
				5, math.tau * i / 5, math.tau / 5 * 0.62))
		made.append(solid('crown', [(length * 0.88, bore), (length * 0.88, r), (length * 0.97, r), (length, r * 0.86), (length, bore)], 32))
		for ob in made:
			ob.data.transform(Matrix.Translation(at))
	if 'aperture' in R:
		(x, y), base, top = R['aperture']
		sight = [block('rear_base', (x - 0.012, y - 0.016, base), (x + 0.012, y + 0.016, base + 0.012)),
			block('rear_leaf', (x - 0.003, y - 0.0045, base + 0.008), (x + 0.003, y + 0.0045, top - 0.0058))]
		for side in (-1, 1):
			a, b = y + side * 0.0105, y + side * 0.0138
			sight.append(block('rear_ear', (x - 0.009, min(a, b), base + 0.008), (x + 0.009, max(a, b), top + 0.004), 0.0012))
			pin = solid('rear_pin', [(0.0, 0.0006), (0.0, 0.0022), (0.0016, 0.0022), (0.0016, 0.0006)], 16)
			pin.data.transform(Matrix.Translation((x, y + side * 0.0145, base + 0.014)) @ Matrix.Rotation(side * math.pi / 2, 4, 'Z'))
			sight.append(pin)
		ring = solid('rear_ring', [(-0.0018, 0.0033), (-0.0018, 0.0062), (0.0018, 0.0062), (0.0018, 0.0033)], 32)
		ring.data.transform(Matrix.Translation((x, y, top)))
		sight.append(ring)
		drum = solid('rear_drum', [(0.0, 0.0008), (0.0, 0.0062), (0.0045, 0.0062), (0.0045, 0.0008)], 18)
		drum.data.transform(Matrix.Translation((x, y - 0.0162, base + 0.006)) @ Matrix.Rotation(-math.pi / 2, 4, 'Z'))
		sight.append(drum)
		made += sight
	if 'swivels' in R:
		# A sling loop with its lug above, under the stock and under the gas block; `unit` is source units per metre.
		unit, spots = R['swivels']
		for at in spots:
			loop = solid('swivel', [(x * unit, r * unit) for x, r in ((-0.0016, 0.0082), (-0.0016, 0.0115), (0.0016, 0.0115),
				(0.0016, 0.0082))], 32)
			loop.data.transform(Matrix.Translation(at))
			lug = block('swivel_lug', (at[0] - 0.0036 * unit, at[1] - 0.0065 * unit, at[2] + 0.0085 * unit),
				(at[0] + 0.0036 * unit, at[1] + 0.0065 * unit, at[2] + 0.0145 * unit), 0.0012 * unit)
			made += [loop, lug]
	if 'brake' in R:
		# A thick-walled can along -Y: collar, two open side ports between full baffle rings, front cap.
		back, length, r, bore, z = R['brake']
		turn = Matrix.Translation((0.0, back, z)) @ Matrix.Rotation(-math.pi / 2, 4, 'Z')
		ports = [solid('brake_collar', [(0.0, bore), (0.0, r * 0.82), (length * 0.06, r), (length * 0.24, r), (length * 0.24, bore)], 32),
			solid('brake_baffle', [(length * 0.54, bore), (length * 0.54, r), (length * 0.62, r), (length * 0.62, bore)], 32),
			solid('brake_cap', [(length * 0.9, bore), (length * 0.9, r), (length * 0.96, r), (length, r * 0.84), (length, bore)], 32)]
		for a, b in ((0.22, 0.56), (0.60, 0.92)):
			for start in (math.pi / 4, math.pi * 5 / 4):
				ports.append(solid('brake_web', [(length * a, bore), (length * a, r), (length * b, r), (length * b, bore)], 14,
					start, math.pi / 2))
		for ob in ports:
			ob.data.transform(turn)
		made += ports
	if 'shield' in R:
		# A half sleeve over the barrel: full bands, and between them three ribs that leave two rows of long slots.
		back, front, z, inner, outer = R['shield']
		park = steel.copy()
		park.name = 'fittings_parkerised'
		bsdf = next(n for n in park.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
		bsdf.inputs['Base Color'].default_value = (0.04, 0.042, 0.041, 1.0)
		bsdf.inputs['Metallic'].default_value = 0.7
		bsdf.inputs['Roughness'].default_value = 0.56
		turn = Matrix.Translation((0.0, back, z)) @ Matrix.Rotation(math.pi / 2, 4, 'Z')
		slots, band = 6, 0.09
		step = (front - back - band) / slots
		parts = []
		for i in range(slots + 1):
			a = i * step
			parts.append(solid('shield_band', [(a, inner), (a, outer), (a + band, outer), (a + band, inner)], 24, -0.2, math.pi + 0.4))
			if i < slots:
				for start, sweep in ((-0.2, 0.55), (math.pi / 2 - 0.24, 0.48), (math.pi - 0.35, 0.55)):
					parts.append(solid('shield_rib', [(a + band, inner), (a + band, outer), (a + step, outer), (a + step, inner)], 8, start, sweep))
		for ob in parts:
			ob.data.transform(turn)
			ob.data.materials.append(park)
			ob.select_set(False)
	for ob in made:
		ob.data.materials.append(steel)
		ob.select_set(False)
	return made + (parts if 'shield' in R else [])


def repaint(objects, colour, rough):
	"""Gives `objects` one plain grained paint in place of their colour and surface textures, keeping the normal map."""
	rng = np.random.default_rng(7)
	coarse = np.repeat(np.repeat(rng.random((128, 128)), 4, 0), 4, 1)
	grain = (0.92 + 0.1 * coarse + 0.06 * rng.random((512, 512))).astype(np.float32)
	rgba = np.ones((512, 512, 4), dtype=np.float32)
	rgba[:, :, :3] = grain[:, :, None] * np.array(colour, dtype=np.float32)
	template = bpy.data.images.new('plain_box_baseColor', 512, 512, alpha=False)
	image = rewritten(template, rgba.ravel(), '_paint')
	done = {}
	for o in objects:
		for slot, source in enumerate(o.data.materials):
			if source not in done:
				mat = done[source] = source.copy()
				mat.name = 'box_paint'
				tree = mat.node_tree
				bsdf = next(n for n in tree.nodes if n.type == 'BSDF_PRINCIPLED')
				for name in ('Base Color', 'Metallic', 'Roughness'):
					for link in list(bsdf.inputs[name].links):
						tree.links.remove(link)
				tex = tree.nodes.new('ShaderNodeTexImage')
				tex.image = image
				tree.links.new(tex.outputs['Color'], bsdf.inputs['Base Color'])
				bsdf.inputs['Metallic'].default_value = 0.0
				bsdf.inputs['Roughness'].default_value = rough
			o.data.materials[slot] = done[source]
	return next(iter(done.values()))


def only(o, faces):
	copy = o.copy()
	copy.data = o.data.copy()
	bpy.context.scene.collection.objects.link(copy)
	bm = bmesh.new()
	bm.from_mesh(copy.data)
	bm.faces.ensure_lookup_table()
	bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.index not in faces], context='FACES')
	bm.to_mesh(copy.data)
	bm.free()
	return copy


def fold_bipod(ob, body):
	"""Each leg is brought in from its splay, then both swing back about their top hinge until they lie under the
	handguard. Gun frame: +Y is the muzzle, +Z up."""
	sides, small = [], []
	for faces in islands(ob.data, 1e-4):
		ids = {v for f in faces for v in ob.data.polygons[f].vertices}
		verts = [ob.data.vertices[i] for i in ids]
		(sides if max(v.co.z for v in verts) - min(v.co.z for v in verts) > 0.1 else small).append(verts)
	hinge_z = max(v.co.z for v in ob.data.vertices) - 0.008
	# A foot or catch that hangs as its own piece rides the leg nearest to it.
	for piece in small:
		if max(v.co.z for v in piece) < hinge_z - 0.04:
			mid = sum((v.co for v in piece), Vector()) / len(piece)
			min(sides, key=lambda leg: min((v.co - mid).length for v in leg)).extend(piece)
	for verts in sides:
		low = min(v.co.z for v in verts)
		top = [v.co for v in verts if v.co.z > hinge_z - 0.02]
		foot = [v.co for v in verts if v.co.z < low + 0.02]
		at = sum(top, Vector()) / len(top)
		to = sum(foot, Vector()) / len(foot)
		side = 1.0 if to.x > at.x else -1.0
		# About +Y, a positive angle takes a hanging leg toward -X.
		splay = math.atan2(to.x - (at.x + side * 0.012), at.z - to.z)
		turn = Matrix.Translation(at) @ Matrix.Rotation(splay, 4, 'Y') @ Matrix.Translation(-at)
		for v in verts:
			v.co = turn @ v.co
	hinge = Vector((0.0, sum(v.co.y for v in ob.data.vertices if v.co.z > hinge_z) / max(1, sum(v.co.z > hinge_z for v in ob.data.vertices)), hinge_z))
	swing = Matrix.Translation(hinge) @ Matrix.Rotation(-math.pi / 2, 4, 'X') @ Matrix.Translation(-hinge)
	leg_verts = {v.index for verts in sides for v in verts}
	for v in ob.data.vertices:
		if v.index in leg_verts:
			v.co = swing @ v.co
	# Seat the folded legs just under the handguard they cross.
	legs = [ob.data.vertices[i].co for i in leg_verts]
	span = (min(c.y for c in legs) + 0.04, max(c.y for c in legs) - 0.04)
	under = [v.co.z for o in body for v in o.data.vertices if span[0] < v.co.y < hinge.y - 0.04 and abs(v.co.x) < 0.03]
	drop = min(0.0, min(under) - max(c.z for c in legs if c.y < hinge.y - 0.04)) if under else 0.0
	for i in leg_verts:
		if ob.data.vertices[i].co.y < hinge.y - 0.02:
			ob.data.vertices[i].co.z += drop
	ob.data.update()
	print('FOLD legs', len(sides), 'drop', round(drop, 4))


def bake(parts, finish, detail, own=False):
	"""One new atlas over every part, then base colour, roughness/metal and normal baked into it."""
	scene = bpy.context.scene
	scene.render.engine = 'CYCLES'
	scene.cycles.samples = 8
	scene.render.bake.margin = 8
	for ob in parts:
		me = ob.data
		old = me.uv_layers.active.name if me.uv_layers else ''
		kind = me.attributes.new('finish', 'FLOAT', 'FACE')
		for p in me.polygons:
			c = p.center
			for name, lo, hi in finish:
				if all(lo[i] <= c[i] <= hi[i] for i in range(3)):
					kind.data[p.index].value = {'steel': 1.0, 'polymer': 2.0}[name]
					break
			if own and me.materials[p.material_index].name.startswith('polymer'):
				kind.data[p.index].value = 2.0
		me.uv_layers.new(name='atlas')
		me.uv_layers.active = me.uv_layers['atlas']
		for slot in ob.material_slots:
			if not slot.material.get('old_uv'):
				slot.material['old_uv'] = old
	bpy.ops.object.select_all(action='DESELECT')
	for ob in parts:
		ob.select_set(True)
	bpy.context.view_layer.objects.active = parts[0]
	bpy.ops.object.mode_set(mode='EDIT')
	bpy.ops.mesh.select_all(action='SELECT')
	bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.0015)
	bpy.ops.object.mode_set(mode='OBJECT')

	images = {}
	for name, space in (('albedo', 'sRGB'), ('orm', 'Non-Color'), ('normal', 'Non-Color')):
		img = bpy.data.images.new(args[0] + '_' + name, TEX, TEX, alpha=False)
		img.colorspace_settings.name = space
		images[name] = img

	materials = list({slot.material for ob in parts for slot in ob.material_slots})
	wiring = {}
	for m in materials:
		t = m.node_tree
		colour = next(n for n in t.nodes if n.type == 'BSDF_PRINCIPLED').inputs['Base Color']
		source = colour.links[0].from_node if colour.links else None
		flat = tuple(colour.default_value)
		image = source.image if source is not None and source.type == 'TEX_IMAGE' else None
		mr_image = normal_image = None
		if own:
			bsdf_own = next(n for n in t.nodes if n.type == 'BSDF_PRINCIPLED').inputs
			own_metal, own_rough = bsdf_own['Metallic'].default_value, bsdf_own['Roughness'].default_value
		if detail:
			bsdf_in = next(n for n in t.nodes if n.type == 'BSDF_PRINCIPLED').inputs
			if bsdf_in['Roughness'].links:
				mr_image = bsdf_in['Roughness'].links[0].from_node.inputs[0].links[0].from_node.image
			if bsdf_in['Normal'].links:
				normal_image = bsdf_in['Normal'].links[0].from_node.inputs['Color'].links[0].from_node.image
		t.nodes.clear()

		def node(kind, **props):
			n = t.nodes.new(kind)
			for k, v in props.items():
				setattr(n, k, v)
			return n

		def put(socket, value):
			if isinstance(value, bpy.types.NodeSocket):
				t.links.new(value, socket)
			else:
				socket.default_value = value

		def math_(op, a, b=0.0, clamp=False):
			n = node('ShaderNodeMath', operation=op, use_clamp=clamp)
			put(n.inputs[0], a)
			put(n.inputs[1], b)
			return n.outputs[0]

		def add(*terms):
			out = terms[0]
			for term in terms[1:]:
				out = math_('ADD', out, term)
			return out

		def mul(a, b, clamp=False):
			return math_('MULTIPLY', a, b, clamp)

		def step(value, at, hardness):
			return mul(math_('SUBTRACT', value, at), hardness, True)

		def mix(a, b, f):
			n = node('ShaderNodeMix', data_type='RGBA')
			put(n.inputs[0], f)
			put(n.inputs[6], a)
			put(n.inputs[7], b)
			return n.outputs[2]

		base = flat
		if image is not None:
			tex = node('ShaderNodeTexImage', image=image)
			put(tex.inputs['Vector'], node('ShaderNodeUVMap', uv_map=m['old_uv']).outputs[0])
			base = tex.outputs['Color']
		geo = node('ShaderNodeNewGeometry')

		def noise(scale, stretch=(1.0, 1.0, 1.0), detail=3.0):
			v = node('ShaderNodeVectorMath', operation='MULTIPLY')
			put(v.inputs[0], geo.outputs['Position'])
			v.inputs[1].default_value = tuple(scale * s for s in stretch)
			n = node('ShaderNodeTexNoise')
			put(n.inputs['Vector'], v.outputs[0])
			n.inputs['Scale'].default_value = 1.0
			n.inputs['Detail'].default_value = detail
			return n.outputs['Fac']

		kind = node('ShaderNodeAttribute', attribute_name='finish').outputs['Fac']
		steel = math_('COMPARE', kind, 1.0)
		steel.node.inputs[2].default_value = 0.1
		polymer = math_('COMPARE', kind, 2.0)
		polymer.node.inputs[2].default_value = 0.1
		bevel = node('ShaderNodeBevel', samples=6)
		bevel.inputs['Radius'].default_value = 0.0012
		dot = node('ShaderNodeVectorMath', operation='DOT_PRODUCT')
		put(dot.inputs[0], bevel.outputs[0])
		put(dot.inputs[1], geo.outputs['Normal'])
		edge = mul(math_('SUBTRACT', 1.0, dot.outputs['Value']), 14.0, True)
		chips = step(noise(130.0, detail=6.0), 0.47, 9.0)
		scratch = mul(step(noise(1.0, (900.0, 45.0, 900.0), 1.0), 0.70, 14.0), step(noise(14.0), 0.55, 8.0))
		wear = math_('MAXIMUM', mul(edge, chips), mul(scratch, 0.6))
		grain = math_('SUBTRACT', noise(1400.0, detail=2.0), 0.5)
		blotch = math_('SUBTRACT', noise(22.0, detail=5.0), 0.5)

		scaled = node('ShaderNodeVectorMath', operation='SCALE')
		# Bare steel parts (barrel, brake, bolt, trigger) are blacked whatever the coat's colour is.
		put(scaled.inputs[0], mix(base, (0.035, 0.035, 0.037, 1.0), steel))
		put(scaled.inputs['Scale'], add(1.0, mul(grain, 0.35), mul(blotch, 0.45)))
		bare = mix((0.30, 0.28, 0.26, 1.0), (0.09, 0.09, 0.09, 1.0), polymer)
		albedo = mix(scaled.outputs[0], bare, wear)
		rough = math_('ADD', add(0.54, mul(steel, -0.14), mul(polymer, 0.14), mul(blotch, 0.35), mul(grain, 0.2)),
			mul(wear, -0.22), True)
		metal = mul(add(0.2, mul(steel, 0.65), mul(wear, 0.7)), math_('SUBTRACT', 1.0, polymer), True)
		orm = node('ShaderNodeCombineColor')
		put(orm.inputs[0], 1.0)
		put(orm.inputs[1], rough)
		put(orm.inputs[2], metal)

		surface = bevel.outputs[0]
		if detail:
			# The source's own maps carry its shape and finish; only the fine grain, scratches and wear are added.
			def sampled(img):
				tex = node('ShaderNodeTexImage', image=img)
				put(tex.inputs['Vector'], node('ShaderNodeUVMap', uv_map=m['old_uv']).outputs[0])
				return tex.outputs['Color']

			src = node('ShaderNodeSeparateColor')
			put(src.inputs['Color'], sampled(mr_image) if mr_image else (1.0, 0.6, 0.0, 1.0))
			is_metal = src.outputs['Blue']
			# A built part has a plain colour, four floats where the vector input takes three.
			put(scaled.inputs[0], base if isinstance(base, bpy.types.NodeSocket) else base[:3])
			put(scaled.inputs['Scale'], add(1.0, mul(grain, 0.22), mul(blotch, 0.25)))
			albedo = mix(scaled.outputs[0], mix((0.09, 0.085, 0.08, 1.0), (0.30, 0.28, 0.26, 1.0), is_metal), mul(wear, 0.8))
			rough = math_('ADD', add(src.outputs['Green'], mul(blotch, 0.2), mul(grain, 0.14)), mul(wear, -0.2), True)
			put(orm.inputs[1], rough)
			put(orm.inputs[2], is_metal)
			if normal_image:
				mapped = node('ShaderNodeNormalMap', uv_map=m['old_uv'])
				put(mapped.inputs['Color'], sampled(normal_image))
				surface = mapped.outputs[0]
		if own:
			# An own mesh says what each face is made of; only grain and edge wear are added. Metal wears to bare steel.
			is_metal = own_metal > 0.3
			put(scaled.inputs[0], base[:3])
			put(scaled.inputs['Scale'], add(1.0, mul(grain, 0.22), mul(blotch, 0.3)))
			worn = (0.30, 0.28, 0.26, 1.0) if is_metal else tuple(min(1.0, c * 1.7 + 0.02) for c in base[:3]) + (1.0,)
			albedo = mix(scaled.outputs[0], worn, mul(wear, 0.85 if is_metal else 0.6))
			put(orm.inputs[1], math_('ADD', add(own_rough, mul(blotch, 0.22), mul(grain, 0.14)), mul(wear, -0.2 if is_metal else -0.08), True))
			put(orm.inputs[2], math_('ADD', own_metal, mul(wear, 0.6 if is_metal else 0.0), True))
		bump = node('ShaderNodeBump')
		bump.inputs['Strength'].default_value = 0.55
		bump.inputs['Distance'].default_value = 0.0006
		put(bump.inputs['Height'], add(mul(grain, add(0.35, mul(polymer, 0.65))), mul(wear, -0.6)))
		put(bump.inputs['Normal'], surface)
		lit = node('ShaderNodeBsdfPrincipled')
		put(lit.inputs['Normal'], bump.outputs[0])
		wiring[m] = (albedo, orm.outputs[0], node('ShaderNodeEmission'), lit, node('ShaderNodeOutputMaterial'),
			node('ShaderNodeTexImage'))

	for pass_name in ('albedo', 'orm', 'normal'):
		for m in materials:
			t = m.node_tree
			albedo, orm, emit, lit, out, target = wiring[m]
			if pass_name == 'normal':
				t.links.new(lit.outputs[0], out.inputs['Surface'])
			else:
				t.links.new(albedo if pass_name == 'albedo' else orm, emit.inputs['Color'])
				t.links.new(emit.outputs[0], out.inputs['Surface'])
			target.image = images[pass_name]
			t.nodes.active = target
		bpy.ops.object.bake(type='NORMAL' if pass_name == 'normal' else 'EMIT')
		images[pass_name].pack()
		print('BAKED', pass_name, TEX, flush=True)

	done = bpy.data.materials.new(args[0])
	done.use_nodes = True
	t = done.node_tree
	bsdf = next(n for n in t.nodes if n.type == 'BSDF_PRINCIPLED')
	tex = {name: t.nodes.new('ShaderNodeTexImage') for name in images}
	for name, n in tex.items():
		n.image = images[name]
	split = t.nodes.new('ShaderNodeSeparateColor')
	normal = t.nodes.new('ShaderNodeNormalMap')
	t.links.new(tex['albedo'].outputs['Color'], bsdf.inputs['Base Color'])
	t.links.new(tex['orm'].outputs['Color'], split.inputs['Color'])
	t.links.new(split.outputs['Green'], bsdf.inputs['Roughness'])
	t.links.new(split.outputs['Blue'], bsdf.inputs['Metallic'])
	t.links.new(tex['normal'].outputs['Color'], normal.inputs['Color'])
	t.links.new(normal.outputs[0], bsdf.inputs['Normal'])
	for ob in parts:
		me = ob.data
		me.materials.clear()
		me.materials.append(done)
		for p in me.polygons:
			p.material_index = 0
		for name in [layer.name for layer in me.uv_layers if layer.name != 'atlas']:
			me.uv_layers.remove(me.uv_layers[name])
		me.attributes.remove(me.attributes['finish'])


def unmirror(parts, lo, hi):
	"""Make lettering the source mirrored onto the left side read again: inside the (y, z) box, the left side's baked
	colour and roughness/metal are taken from the right side at the mirrored y."""
	step, centre = 0.00025, (lo[0] + hi[0]) * 0.5
	for name in ('albedo', 'orm'):
		img = bpy.data.images[args[0] + '_' + name]
		px = np.empty(TEX * TEX * 4, dtype=np.float32)
		img.pixels.foreach_get(px)
		view = px.reshape(TEX, TEX, 4)
		grid, left = {}, []
		for ob in parts:
			me = ob.data
			me.calc_loop_triangles()
			uvs = me.uv_layers['atlas'].uv
			for tri in me.loop_triangles:
				side = tri.normal.x
				pos = np.array([me.vertices[i].co for i in tri.vertices])
				if abs(side) < 0.3 or side * pos[:, 0].mean() < 0:
					continue
				if pos[:, 1].max() < lo[0] or pos[:, 1].min() > hi[0] or pos[:, 2].max() < lo[1] or pos[:, 2].min() > hi[1]:
					continue
				uv = np.array([uvs[i].vector for i in tri.loops]) * TEX - 0.5
				edge = np.array([uv[1] - uv[0], uv[2] - uv[0]]).T
				if abs(np.linalg.det(edge)) < 1e-6:
					continue
				a = np.maximum(np.floor(uv.min(axis=0)).astype(int) - 1, 0)
				b = np.minimum(np.ceil(uv.max(axis=0)).astype(int) + 1, TEX - 1)
				u, v = np.meshgrid(np.arange(a[0], b[0] + 1), np.arange(a[1], b[1] + 1))
				w = np.linalg.solve(edge, np.stack([u.ravel() - uv[0][0], v.ravel() - uv[0][1]]))
				inside = (w[0] >= -0.02) & (w[1] >= -0.02) & (w[0] + w[1] <= 1.02)
				at = pos[0] + w.T[inside] @ np.array([pos[1] - pos[0], pos[2] - pos[0]])
				keep = (at[:, 1] >= lo[0]) & (at[:, 1] <= hi[0]) & (at[:, 2] >= lo[1]) & (at[:, 2] <= hi[1])
				for (x, y, z), tu, tv in zip(at[keep], u.ravel()[inside][keep], v.ravel()[inside][keep]):
					if side > 0:
						cell = (int((z - lo[1]) / step), int((y - lo[0]) / step))
						if cell not in grid or x > grid[cell][0]:
							grid[cell] = (x, view[tv, tu].copy())
					else:
						left.append((tv, tu, int((z - lo[1]) / step), int((2 * centre - y - lo[0]) / step)))
		done = 0
		for tv, tu, row, col in left:
			near = next((grid[c] for c in ((row, col), (row, col + 1), (row, col - 1), (row + 1, col), (row - 1, col),
				(row + 1, col + 1), (row - 1, col - 1)) if c in grid), None)
			if near is not None:
				view[tv, tu] = near[1]
				done += 1
		img.pixels.foreach_set(px)
		img.pack()
		print('UNMIRROR', name, done, 'of', len(left), 'right cells', len(grid))


def rewritten(img, px, suffix):
	"""A new image holding `px`: the exporter writes the imported file's bytes for one edited in place."""
	new = bpy.data.images.new(img.name.rsplit('.', 1)[0] + suffix, img.size[0], img.size[1], alpha=False)
	new.colorspace_settings.name = img.colorspace_settings.name
	new.pixels.foreach_set(px)
	# Saved and reloaded: the exporter cannot copy a generated image that was only packed.
	new.filepath_raw, new.file_format = f'{OUT.rsplit("/", 1)[0]}/{new.name}.png', 'PNG'
	new.save()
	new.source = 'FILE'
	return new


def paint(prefixes, colour, metal):
	"""Recolour the objects named by `prefixes`, on copies of their materials, keeping the source's light and dark."""
	done = {}
	for o in [o for o in meshes if o.name.startswith(tuple(prefixes))]:
		for slot, source in enumerate(o.data.materials):
			if source not in done:
				mat = done[source] = source.copy()
				mat.name = source.name + '_paint'
				flat = next((n.inputs['Base Color'] for n in mat.node_tree.nodes if n.type == 'BSDF_PRINCIPLED'), None)
				if flat is not None and not flat.links:
					flat.default_value = (*colour, 1.0)
				for n in [n for n in mat.node_tree.nodes if n.type == 'TEX_IMAGE']:
					base, orm = 'baseColor' in n.image.name, 'metallicRoughness' in n.image.name
					if not base and not orm:
						continue
					px = np.empty(n.image.size[0] * n.image.size[1] * 4, dtype=np.float32)
					n.image.pixels.foreach_get(px)
					rgb = px.reshape(-1, 4)[:, :3]
					if base:
						light = rgb.mean(axis=1)
						shade = np.clip((light / max(float(np.median(light)), 0.01)) ** 0.45, 0.45, 1.6)
						rgb[:] = np.clip(shade[:, None] * np.array(colour, dtype=np.float32), 0.0, 1.0)
					else:
						rgb[:, 2] *= metal
					n.image = rewritten(n.image, px, '_paint')
			o.data.materials[slot] = done[source]
	print('PAINT', [m.name for m in done.values()])


if 'pitch' in R:
	for o in meshes:
		o.data.transform(Matrix.Rotation(math.radians(R['pitch']), 4, 'Y'))
if 'opaque' in R:
	for m in bpy.data.materials:
		if not m.use_nodes:
			continue
		m.blend_method = 'OPAQUE'
		for n in m.node_tree.nodes:
			if n.type == 'BSDF_PRINCIPLED':
				for name in ('Alpha', 'Emission Color', 'Transmission Weight'):
					for link in list(n.inputs[name].links):
						m.node_tree.links.remove(link)
				n.inputs['Alpha'].default_value = 1.0
				n.inputs['Emission Strength'].default_value = 0.0
				n.inputs['Transmission Weight'].default_value = 0.0
if 'paint' in R:
	paint(*R['paint'])

# An emissive map never draws above its own texture's light (a source's 1.5 glows the whole gun).
for m in bpy.data.materials:
	if m.use_nodes:
		for n in m.node_tree.nodes:
			if n.type == 'BSDF_PRINCIPLED':
				n.inputs['Emission Strength'].default_value = min(n.inputs['Emission Strength'].default_value, 1.0)

groups = {}
for o in meshes:
	part = next((node for node, prefixes in R.get('parts', {}).items() if o.name.startswith(tuple(prefixes))), None)
	if part is not None:
		groups.setdefault(part, []).append(o)
		continue
	# From the vertices: `o.dimensions` still holds the bounds from before the transform was baked in.
	size = max(max(v.co[i] for v in o.data.vertices) - min(v.co[i] for v in o.data.vertices) for i in range(3))
	by_node = {}
	for faces in islands(o.data, max(size, 1e-6) * 2e-5):
		node = box_node(o.data, faces)
		for name, some in (cut_node(o.data, faces) if node == 'body' else {node: faces}).items():
			by_node.setdefault(name, set()).update(some)
	for node, faces in by_node.items():
		groups.setdefault(node, []).append(only(o, faces))
	bpy.data.objects.remove(o, do_unlink=True)
for o in groups.pop('drop', []):
	bpy.data.objects.remove(o, do_unlink=True)
for o in [o for o in bpy.data.objects if o.type != 'MESH']:
	bpy.data.objects.remove(o, do_unlink=True)

axis = R['muzzle']
turn = {'-Y': Matrix.Rotation(math.pi, 4, 'Z'), '+Y': Matrix.Identity(4), '-X': Matrix.Rotation(-math.pi / 2, 4, 'Z'),
	'+X': Matrix.Rotation(math.pi / 2, 4, 'Z')}[axis]
ax = 1 if axis.endswith('Y') else 0
kept = [v.co[ax] for objs in groups.values() for o in objs for v in o.data.vertices]
scale = R.get('scale') or R['length'] / (max(kept) - min(kept))
if 'raise' in R:
	# Vertices inside the box move up; the faces that cross its floor stretch with them.
	lo, hi, up = R['raise']
	for o in groups['body']:
		for v in o.data.vertices:
			if all(lo[i] <= v.co[i] <= hi[i] for i in range(3)):
				v.co.z += up
for ob in fittings():
	groups.setdefault('body', []).append(ob)
for profile, half in R.get('prisms', []):
	ob = prism(profile, half)
	ob.data.uv_layers.new(name=groups['body'][0].data.uv_layers[0].name)
	groups['body'].append(ob)
if 'repaint' in R:
	node, colour, rough = R['repaint']
	paint_on = repaint(groups[node], colour, rough)
	for lo, hi in R.get('ribs', []):
		rib = block('rib', lo, hi)
		rib.data.materials.append(paint_on)
		# block() leaves no UVs; a planar one keeps the paint's grain on it.
		uv = rib.data.uv_layers.new(name=groups[node][0].data.uv_layers[0].name)
		for i, loop in enumerate(rib.data.loops):
			co = rib.data.vertices[loop.vertex_index].co
			uv.data[i].uv = (co.y * 4.0, co.z * 4.0)
		rib.select_set(False)
		groups[node].append(rib)
for node, lo, hi, lean in R.get('blocks', []):
	ob = block('added', lo, hi, bevel=(hi[1] - lo[1]) * 0.15)
	for v in ob.data.vertices:
		v.co.x += lean * (v.co.z - lo[2])
	steel = bpy.data.materials.new('added_steel')
	steel.use_nodes = True
	bsdf = next(n for n in steel.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
	bsdf.inputs['Base Color'].default_value = (0.016, 0.016, 0.018, 1.0)
	bsdf.inputs['Metallic'].default_value = 0.7
	bsdf.inputs['Roughness'].default_value = 0.45
	ob.data.materials.append(steel)
	ob.data.uv_layers.new(name=groups[node][0].data.uv_layers[0].name)
	ob.select_set(False)
	groups.setdefault(node, []).append(ob)
# Ribbed hand grips hanging from `top` (source coords), for a source that lacks them.
for top, length, radius in R.get('grips', []):
	rings = [(0.0, radius * 0.05), (0.0, radius * 1.12), (length * 0.07, radius * 1.12), (length * 0.09, radius * 0.9)]
	for i in range(7):
		a = length * (0.14 + i * 0.105)
		rings += [(a, radius * 0.9), (a + length * 0.015, radius), (a + length * 0.075, radius), (a + length * 0.09, radius * 0.9)]
	rings += [(length * 0.9, radius * 0.9), (length * 0.92, radius * 1.15), (length, radius * 1.05), (length, radius * 0.05)]
	ob = solid('grip', rings, 24)
	ob.data.transform(Matrix.Translation(Vector(top)) @ Matrix.Rotation(math.pi / 2, 4, 'Y'))
	rubber = bpy.data.materials.new('grip_rubber')
	rubber.use_nodes = True
	bsdf = next(n for n in rubber.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
	bsdf.inputs['Base Color'].default_value = (0.012, 0.012, 0.013, 1.0)
	bsdf.inputs['Metallic'].default_value = 0.0
	bsdf.inputs['Roughness'].default_value = 0.7
	ob.data.materials.append(rubber)
	ob.data.uv_layers.new(name=groups['body'][0].data.uv_layers[0].name)
	ob.select_set(False)
	groups['body'].append(ob)
to_gun = Matrix.Scale(scale, 4) @ turn @ Matrix.Translation(-Vector(R['grip']))
mirror = R.get('mirror', False)
if mirror:
	to_gun = Matrix.Diagonal((-1.0, 1.0, 1.0, 1.0)) @ to_gun

# The view runtime swings a belt gun's cover by the surface whose material is `feed_cover` (view/aw_feed_cover.gd).
if R.get('lid'):
	lids = {}
	for o in groups['cover']:
		for slot, source in enumerate(o.data.materials):
			if source not in lids:
				lids[source] = source.copy()
				lids[source].name = 'feed_cover'
				print('LID', source.name, '->', lids[source].name)
			o.data.materials[slot] = lids[source]

root = bpy.data.objects.new(args[0], None)
bpy.context.scene.collection.objects.link(root)
for part, objs in sorted(groups.items()):
	bpy.ops.object.select_all(action='DESELECT')
	for o in objs:
		o.select_set(True)
	bpy.context.view_layer.objects.active = objs[0]
	if len(objs) > 1:
		bpy.ops.object.join()
	ob = bpy.context.view_layer.objects.active
	ob.name = ob.data.name = part
	ob.data.transform(to_gun)
	if mirror:
		ob.data.flip_normals()
		for layer in ob.data.uv_layers:
			for d in layer.uv:
				d.vector.x = 1.0 - d.vector.x
	ob.parent = root
	if part == R.get('fold'):
		# Parts are joined in name order, so `body` is already in the gun frame. `bipod` would be swung a second time by the
		# carried-model fold, and `bipod_*` names are stripped by add_sights.py.
		fold_bipod(ob, [o for o in root.children if o.name == 'body'])
		ob.name = ob.data.name = 'folded_bipod'
	vs = [v.co for v in ob.data.vertices]
	print('NODE', part, 'tris', sum(len(p.vertices) - 2 for p in ob.data.polygons),
		'bounds', [round(min(v[i] for v in vs), 3) for i in range(3)], [round(max(v[i] for v in vs), 3) for i in range(3)])

# A tinted texture is a new image: the exporter writes the imported file's bytes for one edited in place.
for prefix, (mult, metal) in R.get('tint', {}).items():
	for img in [i for i in bpy.data.images if i.name.startswith(prefix) and '_tint' not in i.name and i.users]:
		kind = img.name[len(prefix):]
		if 'baseColor' not in kind and 'metallicRoughness' not in kind:
			continue
		px = np.empty(img.size[0] * img.size[1] * 4, dtype=np.float32)
		img.pixels.foreach_get(px)
		px.reshape(-1, 4)[:, :3] *= mult if 'baseColor' in kind else (1.0, 1.0, metal)
		# No suffix: the exporter names the image after this file, and the importer's extracted files and their originals
		# must keep the source's names.
		new = rewritten(img, px, '')
		for m in bpy.data.materials:
			for n in m.node_tree.nodes if m.use_nodes else []:
				if n.type == 'TEX_IMAGE' and n.image == img:
					n.image = new
		bpy.data.images.remove(img)
		print('TINT', new.name)

normals = set()
for m in bpy.data.materials:
	if m.use_nodes:
		for n in m.node_tree.nodes:
			if n.type == 'NORMAL_MAP':
				for link in n.inputs['Color'].links:
					if link.from_node.type == 'TEX_IMAGE' and link.from_node.image:
						normals.add(link.from_node.image.name)
for img in bpy.data.images:
	if img.size[0] == 0:
		continue
	if mirror:
		w, h = img.size
		a = np.empty(w * h * 4, np.float32)
		img.pixels.foreach_get(a)
		a = a.reshape(h, w, 4)[:, ::-1].copy()
		if img.name in normals:
			a[:, :, 0] = 1.0 - a[:, :, 0]
		img.pixels.foreach_set(a.ravel())
		img.update()
	if max(img.size) > TEX:
		img.scale(*(int(v * TEX / max(img.size)) for v in img.size))
	print('IMAGE', img.name, tuple(img.size), 'normal' if img.name in normals else '')
	img.pack()
if R.get('bake'):
	# The finish boxes, moved into the gun's frame with the parts.
	finish = []
	for name, lo, hi in R.get('finish', []):
		a, b = to_gun @ Vector(lo), to_gun @ Vector(hi)
		finish.append((name, [min(a[i], b[i]) for i in range(3)], [max(a[i], b[i]) for i in range(3)]))
	bake(list(root.children), finish, R.get('detail', False), R.get('mat_finish', False))
	if 'unmirror' in R:
		unmirror(list(root.children), *R['unmirror'])

bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', export_image_format='JPEG', export_jpeg_quality=92,
	export_yup=True, export_apply=True)
print('WROTE', OUT)
