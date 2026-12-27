"""Weapon HUD icons from the baked models: assets/icons/<id>.png, 128 px, clear background, muzzle left and a little
towards the eye. Run: blender -b -P tools/render_icons.py -- addons/fc_weapons/assets <id>..."""
import bpy, sys
from mathutils import Vector

args = sys.argv[sys.argv.index('--') + 1:]
assets = args[0]
for name in args[1:]:
	bpy.ops.wm.read_factory_settings(use_empty=True)
	bpy.ops.import_scene.gltf(filepath=f'{assets}/models/{name}.glb')
	scene = bpy.context.scene
	pts = [o.matrix_world @ v.co for o in scene.objects if o.type == 'MESH' for v in o.data.vertices]
	cam = bpy.data.cameras.new('c')
	cam.type = 'ORTHO'
	co = bpy.data.objects.new('c', cam)
	scene.collection.objects.link(co)
	scene.camera = co
	to_eye = Vector((-1.0, 0.45, 0.22)).normalized()
	co.rotation_euler = (-to_eye).to_track_quat('-Z', 'Y').to_euler()
	inv = co.rotation_euler.to_matrix().inverted()
	seen = [inv @ p for p in pts]
	lo = Vector([min(p[i] for p in seen) for i in range(3)])
	hi = Vector([max(p[i] for p in seen) for i in range(3)])
	cam.ortho_scale = max(hi.x - lo.x, hi.y - lo.y) * 1.04
	co.location = co.rotation_euler.to_matrix() @ ((lo + hi) / 2) + to_eye * 4.0
	scene.render.engine = 'BLENDER_WORKBENCH'
	shading = scene.display.shading
	shading.light, shading.color_type, shading.show_cavity = 'STUDIO', 'TEXTURE', True
	scene.view_settings.view_transform = 'Standard'
	scene.render.film_transparent = True
	scene.render.image_settings.color_mode = 'RGBA'
	scene.render.resolution_x = scene.render.resolution_y = 128
	scene.render.filepath = f'{assets}/icons/{name}.png'
	bpy.ops.render.render(write_still=True)
	print('ICON', name)
