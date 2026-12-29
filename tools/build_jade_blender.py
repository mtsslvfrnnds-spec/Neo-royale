import bpy
import bmesh
import math
import os
from mathutils import Vector, Euler, Matrix

# ==============================================================================
# NEO ROYALE — JADE (PARAMÉDICA AVENTUREIRA) 3D MODEL, RIG, ANIMATION & RENDER
# ==============================================================================

OUT_GLB = "/workspace/neo-royale-godot/assets/characters/jade.glb"
OUT_FRONT = "/workspace/neo-royale-godot/previews/jade_3d_front.png"
OUT_BACK = "/workspace/neo-royale-godot/previews/jade_3d_back.png"

os.makedirs(os.path.dirname(OUT_GLB), exist_ok=True)
os.makedirs(os.path.dirname(OUT_FRONT), exist_ok=True)

# 1. Clear scene completely
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.fps = 24

def srgb(r, g, b):
    """Convert sRGB (0..1) to Blender linear RGB so colors match reference faithfully."""
    def conv(c):
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (conv(r), conv(g), conv(b))

def make_mat(name, srgb_col, roughness=0.58, metallic=0.0, emission=None, emission_strength=0.0):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*srgb(*srgb_col), 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if emission is not None and emission_strength > 0:
        bsdf.inputs["Emission Color"].default_value = (*srgb(*emission), 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat

# Palette sampled directly from jade-character-sheet.jpg (sRGB)
MAT_SKIN       = make_mat("Jade_Skin",       (0.99, 0.87, 0.79), roughness=0.62)
MAT_BLUSH      = make_mat("Jade_Blush",      (0.95, 0.62, 0.66), roughness=0.72)
MAT_HAIR       = make_mat("Jade_Hair",       (0.86, 0.90, 0.94), roughness=0.46)
MAT_EYE_DARK   = make_mat("Jade_EyeDark",    (0.18, 0.23, 0.30), roughness=0.18)
MAT_EYE_IRIS   = make_mat("Jade_EyeIris",    (0.42, 0.54, 0.65), roughness=0.22)
MAT_EYE_WHITE  = make_mat("Jade_EyeWhite",   (0.99, 0.99, 1.00), roughness=0.18, emission=(1,1,1), emission_strength=0.15)
MAT_MOUTH      = make_mat("Jade_Mouth",      (0.76, 0.40, 0.44), roughness=0.55)
MAT_WHITE      = make_mat("Jade_White",      (0.95, 0.96, 0.97), roughness=0.52)
MAT_TEAL       = make_mat("Jade_Teal",       (0.36, 0.74, 0.67), roughness=0.48)
MAT_TEAL_DARK  = make_mat("Jade_TealDark",   (0.24, 0.56, 0.51), roughness=0.55)
MAT_PINK       = make_mat("Jade_Pink",       (0.93, 0.55, 0.62), roughness=0.44)
MAT_RED_CROSS  = make_mat("Jade_RedCross",   (0.88, 0.34, 0.42), roughness=0.38)
MAT_STRAP      = make_mat("Jade_Strap",      (0.48, 0.36, 0.28), roughness=0.68)
MAT_METAL      = make_mat("Jade_Metal",      (0.75, 0.79, 0.83), roughness=0.30, metallic=0.55)
MAT_METAL_DARK = make_mat("Jade_MetalDark",  (0.36, 0.40, 0.45), roughness=0.38, metallic=0.60)
MAT_GAUGE_FACE = make_mat("Jade_GaugeFace",  (0.96, 0.95, 0.88), roughness=0.28, emission=(0.96, 0.95, 0.88), emission_strength=0.10)
MAT_GAUGE_GRN  = make_mat("Jade_GaugeGreen", (0.28, 0.78, 0.42), roughness=0.32)
MAT_GAUGE_YLW  = make_mat("Jade_GaugeYellow",(0.95, 0.78, 0.22), roughness=0.32)
MAT_GAUGE_RED  = make_mat("Jade_GaugeRed",   (0.90, 0.24, 0.24), roughness=0.32)
MAT_THRUST_GLOW= make_mat("Jade_ThrustGlow", (0.22, 0.86, 0.98), roughness=0.20, emission=(0.22, 0.86, 0.98), emission_strength=1.8)

jade_col = bpy.data.collections.new("Jade_Character")
scene.collection.children.link(jade_col)
parts = []

def register_part(obj, bone_name, mat=None, smooth=True):
    if obj.name not in jade_col.objects:
        jade_col.objects.link(obj)
    if obj.name in scene.collection.objects:
        scene.collection.objects.unlink(obj)
    if mat is not None:
        if len(obj.data.materials) == 0:
            obj.data.materials.append(mat)
        else:
            obj.data.materials[0] = mat
    if smooth and obj.type == 'MESH':
        for poly in obj.data.polygons:
            poly.use_smooth = True
    parts.append((obj, bone_name))
    return obj

def add_sphere(name, loc, scale, bone, mat, segs=22, rings=14, rot=(0,0,0)):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segs, ring_count=rings, radius=1.0, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = scale
    bpy.ops.object.transform_apply(scale=True)
    return register_part(obj, bone, mat)

def add_cylinder(name, loc, radius, depth, bone, mat, verts=22, rot=(0,0,0), scale=(1,1,1)):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=radius, depth=depth, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = scale
    bpy.ops.object.transform_apply(scale=True)
    return register_part(obj, bone, mat)

def add_cone(name, loc, r1, r2, depth, bone, mat, verts=22, rot=(0,0,0), scale=(1,1,1)):
    bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r1, radius2=r2, depth=depth, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = scale
    bpy.ops.object.transform_apply(scale=True)
    return register_part(obj, bone, mat)

def add_cube(name, loc, scale, bone, mat, rot=(0,0,0), bevel=0.0):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = scale
    bpy.ops.object.transform_apply(scale=True)
    if bevel > 0:
        mod = obj.modifiers.new("Bevel", 'BEVEL')
        mod.width = bevel
        mod.segments = 2
        bpy.ops.object.modifier_apply(modifier="Bevel")
    return register_part(obj, bone, mat)

def add_cross(name, loc, size, thickness, depth, bone, mat, rot=(0,0,0)):
    """Build a clean non-overlapping 3D medical cross (+ shape) with zero coplanar z-fighting."""
    bm = bmesh.new()
    arm_len = (size - thickness) * 0.5
    # Center vertical bar
    bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Diagonal((thickness, depth, size, 1.0)))
    # Left arm (non-overlapping)
    m_l = Matrix.Translation((-(thickness + arm_len) * 0.5, 0, 0)) @ Matrix.Diagonal((arm_len, depth, thickness, 1.0))
    bmesh.ops.create_cube(bm, size=1.0, matrix=m_l)
    # Right arm (non-overlapping)
    m_r = Matrix.Translation(((thickness + arm_len) * 0.5, 0, 0)) @ Matrix.Diagonal((arm_len, depth, thickness, 1.0))
    bmesh.ops.create_cube(bm, size=1.0, matrix=m_r)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    obj.location = loc
    obj.rotation_euler = rot
    return register_part(obj, bone, mat, smooth=False)

# ==============================================================================
# 2. BUILD JADE'S STYLIZED CHIBI ANIME GEOMETRY (Total height ~1.58m, faces -Y)
# ==============================================================================

# --- HEAD & FACE ---
add_sphere("Head_Base", (0, 0, 1.228), (0.184, 0.176, 0.178), "Head", MAT_SKIN, segs=32, rings=24)
for side, s in (("L", 1), ("R", -1)):
    add_sphere(f"Ear_{side}", (s * 0.176, 0.005, 1.215), (0.030, 0.024, 0.038), "Head", MAT_SKIN, segs=12, rings=10)

# Expressive large anime eyes (facing -Y)
for side, s in (("L", 1), ("R", -1)):
    ex = s * 0.070
    ey = -0.156
    ez = 1.222
    add_sphere(f"Eye_Sclera_{side}", (ex, ey + 0.006, ez), (0.048, 0.022, 0.052), "Head", MAT_EYE_WHITE, segs=18, rings=12, rot=(0, 0, s * -0.16))
    add_sphere(f"Eye_IrisOuter_{side}", (ex, ey - 0.003, ez), (0.039, 0.018, 0.046), "Head", MAT_EYE_DARK, segs=18, rings=12, rot=(0, 0, s * -0.16))
    add_sphere(f"Eye_IrisLight_{side}", (ex, ey - 0.008, ez - 0.012), (0.028, 0.014, 0.027), "Head", MAT_EYE_IRIS, segs=16, rings=10, rot=(0, 0, s * -0.16))
    add_sphere(f"Eye_Pupil_{side}", (ex, ey - 0.012, ez + 0.003), (0.016, 0.012, 0.019), "Head", MAT_EYE_DARK, segs=12, rings=8)
    add_sphere(f"Eye_ShineBig_{side}", (ex - 0.013, ey - 0.018, ez + 0.016), (0.012, 0.008, 0.013), "Head", MAT_EYE_WHITE, segs=10, rings=8)
    add_sphere(f"Eye_ShineSmall_{side}", (ex + 0.012, ey - 0.018, ez - 0.015), (0.006, 0.005, 0.006), "Head", MAT_EYE_WHITE, segs=8, rings=6)
    add_cube(f"Eyelash_{side}", (ex, ey - 0.005, ez + 0.048), (0.074, 0.018, 0.013), "Head", MAT_EYE_DARK, rot=(0, s * -0.10, s * -0.20), bevel=0.004)
    add_cube(f"Eyebrow_{side}", (ex, ey - 0.004, ez + 0.074), (0.052, 0.012, 0.008), "Head", MAT_EYE_DARK, rot=(0, s * -0.12, s * -0.18), bevel=0.003)
    add_sphere(f"Blush_{side}", (s * 0.106, -0.145, 1.170), (0.032, 0.012, 0.017), "Head", MAT_BLUSH, segs=12, rings=8, rot=(0, 0, s * -0.35))

# Tiny cute nose & smile
add_sphere("Nose", (0, -0.172, 1.196), (0.007, 0.007, 0.007), "Head", MAT_SKIN, segs=8, rings=6)
add_cube("Smile_Center", (0, -0.166, 1.156), (0.028, 0.010, 0.006), "Head", MAT_MOUTH, bevel=0.002)
for side, s in (("L", 1), ("R", -1)):
    add_cube(f"Smile_{side}", (s * 0.016, -0.163, 1.159), (0.014, 0.010, 0.005), "Head", MAT_MOUTH, rot=(0, s * 0.35, s * -0.15), bevel=0.002)

# --- FLUFFY WHITE BOB HAIR + BANGS + AHOGE ---
add_sphere("Hair_Crown", (0, 0.042, 1.298), (0.212, 0.186, 0.182), "Head", MAT_HAIR, segs=24, rings=16)
for idx, (ang, r_out, z_off, sx, sy, sz, tilt_x) in enumerate([
    (0.0,   0.178, 1.195, 0.125, 0.085, 0.152,  0.20),
    (0.55,  0.178, 1.195, 0.105, 0.085, 0.148,  0.18),
    (-0.55, 0.178, 1.195, 0.105, 0.085, 0.148,  0.18),
    (1.10,  0.178, 1.190, 0.095, 0.085, 0.152,  0.12),
    (-1.10, 0.178, 1.190, 0.095, 0.085, 0.152,  0.12),
    (1.58,  0.184, 1.180, 0.075, 0.080, 0.150,  0.05),
    (-1.58, 0.184, 1.180, 0.075, 0.080, 0.150,  0.05),
]):
    hx = math.sin(ang) * r_out
    hy = math.cos(ang) * r_out
    add_sphere(f"Hair_BackLock_{idx}", (hx, hy, z_off), (sx, sy, sz), "Head", MAT_HAIR, segs=14, rings=10, rot=(tilt_x, 0, -ang))

for side, s in (("L", 1), ("R", -1)):
    add_cone(f"Hair_SideFlick_{side}", (s * 0.222, -0.015, 1.125), 0.056, 0.010, 0.11, "Head", MAT_HAIR, verts=12, rot=(0.15, s * 0.65, 0))
    add_sphere(f"Hair_SideCheek_{side}", (s * 0.165, -0.095, 1.195), (0.052, 0.055, 0.115), "Head", MAT_HAIR, segs=14, rings=10, rot=(0.1, s * -0.15, s * -0.3))

# Front stylized bangs
for idx, (bx, by, bz, r1, h, ry) in enumerate([
    (0.0,   -0.182, 1.320, 0.050, 0.125,  0.0),
    (0.058, -0.174, 1.318, 0.046, 0.120,  0.18),
    (-0.058,-0.174, 1.318, 0.046, 0.120, -0.18),
    (0.116, -0.146, 1.308, 0.044, 0.132,  0.32),
    (-0.116,-0.146, 1.308, 0.044, 0.132, -0.32),
]):
    add_cone(f"Hair_Bang_{idx}", (bx, by, bz), r1, 0.008, h, "Head", MAT_HAIR, verts=12, rot=(math.pi - 0.16, ry, 0), scale=(1.0, 0.55, 1.0))

# Signature Ahoge cowlick
add_cone("Hair_Ahoge_Base", (0.012, -0.01, 1.480), 0.022, 0.012, 0.075, "Head", MAT_HAIR, verts=10, rot=(0.15, 0.45, 0))
add_cone("Hair_Ahoge_Tip",  (0.048, -0.018, 1.520), 0.014, 0.003, 0.065, "Head", MAT_HAIR, verts=10, rot=(0.25, 1.15, 0))

# --- NECK & TORSO / MEDIC TUNIC ---
add_cylinder("Neck", (0, 0, 1.055), 0.042, 0.075, "Neck", MAT_SKIN, verts=14)
add_cylinder("Collar_Teal", (0, 0, 1.028), 0.064, 0.042, "Chest", MAT_TEAL, verts=16)
# Pink medical cross at collar front
add_cross("Collar_Cross", (0, -0.088, 1.002), 0.048, 0.016, 0.014, "Chest", MAT_PINK)

# Upper torso
add_cone("Torso_Upper", (0, 0, 0.925), 0.105, 0.112, 0.185, "Chest", MAT_WHITE, verts=20, scale=(1.0, 0.80, 1.0))
add_cone("Torso_BackTeal", (0, 0.014, 0.925), 0.104, 0.111, 0.182, "Chest", MAT_TEAL, verts=20, scale=(1.03, 0.72, 1.0))
add_sphere("Chest_Badge", (0.046, -0.090, 0.955), (0.017, 0.009, 0.017), "Chest", MAT_PINK, segs=10, rings=8)

# Waist belt (pink band)
add_cylinder("Waist_Belt", (0, 0, 0.835), 0.116, 0.034, "Spine", MAT_PINK, verts=22, scale=(1.0, 0.84, 1.0))

# Flared medic skirt
add_cone("Skirt_Teal", (0, 0, 0.710), 0.215, 0.110, 0.235, "Hips", MAT_TEAL, verts=24, scale=(1.0, 0.86, 1.0))
add_cone("Skirt_WhiteHem", (0, 0, 0.596), 0.220, 0.210, 0.024, "Hips", MAT_WHITE, verts=24, scale=(1.0, 0.86, 1.0))
add_cube("Skirt_ApronFront", (0, -0.146, 0.705), (0.145, 0.024, 0.235), "Hips", MAT_WHITE, rot=(-0.27, 0, 0), bevel=0.008)
add_cube("Skirt_ApronTrimL", (0.073, -0.144, 0.705), (0.014, 0.026, 0.232), "Hips", MAT_PINK, rot=(-0.27, 0, 0.05), bevel=0.003)
add_cube("Skirt_ApronTrimR", (-0.073, -0.144, 0.705), (0.014, 0.026, 0.232), "Hips", MAT_PINK, rot=(-0.27, 0, -0.05), bevel=0.003)
add_sphere("Hips_Core", (0, 0, 0.745), (0.115, 0.095, 0.085), "Hips", MAT_TEAL_DARK, segs=16, rings=10)

# --- ARMS (Seamless A-pose sleeves angled cleanly along the arm vector!) ---
# Arm vector goes from Shoulder (s*0.132, 0, 0.985) to Hand (s*0.376, 0, 0.742)
# That is dx = +s*0.244, dz = -0.243 -> angle from -Z toward +s*X is rot_y = -s * 0.785 rad!
for side, s in (("L", 1), ("R", -1)):
    arm_rot_y = -s * (math.pi / 4.0)
    # Shoulder joint
    add_sphere(f"Shoulder_{side}", (s * 0.132, 0.0, 0.985), (0.044, 0.044, 0.044), f"UpperArm.{side}", MAT_TEAL, segs=14, rings=10)
    # Upper arm (white sleeve, from shoulder to elbow)
    add_cylinder(f"UpperArm_{side}", (s * 0.192, 0.0, 0.925), 0.036, 0.168, f"UpperArm.{side}", MAT_WHITE, verts=16, rot=(0, arm_rot_y, 0))
    # Elbow bridge sphere
    add_sphere(f"Elbow_{side}", (s * 0.248, 0.0, 0.869), (0.036, 0.036, 0.036), f"Forearm.{side}", MAT_WHITE, segs=12, rings=10)
    # Forearm (white flared sleeve: wider at wrist r1=0.046, narrower at elbow r2=0.035)
    add_cone(f"Forearm_{side}", (s * 0.296, 0.0, 0.821), 0.046, 0.035, 0.145, f"Forearm.{side}", MAT_WHITE, verts=16, rot=(0, arm_rot_y, 0))
    # Pink trim band & teal cuff near wrist
    add_cylinder(f"Cuff_Pink_{side}", (s * 0.332, 0.0, 0.785), 0.046, 0.014, f"Forearm.{side}", MAT_PINK, verts=16, rot=(0, arm_rot_y, 0))
    add_cylinder(f"Cuff_Teal_{side}", (s * 0.344, 0.0, 0.773), 0.048, 0.024, f"Forearm.{side}", MAT_TEAL, verts=16, rot=(0, arm_rot_y, 0))
    # Cute stylized hand + thumb
    add_sphere(f"Hand_{side}", (s * 0.376, 0.0, 0.742), (0.035, 0.026, 0.030), f"Forearm.{side}", MAT_SKIN, segs=12, rings=10)
    add_sphere(f"Thumb_{side}", (s * 0.365, -0.024, 0.752), (0.013, 0.013, 0.017), f"Forearm.{side}", MAT_SKIN, segs=8, rings=6)

# --- LEGS (TEAL LEGGINGS) & FLARED WHITE/PINK/TEAL BOOTS ---
for side, s in (("L", 1), ("R", -1)):
    lx = s * 0.088
    add_cylinder(f"Thigh_{side}", (lx, 0.0, 0.525), 0.052, 0.260, f"Thigh.{side}", MAT_TEAL, verts=16)
    add_sphere(f"Knee_{side}", (lx, 0.0, 0.395), (0.050, 0.050, 0.050), f"Thigh.{side}", MAT_TEAL, segs=14, rings=10)
    add_cone(f"Boot_Flare_{side}", (lx, 0.0, 0.215), 0.104, 0.054, 0.310, f"Shin.{side}", MAT_WHITE, verts=18, scale=(1.0, 1.05, 1.0))
    add_cone(f"Boot_PinkTrim_{side}", (lx, 0.0, 0.366), 0.064, 0.056, 0.032, f"Shin.{side}", MAT_PINK, verts=18)
    add_sphere(f"Boot_SidePetal_{side}", (lx + s * 0.075, 0.01, 0.115), (0.034, 0.044, 0.054), f"Shin.{side}", MAT_PINK, segs=12, rings=8)
    add_sphere(f"Boot_Foot_{side}", (lx, -0.042, 0.052), (0.068, 0.105, 0.048), f"Shin.{side}", MAT_WHITE, segs=16, rings=10)
    add_cylinder(f"Boot_Sole_{side}", (lx, -0.035, 0.018), 0.072, 0.034, f"Shin.{side}", MAT_TEAL, verts=16, scale=(0.98, 1.48, 1.0))

# ==============================================================================
# 3. SIGNATURE TWIN EMS JETPACK (Mounted on back, +Y side)
# ==============================================================================
for side, s in (("L", 1), ("R", -1)):
    add_cube(f"Strap_Top_{side}",   (s * 0.088,  0.005, 1.022), (0.026, 0.165, 0.018), "Chest", MAT_STRAP, rot=(0.08, 0, 0), bevel=0.004)
    add_cube(f"Strap_Front_{side}", (s * 0.088, -0.086, 0.928), (0.024, 0.016, 0.185), "Chest", MAT_STRAP, rot=(0.06, 0, 0), bevel=0.004)
    add_cube(f"Strap_Side_{side}",  (s * 0.108,  0.045, 0.875), (0.018, 0.145, 0.022), "Chest", MAT_STRAP, bevel=0.004)

add_cube("Jetpack_Bridge", (0.0, 0.148, 0.925), (0.145, 0.065, 0.135), "Jetpack", MAT_METAL_DARK, bevel=0.010)

for side, s in (("L", 1), ("R", -1)):
    px = s * 0.102
    py = 0.175
    pz = 0.935
    add_cylinder(f"Jetpack_Pod_{side}", (px, py, pz), 0.064, 0.215, "Jetpack", MAT_METAL, verts=22)
    add_sphere(f"Jetpack_CapTop_{side}", (px, py, pz + 0.108), (0.064, 0.064, 0.048), "Jetpack", MAT_METAL, segs=20, rings=12)
    add_sphere(f"Jetpack_CapBot_{side}", (px, py, pz - 0.105), (0.062, 0.062, 0.030), "Jetpack", MAT_METAL_DARK, segs=18, rings=10)
    add_cylinder(f"Jetpack_PinkBand_{side}", (px, py, pz - 0.048), 0.066, 0.028, "Jetpack", MAT_PINK, verts=22)
    add_cylinder(f"Jetpack_TopRing_{side}", (px, py, pz + 0.068), 0.066, 0.010, "Jetpack", MAT_METAL_DARK, verts=22)
    # Clean non-overlapping red medical cross on back of pod (+Y)
    add_cross(f"Jetpack_Cross_{side}", (px, py + 0.066, pz + 0.015), 0.056, 0.018, 0.012, "Jetpack", MAT_RED_CROSS)
    add_cone(f"Jetpack_Nozzle_{side}", (px, py, pz - 0.155), 0.058, 0.038, 0.075, "Jetpack", MAT_METAL_DARK, verts=20)
    add_cylinder(f"Jetpack_Glow_{side}", (px, py, pz - 0.188), 0.040, 0.014, "Jetpack", MAT_THRUST_GLOW, verts=16)

# Central Circular EMS Analog Gauge Dial
gx, gy, gz = 0.0, 0.215, 0.965
add_cylinder("Jetpack_GaugeBezel", (gx, gy, gz), 0.062, 0.036, "Jetpack", MAT_METAL_DARK, verts=24, rot=(math.pi/2, 0, 0))
add_cylinder("Jetpack_GaugeRim",   (gx, gy + 0.008, gz), 0.055, 0.026, "Jetpack", MAT_METAL, verts=24, rot=(math.pi/2, 0, 0))
add_cylinder("Jetpack_GaugeFace",  (gx, gy + 0.018, gz), 0.048, 0.010, "Jetpack", MAT_GAUGE_FACE, verts=24, rot=(math.pi/2, 0, 0))
add_cube("Gauge_ArcGreen",  (gx - 0.024, gy + 0.025, gz + 0.014), (0.018, 0.005, 0.010), "Jetpack", MAT_GAUGE_GRN, rot=(0, 0.6, 0))
add_cube("Gauge_ArcYellow", (gx,         gy + 0.025, gz + 0.026), (0.020, 0.005, 0.010), "Jetpack", MAT_GAUGE_YLW)
add_cube("Gauge_ArcRed",    (gx + 0.024, gy + 0.025, gz + 0.014), (0.018, 0.005, 0.010), "Jetpack", MAT_GAUGE_RED, rot=(0, -0.6, 0))
add_cube("Gauge_Needle", (gx + 0.010, gy + 0.028, gz + 0.008), (0.034, 0.005, 0.005), "Jetpack", MAT_GAUGE_RED, rot=(0, -0.65, 0))
add_sphere("Gauge_Pin",  (gx,         gy + 0.028, gz),         (0.008, 0.006, 0.008), "Jetpack", MAT_METAL_DARK, segs=10, rings=8)
add_cube("Gauge_EMSBar", (gx, gy + 0.025, gz - 0.018), (0.034, 0.004, 0.011), "Jetpack", MAT_METAL_DARK)

# ==============================================================================
# 4. CREATE HUMANOID ARMATURE & BIND ALL PARTS CLEANLY
# ==============================================================================
arm_data = bpy.data.armatures.new("Jade_Rig")
arm_obj = bpy.data.objects.new("Jade_Armature", arm_data)
jade_col.objects.link(arm_obj)
bpy.context.view_layer.objects.active = arm_obj
arm_obj.select_set(True)

bpy.ops.object.mode_set(mode='EDIT')
eb = arm_data.edit_bones

def add_bone(name, head, tail, parent_name=None, connect=False):
    b = eb.new(name)
    b.head = Vector(head)
    b.tail = Vector(tail)
    if parent_name:
        b.parent = eb[parent_name]
        b.use_connect = connect
    return b

add_bone("Root",       (0, 0, 0.00), (0, 0, 0.15))
add_bone("Hips",       (0, 0, 0.72), (0, 0, 0.82), "Root")
add_bone("Spine",      (0, 0, 0.82), (0, 0, 0.90), "Hips", True)
add_bone("Chest",      (0, 0, 0.90), (0, 0, 1.03), "Spine", True)
add_bone("Neck",       (0, 0, 1.03), (0, 0, 1.09), "Chest", True)
add_bone("Head",       (0, 0, 1.09), (0, 0, 1.44), "Neck", True)
add_bone("Jetpack",    (0, 0.14, 0.93), (0, 0.25, 0.93), "Chest")

for side, s in (("L", 1), ("R", -1)):
    add_bone(f"UpperArm.{side}", (s * 0.132, 0, 0.985), (s * 0.248, 0, 0.869), "Chest")
    add_bone(f"Forearm.{side}",  (s * 0.248, 0, 0.869), (s * 0.376, 0, 0.742), f"UpperArm.{side}", True)
    add_bone(f"Thigh.{side}",    (s * 0.088, 0, 0.655), (s * 0.088, 0, 0.395), "Hips")
    add_bone(f"Shin.{side}",     (s * 0.088, 0, 0.395), (s * 0.088, 0, 0.020), f"Thigh.{side}", True)

bpy.ops.object.mode_set(mode='OBJECT')

for obj, bname in parts:
    vg = obj.vertex_groups.new(name=bname)
    vg.add([v.index for v in obj.data.vertices], 1.0, 'REPLACE')

bpy.ops.object.select_all(action='DESELECT')
for obj, _ in parts:
    obj.select_set(True)
bpy.context.view_layer.objects.active = parts[0][0]
bpy.ops.object.join()

jade_mesh = bpy.context.active_object
jade_mesh.name = "Jade_Mesh"
jade_mesh.parent = arm_obj
arm_mod = jade_mesh.modifiers.new("Armature", 'ARMATURE')
arm_mod.object = arm_obj

# ==============================================================================
# 5. KEYFRAME 6 GAME ANIMATIONS & PUSH TO NLA TRACKS FOR GODOT 4
# ==============================================================================
bpy.context.view_layer.objects.active = arm_obj
arm_obj.select_set(True)
bpy.ops.object.mode_set(mode='POSE')

for pb in arm_obj.pose.bones:
    pb.rotation_mode = 'XYZ'

def reset_pose():
    for pb in arm_obj.pose.bones:
        pb.location = (0, 0, 0)
        pb.rotation_euler = (0, 0, 0)
        pb.scale = (1, 1, 1)

def key_all(frame):
    for pb in arm_obj.pose.bones:
        pb.keyframe_insert(data_path="location", frame=frame)
        pb.keyframe_insert(data_path="rotation_euler", frame=frame)

def set_rot(bname, rx=0, ry=0, rz=0):
    arm_obj.pose.bones[bname].rotation_euler = (math.radians(rx), math.radians(ry), math.radians(rz))

def set_loc(bname, lx=0, ly=0, lz=0):
    arm_obj.pose.bones[bname].location = (lx, ly, lz)

def build_action(name, frame_end, keyframes_fn):
    act = bpy.data.actions.new(name=name)
    arm_obj.animation_data_create()
    arm_obj.animation_data.action = act
    reset_pose()
    keyframes_fn()
    for fc in act.fcurves:
        for kp in fc.keyframe_points:
            kp.interpolation = 'BEZIER'
    track = arm_obj.animation_data.nla_tracks.new()
    track.name = name
    strip = track.strips.new(name, 1, act)
    strip.frame_end = frame_end
    arm_obj.animation_data.action = None
    return act

def anim_idle():
    for f, dz, chest_x, arm_z, head_y in [
        (1,  0.000,  0.0,  0.0,  0.0),
        (13, 0.015, -2.5, -3.5,  3.0),
        (25, 0.000,  0.0,  0.0,  0.0),
        (37, 0.015, -2.5, -3.5, -3.0),
        (48, 0.000,  0.0,  0.0,  0.0),
    ]:
        reset_pose()
        set_loc("Hips", 0, 0, dz)
        set_rot("Chest", chest_x, 0, 0)
        set_rot("Head", -chest_x * 0.5, head_y, 0)
        set_rot("UpperArm.L", 0, 0, arm_z)
        set_rot("UpperArm.R", 0, 0, -arm_z)
        key_all(f)

build_action("Idle", 48, anim_idle)

def anim_run():
    poses = [
        (1,  0.02,  14,  38, -25, -35, -10, -28,  28),
        (5, -0.02,  16,   5, -45,   5, -15,   0,   0),
        (9,  0.02,  14, -35, -10,  38, -25,  28, -28),
        (13,-0.02,  16,   5, -15,   5, -45,   0,   0),
        (16, 0.02,  14,  38, -25, -35, -10, -28,  28),
    ]
    for f, dz, lean, tl, sl, tr, sr, al, ar in poses:
        reset_pose()
        set_loc("Hips", 0, 0, dz)
        set_rot("Spine", lean, 0, 0)
        set_rot("Head", -lean * 0.6, 0, 0)
        set_rot("Thigh.L", tl, 0, 0); set_rot("Shin.L", sl, 0, 0)
        set_rot("Thigh.R", tr, 0, 0); set_rot("Shin.R", sr, 0, 0)
        set_rot("UpperArm.L", al, 0, -15); set_rot("Forearm.L", 25, 0, 0)
        set_rot("UpperArm.R", ar, 0,  15); set_rot("Forearm.R", 25, 0, 0)
        key_all(f)

build_action("Run", 16, anim_run)

def anim_jump():
    reset_pose()
    set_loc("Hips", 0, 0, -0.07)
    set_rot("Thigh.L", 28, 0, 0); set_rot("Shin.L", -50, 0, 0)
    set_rot("Thigh.R", 28, 0, 0); set_rot("Shin.R", -50, 0, 0)
    key_all(1)
    reset_pose()
    set_loc("Hips", 0, 0, 0.14)
    set_rot("Chest", -8, 0, 0)
    set_rot("Thigh.L", 24, 0, 0); set_rot("Shin.L", -42, 0, 0)
    set_rot("Thigh.R", -16, 0, 0); set_rot("Shin.R", -20, 0, 0)
    set_rot("UpperArm.L", -20, 0, 28); set_rot("UpperArm.R", -20, 0, -28)
    key_all(9)
    reset_pose()
    key_all(18)

build_action("Jump", 18, anim_jump)

def anim_jetpack_dash():
    for f, tilt, spread in [(1, 22, 18), (6, 36, 28), (12, 22, 18)]:
        reset_pose()
        set_loc("Hips", 0, 0, 0.08)
        set_rot("Hips", tilt, 0, 0)
        set_rot("Head", -tilt * 0.75, 0, 0)
        set_rot("UpperArm.L", -30, 0, -spread)
        set_rot("UpperArm.R", -30, 0,  spread)
        set_rot("Thigh.L", -25, 0, 0); set_rot("Shin.L", -18, 0, 0)
        set_rot("Thigh.R", -38, 0, 0); set_rot("Shin.R", -26, 0, 0)
        set_rot("Jetpack", -12, 0, 0)
        key_all(f)

build_action("JetpackDash", 12, anim_jetpack_dash)

def anim_roll():
    for f, ang, dz, tuck in [
        (1,    0,  0.00,  0),
        (4,  120, -0.18, 55),
        (7,  240, -0.16, 65),
        (10, 330, -0.06, 25),
        (12, 360,  0.00,  0),
    ]:
        reset_pose()
        set_loc("Hips", 0, 0, dz)
        set_rot("Hips", ang, 0, 0)
        set_rot("Thigh.L", tuck, 0, 0); set_rot("Shin.L", -tuck * 1.1, 0, 0)
        set_rot("Thigh.R", tuck, 0, 0); set_rot("Shin.R", -tuck * 1.1, 0, 0)
        set_rot("UpperArm.L", tuck * 0.5, 0, -25)
        set_rot("UpperArm.R", tuck * 0.5, 0,  25)
        key_all(f)

build_action("Roll", 12, anim_roll)

def anim_heal():
    reset_pose()
    key_all(1)
    reset_pose()
    set_loc("Hips", 0, 0, 0.04)
    set_rot("Chest", -10, 0, 0); set_rot("Head", -6, 0, 0)
    set_rot("UpperArm.L", 45, 0, 35); set_rot("Forearm.L", 45, 0, 15)
    set_rot("UpperArm.R", 45, 0, -35); set_rot("Forearm.R", 45, 0, -15)
    key_all(10)
    key_all(16)
    reset_pose()
    key_all(24)

build_action("Heal", 24, anim_heal)

reset_pose()
bpy.ops.object.mode_set(mode='OBJECT')

# ==============================================================================
# 6. EXPORT GLTF 2.0 BINARY (.glb) FOR GODOT 4
# ==============================================================================
bpy.ops.object.select_all(action='DESELECT')
arm_obj.select_set(True)
jade_mesh.select_set(True)
bpy.context.view_layer.objects.active = arm_obj

bpy.ops.export_scene.gltf(
    filepath=OUT_GLB,
    export_format='GLB',
    use_selection=True,
    export_yup=True,
    export_apply=False,
    export_animations=True,
    export_animation_mode='NLA_TRACKS',
    export_skins=True,
    export_materials='EXPORT',
)
print("EXPORTED GLB:", OUT_GLB, os.path.getsize(OUT_GLB), "bytes")

# ==============================================================================
# 7. BALANCED STUDIO RENDERING (AgX, CONTRAST BACKDROP, SOFT 3-POINT LIGHT)
# ==============================================================================
scene.render.engine = 'CYCLES'
scene.cycles.device = 'CPU'
scene.cycles.samples = 48
scene.cycles.use_denoising = True
scene.render.resolution_x = 960
scene.render.resolution_y = 960
scene.render.resolution_percentage = 100
scene.render.image_settings.file_format = 'PNG'
scene.view_settings.view_transform = 'AgX'
scene.view_settings.look = 'AgX - Punchy'
scene.view_settings.exposure = 0.28

# Soft sci-fi slate-blue studio background so white hair & tunic POP with crisp contrast
world = bpy.data.worlds.new("StudioWorld")
scene.world = world
world.use_nodes = True
bg = world.node_tree.nodes.get("Background")
bg.inputs["Color"].default_value = (*srgb(0.18, 0.25, 0.34), 1.0)
bg.inputs["Strength"].default_value = 0.65

# Futuristic circular hangar pedestal
bpy.ops.mesh.primitive_cylinder_add(vertices=48, radius=0.95, depth=0.06, location=(0, 0, -0.03))
pedestal = bpy.context.active_object
pedestal.name = "Studio_Pedestal"
pedestal.data.materials.append(make_mat("Studio_Pedestal_Mat", (0.22, 0.28, 0.36), roughness=0.32, metallic=0.25))

bpy.ops.mesh.primitive_torus_add(major_radius=0.82, minor_radius=0.015, location=(0, 0, 0.004))
ring = bpy.context.active_object
ring.data.materials.append(make_mat("Studio_Ring_Mat", (0.25, 0.85, 0.82), roughness=0.2, emission=(0.25, 0.85, 0.82), emission_strength=2.2))

def add_light(name, loc, energy, size, color=(1,1,1), target=(0, 0, 0.85)):
    ldata = bpy.data.lights.new(name=name, type='AREA')
    ldata.energy = energy
    ldata.size = size
    ldata.color = color
    lobj = bpy.data.objects.new(name=name, object_data=ldata)
    scene.collection.objects.link(lobj)
    lobj.location = loc
    direction = Vector(target) - Vector(loc)
    lobj.rotation_euler = direction.to_track_quat('-Z', 'Y').to_euler()
    return lobj

add_light("Key_Front",  ( 1.8, -2.6, 2.2), 115, 2.0, (1.0, 0.98, 0.96))
add_light("Fill_Front", (-2.1, -1.9, 1.6), 52, 2.4, (0.90, 0.95, 1.0))
add_light("Key_Back",   (-1.8,  2.6, 2.2), 105, 2.0, (1.0, 0.98, 0.96))
add_light("Fill_Back",  ( 2.0,  2.0, 1.5), 48, 2.2, (0.90, 0.95, 1.0))

cam_data = bpy.data.cameras.new("StudioCam")
cam_data.lens = 55
cam_obj = bpy.data.objects.new("StudioCam", cam_data)
scene.collection.objects.link(cam_obj)
scene.camera = cam_obj

def aim_camera(loc, target=(0, 0, 0.80)):
    cam_obj.location = Vector(loc)
    direction = Vector(target) - Vector(loc)
    cam_obj.rotation_euler = direction.to_track_quat('-Z', 'Y').to_euler()

# Render 1: 3/4 Front View
aim_camera((0.82, -2.65, 1.02), (0.0, 0.0, 0.80))
scene.render.filepath = OUT_FRONT
bpy.ops.render.render(write_still=True)

# Render 2: 3/4 Back View (Twin EMS Jetpack showcase)
aim_camera((-0.88, 2.55, 1.05), (0.0, 0.05, 0.82))
scene.render.filepath = OUT_BACK
bpy.ops.render.render(write_still=True)
print("DONE RENDERS")
