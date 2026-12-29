import bpy
import bmesh
import math
import os
from mathutils import Vector, Matrix, Euler

BASE = "/workspace/neo-royale-godot"
CHAR_DIR = os.path.join(BASE, "assets", "characters", "accessories")
EQUIP_DIR = os.path.join(BASE, "assets", "equipment", "accessories")
os.makedirs(CHAR_DIR, exist_ok=True)
os.makedirs(EQUIP_DIR, exist_ok=True)


def g2b(gx, gy, gz):
    """Convert Godot local coords (+X right, +Y up, +Z forward) to Blender coords (glTF export_yup=True)."""
    return Vector((gx, -gz, gy))


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name, color, metallic=0.2, roughness=0.4, emission=None, emission_strength=0.0, alpha=1.0):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if emission is not None and emission_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    if alpha < 0.999:
        bsdf.inputs["Alpha"].default_value = alpha
        mat.blend_method = 'BLEND'
    return mat


def make_empty(name, parent=None):
    obj = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(obj)
    if parent:
        obj.parent = parent
    return obj


def add_mesh_obj(name, bm, mat, parent=None):
    mesh = bpy.data.meshes.new(name + "_Mesh")
    bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()
    for p in mesh.polygons:
        p.use_smooth = True
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    if mat:
        obj.data.materials.append(mat)
    if parent:
        obj.parent = parent
    return obj


def bm_box(size_g, center_g=(0, 0, 0), rot_g=(0, 0, 0)):
    """Create a box in Godot coords (sx, sy, sz) at center_g with Euler rot_g (radians in Godot XYZ)."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    sx, sy, sz = size_g
    # Scale in Godot space then convert to Blender
    rot_m = Euler(rot_g, 'XYZ').to_matrix()
    for v in bm.verts:
        p = Vector((v.co.x * sx, v.co.y * sy, v.co.z * sz))
        p = rot_m @ p + Vector(center_g)
        v.co = g2b(p.x, p.y, p.z)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def bm_cylinder(radius, depth, segments=12, axis='Y', center_g=(0, 0, 0), rot_g=(0, 0, 0)):
    bm = bmesh.new()
    bmesh.ops.create_cone(
        bm,
        cap_ends=True,
        cap_tris=False,
        segments=segments,
        radius1=radius,
        radius2=radius,
        depth=depth,
    )
    # Default cone is along Z; remap to requested Godot axis
    rot_m = Euler(rot_g, 'XYZ').to_matrix()
    for v in bm.verts:
        x, y, z = v.co.x, v.co.y, v.co.z
        if axis == 'X':
            p = Vector((z, y, x))
        elif axis == 'Y':
            p = Vector((x, z, y))
        else:
            p = Vector((x, y, z))
        p = rot_m @ p + Vector(center_g)
        v.co = g2b(p.x, p.y, p.z)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def bm_arc_ribbon(pts_g, widths_g, thick=0.012, up_vec=(0, 1, 0)):
    """Extrude a clean rectangular ribbon along a polyline in Godot coordinates."""
    bm = bmesh.new()
    up = Vector(up_vec).normalized()
    rings = []
    for i, pt in enumerate(pts_g):
        p = Vector(pt)
        if i == 0:
            tang = (Vector(pts_g[1]) - p).normalized()
        elif i == len(pts_g) - 1:
            tang = (p - Vector(pts_g[i - 1])).normalized()
        else:
            tang = (Vector(pts_g[i + 1]) - Vector(pts_g[i - 1])).normalized()
        side = tang.cross(up)
        if side.length < 1e-4:
            side = Vector((1, 0, 0))
        else:
            side.normalize()
        real_up = side.cross(tang).normalized()
        hw = widths_g[i] * 0.5
        ht = thick * 0.5
        corners = [
            p + real_up * hw + side * ht,
            p + real_up * hw - side * ht,
            p - real_up * hw - side * ht,
            p - real_up * hw + side * ht,
        ]
        rings.append([bm.verts.new(g2b(c.x, c.y, c.z)) for c in corners])
    for i in range(len(rings) - 1):
        r0, r1 = rings[i], rings[i + 1]
        for k in range(4):
            nk = (k + 1) % 4
            bm.faces.new((r0[k], r0[nk], r1[nk], r1[k]))
    bm.faces.new((rings[0][3], rings[0][2], rings[0][1], rings[0][0]))
    bm.faces.new((rings[-1][0], rings[-1][1], rings[-1][2], rings[-1][3]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def bm_torus(major_r, minor_r, maj_seg=24, min_seg=8, center_g=(0, 0, 0), rot_g=(0, 0, 0)):
    """Torus lying in Godot XY plane (hole along Z)."""
    bm = bmesh.new()
    rot_m = Euler(rot_g, 'XYZ').to_matrix()
    rings = []
    for i in range(maj_seg):
        a = (i / maj_seg) * math.tau
        ca, sa = math.cos(a), math.sin(a)
        ring = []
        for j in range(min_seg):
            b = (j / min_seg) * math.tau
            cb, sb = math.cos(b), math.sin(b)
            r = major_r + minor_r * cb
            p = Vector((r * ca, r * sa, minor_r * sb))
            p = rot_m @ p + Vector(center_g)
            ring.append(bm.verts.new(g2b(p.x, p.y, p.z)))
        rings.append(ring)
    for i in range(maj_seg):
        r0 = rings[i]
        r1 = rings[(i + 1) % maj_seg]
        for j in range(min_seg):
            nj = (j + 1) % min_seg
            bm.faces.new((r0[j], r1[j], r1[nj], r0[nj]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def bm_cape_sheet(rows_g, thick=0.006):
    """Create a stylized low-poly cape with slight thickness from a grid of Godot points."""
    bm = bmesh.new()
    nrows = len(rows_g)
    ncols = len(rows_g[0])
    front_v = []
    back_v = []
    for r in range(nrows):
        fv_row = []
        bv_row = []
        for c in range(ncols):
            p = Vector(rows_g[r][c])
            fv_row.append(bm.verts.new(g2b(p.x, p.y, p.z + thick * 0.5)))
            bv_row.append(bm.verts.new(g2b(p.x, p.y, p.z - thick * 0.5)))
        front_v.append(fv_row)
        back_v.append(bv_row)
    for r in range(nrows - 1):
        for c in range(ncols - 1):
            bm.faces.new((front_v[r][c], front_v[r][c + 1], front_v[r + 1][c + 1], front_v[r + 1][c]))
            bm.faces.new((back_v[r][c + 1], back_v[r][c], back_v[r + 1][c], back_v[r + 1][c + 1]))
    # Close perimeter edges
    for c in range(ncols - 1):
        bm.faces.new((front_v[0][c + 1], front_v[0][c], back_v[0][c], back_v[0][c + 1]))
        bm.faces.new((front_v[-1][c], front_v[-1][c + 1], back_v[-1][c + 1], back_v[-1][c]))
    for r in range(nrows - 1):
        bm.faces.new((front_v[r][0], front_v[r + 1][0], back_v[r + 1][0], back_v[r][0]))
        bm.faces.new((front_v[r + 1][-1], front_v[r][-1], back_v[r][-1], back_v[r + 1][-1]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def bm_wing_blade(points_2d, z_offset=0.0, thick=0.012, center_g=(0, 0, 0), rot_g=(0, 0, 0)):
    """Extrude a 2D polygon (in XY) with thickness along Z in Godot coords."""
    bm = bmesh.new()
    rot_m = Euler(rot_g, 'XYZ').to_matrix()
    f_verts = []
    b_verts = []
    for x, y in points_2d:
        pf = rot_m @ Vector((x, y, z_offset + thick * 0.5)) + Vector(center_g)
        pb = rot_m @ Vector((x, y, z_offset - thick * 0.5)) + Vector(center_g)
        f_verts.append(bm.verts.new(g2b(pf.x, pf.y, pf.z)))
        b_verts.append(bm.verts.new(g2b(pb.x, pb.y, pb.z)))
    bm.faces.new(f_verts)
    bm.faces.new(list(reversed(b_verts)))
    n = len(points_2d)
    for i in range(n):
        ni = (i + 1) % n
        bm.faces.new((f_verts[i], b_verts[i], b_verts[ni], f_verts[ni]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def count_tris():
    total = 0
    for obj in bpy.context.scene.collection.objects:
        if obj.type == 'MESH':
            for p in obj.data.polygons:
                total += max(1, len(p.vertices) - 2)
    return total


def export_glb(path):
    tris = count_tris()
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format='GLB',
        export_yup=True,
        export_apply=True,
        export_materials='EXPORT',
    )
    print(f"EXPORTED {os.path.basename(path)} -> {tris} tris ({os.path.getsize(path)} bytes)")


# ==============================================================================
# 1. AYLA — Tactical Headset + Chest Badge (Comum)
# ==============================================================================
def build_ayla():
    clear_scene()
    m_dark = make_mat("Mat_Ayla_Slate", (0.10, 0.14, 0.21), metallic=0.55, roughness=0.35)
    m_silver = make_mat("Mat_Ayla_Metal", (0.62, 0.70, 0.80), metallic=0.80, roughness=0.28)
    m_cyan = make_mat("Mat_Ayla_CyanLED", (0.22, 0.76, 0.98), metallic=0.1, roughness=0.2, emission=(0.22, 0.78, 0.98), emission_strength=2.2)

    head = make_empty("Attach_Head")
    # Single-ear tactical earpiece on left ear (+X = 0.106, Y = 0.068, Z = -0.012)
    add_mesh_obj("Ayla_EarCup", bm_cylinder(0.030, 0.018, 12, axis='X', center_g=(0.108, 0.068, -0.012)), m_dark, head)
    add_mesh_obj("Ayla_EarRing", bm_cylinder(0.020, 0.022, 12, axis='X', center_g=(0.111, 0.068, -0.012)), m_cyan, head)
    # Sleek headband arching over the hair crown (Y = 0.218)
    band_pts = [
        (0.110, 0.075, -0.012),
        (0.118, 0.145, -0.014),
        (0.088, 0.205, -0.016),
        (0.000, 0.226, -0.018),
        (-0.088, 0.205, -0.016),
        (-0.112, 0.140, -0.014),
    ]
    add_mesh_obj("Ayla_Headband", bm_arc_ribbon(band_pts, [0.014]*len(band_pts), thick=0.009, up_vec=(0, 0, 1)), m_dark, head)
    # Slim boom microphone curving neatly along left cheek to near mouth
    mic_pts = [
        (0.108, 0.056, 0.002),
        (0.104, 0.038, 0.048),
        (0.076, 0.024, 0.088),
        (0.042, 0.018, 0.098),
    ]
    add_mesh_obj("Ayla_MicBoom", bm_arc_ribbon(mic_pts, [0.006, 0.005, 0.005, 0.009], thick=0.005, up_vec=(0, 1, 0)), m_silver, head)
    add_mesh_obj("Ayla_MicTip", bm_box((0.014, 0.010, 0.012), center_g=(0.036, 0.018, 0.099)), m_dark, head)

    chest = make_empty("Attach_UpperChest")
    # Tactical chest badge on upper left chest (+X = 0.058, Y = 0.058, Z = 0.102)
    add_mesh_obj("Ayla_ChestBadgeBase", bm_box((0.048, 0.028, 0.009), center_g=(0.058, 0.058, 0.100), rot_g=(-0.18, 0.22, 0.0)), m_dark, chest)
    add_mesh_obj("Ayla_ChestBadgeLED", bm_box((0.032, 0.008, 0.011), center_g=(0.059, 0.060, 0.102), rot_g=(-0.18, 0.22, 0.0)), m_cyan, chest)

    export_glb(os.path.join(CHAR_DIR, "ayla_headset.glb"))


# ==============================================================================
# 2. KIRA NEON — Cyber Holographic Visor + Tech Collar + Angular Pauldrons (Raro)
# ==============================================================================
def build_kira():
    clear_scene()
    m_armor = make_mat("Mat_Kira_Armor", (0.07, 0.13, 0.22), metallic=0.65, roughness=0.28)
    m_frame = make_mat("Mat_Kira_Frame", (0.12, 0.20, 0.30), metallic=0.75, roughness=0.25)
    m_visor = make_mat("Mat_Kira_HoloVisor", (0.12, 0.92, 0.96), metallic=0.1, roughness=0.08, emission=(0.14, 0.92, 0.96), emission_strength=2.1, alpha=0.62)
    m_cyan = make_mat("Mat_Kira_NeonCyan", (0.20, 0.96, 0.95), metallic=0.1, roughness=0.15, emission=(0.20, 0.96, 0.95), emission_strength=3.0)

    head = make_empty("Attach_Head")
    # Curved holographic visor sitting cleanly in front of eyes (Y = 0.086, Z = 0.098..0.112)
    visor_pts = [
        (-0.104, 0.086, 0.025),
        (-0.086, 0.086, 0.084),
        (-0.044, 0.084, 0.108),
        (0.000, 0.082, 0.114),
        (0.044, 0.084, 0.108),
        (0.086, 0.086, 0.084),
        (0.104, 0.086, 0.025),
    ]
    add_mesh_obj("Kira_HoloVisor", bm_arc_ribbon(visor_pts, [0.020, 0.032, 0.038, 0.034, 0.038, 0.032, 0.020], thick=0.006, up_vec=(0, 1, 0)), m_visor, head)
    # Upper visor tech brow frame + glowing trim
    brow_pts = [(x, y + 0.020, z + 0.003) for (x, y, z) in visor_pts]
    add_mesh_obj("Kira_VisorFrame", bm_arc_ribbon(brow_pts, [0.009]*len(brow_pts), thick=0.010, up_vec=(0, 1, 0)), m_frame, head)
    # Side cyber-ear pods holding visor
    for sx in (-1, 1):
        add_mesh_obj(f"Kira_TemplePod_{sx}", bm_box((0.018, 0.036, 0.044), center_g=(sx * 0.108, 0.086, 0.006)), m_armor, head)
        add_mesh_obj(f"Kira_TempleGlow_{sx}", bm_box((0.020, 0.012, 0.028), center_g=(sx * 0.110, 0.086, 0.008)), m_cyan, head)

    chest = make_empty("Attach_UpperChest")
    # Futuristic high cyber-collar framing neck (Y = 0.125..0.170, open in front)
    collar_pts = []
    for i in range(9):
        ang = math.radians(-125 + i * (250.0 / 8.0))
        # Open in front (+Z), high in back (-Z)
        cx = math.sin(ang) * 0.098
        cz = -math.cos(ang) * 0.092 - 0.008
        cy = 0.145 + math.cos(ang) * 0.016
        collar_pts.append((cx, cy, cz))
    add_mesh_obj("Kira_CyberCollar", bm_arc_ribbon(collar_pts, [0.032, 0.042, 0.052, 0.058, 0.060, 0.058, 0.052, 0.042, 0.032], thick=0.014, up_vec=(0, 1, 0)), m_armor, chest)
    collar_glow = [(x, y + 0.026, z) for (x, y, z) in collar_pts]
    add_mesh_obj("Kira_CollarNeon", bm_arc_ribbon(collar_glow, [0.007]*len(collar_glow), thick=0.016, up_vec=(0, 1, 0)), m_cyan, chest)

    # Angular cyberpunk shoulder pauldrons on LeftShoulder & RightShoulder
    # Remember bone local space: +Y is outward along arm, +Z is up, +X is forward (Left) / backward (Right)
    for side_name, bone_name in [("L", "Attach_LeftShoulder"), ("R", "Attach_RightShoulder")]:
        sh = make_empty(bone_name)
        add_mesh_obj(f"Kira_PauldronMain_{side_name}", bm_box((0.088, 0.096, 0.034), center_g=(0.0, 0.118, 0.036), rot_g=(-0.30, 0.0, 0.0)), m_armor, sh)
        add_mesh_obj(f"Kira_PauldronFin_{side_name}", bm_box((0.062, 0.055, 0.018), center_g=(0.0, 0.146, 0.058), rot_g=(-0.48, 0.0, 0.0)), m_frame, sh)
        add_mesh_obj(f"Kira_PauldronNeon_{side_name}", bm_box((0.090, 0.014, 0.010), center_g=(0.0, 0.132, 0.052), rot_g=(-0.30, 0.0, 0.0)), m_cyan, sh)

    export_glb(os.path.join(CHAR_DIR, "kira_cyber_kit.glb"))


# ==============================================================================
# 3. SORA SOLAR — Winged Golden Tiara + Golden Pauldrons + Valkyrie Cape (Épico)
# ==============================================================================
def build_sora():
    clear_scene()
    m_gold = make_mat("Mat_Sora_Gold", (0.95, 0.74, 0.22), metallic=0.88, roughness=0.22)
    m_pearl = make_mat("Mat_Sora_Pearl", (0.96, 0.96, 0.98), metallic=0.18, roughness=0.32)
    m_glow = make_mat("Mat_Sora_SolarGlow", (1.0, 0.78, 0.22), metallic=0.1, roughness=0.2, emission=(1.0, 0.72, 0.15), emission_strength=2.6)

    head = make_empty("Attach_Head")
    # Golden diadem crown sitting cleanly on forehead/hairline (Y = 0.175, Z = 0.096)
    tiara_pts = [
        (-0.104, 0.168, -0.005),
        (-0.088, 0.174, 0.062),
        (-0.046, 0.180, 0.096),
        (0.000, 0.194, 0.104),
        (0.046, 0.180, 0.096),
        (0.088, 0.174, 0.062),
        (0.104, 0.168, -0.005),
    ]
    add_mesh_obj("Sora_TiaraBand", bm_arc_ribbon(tiara_pts, [0.012, 0.015, 0.018, 0.028, 0.018, 0.015, 0.012], thick=0.008, up_vec=(0, 1, 0)), m_gold, head)
    # Solar crest gem at center forehead
    add_mesh_obj("Sora_TiaraGem", bm_box((0.018, 0.024, 0.012), center_g=(0.0, 0.194, 0.108), rot_g=(0.0, 0.0, 0.785)), m_glow, head)
    # Side golden tiara wings flaring out & back
    wing_2d = [(0.0, 0.0), (0.048, 0.046), (0.068, 0.064), (0.032, 0.012), (0.056, 0.022), (0.016, -0.012)]
    for sx in (-1, 1):
        pts = [(sx * x, y) for (x, y) in wing_2d]
        if sx < 0:
            pts = list(reversed(pts))
        add_mesh_obj(f"Sora_TiaraWing_{sx}", bm_wing_blade(pts, thick=0.008, center_g=(sx * 0.102, 0.170, 0.008), rot_g=(0.0, sx * -0.55, 0.0)), m_gold, head)

    chest = make_empty("Attach_UpperChest")
    # Short Valkyrie white & gold cape flowing cleanly behind back/hair
    cape_rows = [
        [(-0.125, 0.112, -0.095), (-0.062, 0.116, -0.102), (0.0, 0.118, -0.105), (0.062, 0.116, -0.102), (0.125, 0.112, -0.095)],
        [(-0.155, -0.020, -0.165), (-0.078, -0.015, -0.175), (0.0, -0.012, -0.180), (0.078, -0.015, -0.175), (0.155, -0.020, -0.165)],
        [(-0.190, -0.180, -0.205), (-0.095, -0.172, -0.218), (0.0, -0.168, -0.222), (0.095, -0.172, -0.218), (0.190, -0.180, -0.205)],
        [(-0.220, -0.320, -0.235), (-0.110, -0.340, -0.245), (0.0, -0.365, -0.250), (0.110, -0.340, -0.245), (0.220, -0.320, -0.235)],
    ]
    add_mesh_obj("Sora_ValkyrieCape", bm_cape_sheet(cape_rows, thick=0.008), m_pearl, chest)
    # Gold clasp & hem trim
    add_mesh_obj("Sora_CapeClasp", bm_box((0.180, 0.022, 0.018), center_g=(0.0, 0.112, -0.096)), m_gold, chest)
    hem_pts = cape_rows[-1]
    add_mesh_obj("Sora_CapeGoldHem", bm_arc_ribbon(hem_pts, [0.016]*len(hem_pts), thick=0.012, up_vec=(0, 1, 0)), m_gold, chest)

    # Golden metallic pauldrons with mini-wings on LeftShoulder & RightShoulder
    for side_name, bone_name in [("L", "Attach_LeftShoulder"), ("R", "Attach_RightShoulder")]:
        sh = make_empty(bone_name)
        add_mesh_obj(f"Sora_PauldronBase_{side_name}", bm_box((0.090, 0.092, 0.032), center_g=(0.0, 0.116, 0.036), rot_g=(-0.28, 0.0, 0.0)), m_pearl, sh)
        add_mesh_obj(f"Sora_PauldronGold_{side_name}", bm_box((0.096, 0.068, 0.022), center_g=(0.0, 0.128, 0.048), rot_g=(-0.34, 0.0, 0.0)), m_gold, sh)
        # Mini golden wing rising up (+Z in shoulder bone) and outward (+Y)
        add_mesh_obj(f"Sora_PauldronWing_{side_name}", bm_box((0.022, 0.075, 0.042), center_g=(0.0, 0.156, 0.068), rot_g=(-0.55, 0.0, 0.0)), m_glow, sh)

    export_glb(os.path.join(CHAR_DIR, "sora_valkyrie_kit.glb"))


# ==============================================================================
# 4. NYX ECLIPSE — Diadem + Orbital Eclipse Halo + Dark Blades + Asymmetric Cape (Lendário)
# ==============================================================================
def build_nyx():
    clear_scene()