
import bpy
from mathutils import Vector
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath="/workspace/neo-royale-godot/assets/weapons/sniper_nova.glb")
for o in bpy.data.objects:
    print(o.name, o.type, o.parent, tuple(round(v,3) for v in o.location), tuple(round(v,3) for v in o.rotation_euler))
