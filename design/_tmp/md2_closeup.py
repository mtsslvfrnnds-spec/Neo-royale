
import bpy, sys, math
from mathutils import Vector
argv = sys.argv[sys.argv.index("--")+1:]
src, out, side = argv[0], argv[1], float(argv[2])
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
scene = bpy.context.scene
objs = [o for o in bpy.data.objects if o.type=="MESH"]
pts = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
mn = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
mx = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
ctr = (mn+mx)/2; size = max(mx-mn)
world = bpy.data.worlds.new("W"); scene.world = world; world.use_nodes=True
world.node_tree.nodes["Background"].inputs[0].default_value=(0.05,0.055,0.065,1)
world.node_tree.nodes["Background"].inputs[1].default_value=1.0
for name, loc, e in (("K", ctr+Vector((side*size, size*1.0, size*1.2)), 60*size*size), ("F", ctr+Vector((-side*size*1.2, size*0.6, size*0.3)), 25*size*size), ("R", ctr+Vector((0, -size*1.2, size)), 40*size*size)):
    ld = bpy.data.lights.new(name,"AREA"); ld.energy=e; ld.size=size*2
    lo = bpy.data.objects.new(name, ld); scene.collection.objects.link(lo); lo.location=loc
    lo.rotation_euler = (ctr-loc).to_track_quat("-Z","Y").to_euler()
cd = bpy.data.cameras.new("C"); cd.lens=60
cam = bpy.data.objects.new("C", cd); scene.collection.objects.link(cam)
cam.location = ctr + Vector((side*size*1.3, size*1.5, size*0.75))
cam.rotation_euler = (ctr-cam.location).to_track_quat("-Z","Y").to_euler()
scene.camera = cam
scene.render.engine="BLENDER_EEVEE_NEXT"; scene.eevee.taa_render_samples=32
scene.render.resolution_x=1000; scene.render.resolution_y=700
scene.render.filepath=out
bpy.ops.render.render(write_still=True)
