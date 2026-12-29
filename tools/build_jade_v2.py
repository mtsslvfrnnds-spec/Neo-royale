import bpy
import bmesh
import math
import os
from mathutils import Vector, Euler, Matrix

# ==============================================================================
# NEO ROYALE — JADE v2 (PARAMÉDICA AVENTUREIRA) — MODELO 3D, RIG, UVs & RENDER
# Sem jetpack nas costas | Socket universal JetpackSocket filho do osso Chest
# ==============================================================================

OUT_GLB = "/workspace/neo-royale-godot/assets/characters/jade.glb"
OUT_PREVIEW = "/workspace/neo-royale-godot/design/jade_v2_preview.png"

os.makedirs(os.path.dirname(OUT_GLB), exist_ok=True)
os.makedirs(os.path.dirname(OUT_PREVIEW), exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.fps = 24


def srgb(r, g, b):
    def conv(c):
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (conv(r), conv(g), conv(b))


def make_mat(name, srgb_col, roughness=0.52, metallic=0.0, emission=None, emission_strength=0.0, specular=0.45):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*srgb(*srgb_col), 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = specular
    if emission is not None and emission_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = (*srgb(*emission), 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


# ==============================================================================
# 1. MATERIAIS PBR ESTILIZADOS (FIÉIS À FICHA OFICIAL)
# ==============================================================================
MAT_SKIN           = make_mat("Mat_Jade_Skin",          (0.99, 0.88, 0.80), roughness=0.58, specular=0.35)
MAT_BLUSH          = make_mat("Mat_Jade_Blush",         (0.96, 0.63, 0.67), roughness=0.70, specular=0.20)
MAT_HAIR           = make_mat("Mat_Jade_Hair",          (0.84, 0.88, 0.93), roughness=0.48, specular=0.42)
MAT_HAIR_SHADOW    = make_mat("Mat_Jade_HairAccent",    (0.79, 0.84, 0.90), roughness=0.46, specular=0.45)
MAT_EYE_WHITE      = make_mat("Mat_Jade_EyeWhite",      (0.99, 0.99, 1.00), roughness=0.15, emission=(1.0, 1.0, 1.0), emission_strength=0.18)
MAT_EYE_IRIS       = make_mat("Mat_Jade_EyeIris",       (0.38, 0.50, 0.61), roughness=0.18, specular=0.70)
MAT_EYE_IRIS_LIGHT = make_mat("Mat_Jade_EyeIrisLight",  (0.58, 0.72, 0.82), roughness=0.16, emission=(0.58, 0.72, 0.82), emission_strength=0.12)
MAT_EYE_DARK       = make_mat("Mat_Jade_EyeDark",       (0.14, 0.18, 0.25), roughness=0.18, specular=0.60)
MAT_BROW           = make_mat("Mat_Jade_Brow",          (0.32, 0.37, 0.45), roughness=0.50, specular=0.25)
MAT_MOUTH          = make_mat("Mat_Jade_Mouth",         (0.76, 0.42, 0.46), roughness=0.50)
MAT_COAT_WHITE     = make_mat("Mat_Jade_CoatWhite",     (0.96, 0.97, 0.98), roughness=0.48, specular=0.40)
MAT_TURQUOISE      = make_mat("Mat_Jade_Turquoise",     (0.35, 0.75, 0.67), roughness=0.46, specular=0.42)
MAT_TURQUOISE_DARK = make_mat("Mat_Jade_TurquoiseDark", (0.24, 0.58, 0.52), roughness=0.52, specular=0.38)
MAT_PINK           = make_mat("Mat_Jade_PinkAccent",    (0.94, 0.54, 0.62), roughness=0.42, specular=0.45)
MAT_BOOTS_WHITE    = make_mat("Mat_Jade_BootsWhite",    (0.95, 0.96, 0.97), roughness=0.38, specular=0.52)
MAT_SOLE_DARK      = make_mat("Mat_Jade_SoleTeal",      (0.26, 0.62, 0.56), roughness=0.56, specular=0.35)

jade_col = bpy.data.collections.new("Jade_Character")
scene.collection.children.link(jade_col)

# Each entry: (obj, weight_spec)
# weight_spec is either a bone_name string, or a callable(co_world) -> dict[bone_name, weight]
parts = []


def register_part(obj, weight_spec, mat=None, smooth=True):
    if obj.name not in jade_col.objects:
        jade_col.objects.link(obj)
    if obj.name in scene.collection.objects:
        scene.collection.objects.unlink(obj)
    if mat is not None:
        if len(obj.data.materials) == 0:
            obj.data.materials.append(mat)
        else:
            obj.data.materials[0] = mat
    if smooth:
        for p in obj.data.polygons:
            p.use_smooth = True
    parts.append((obj, weight_spec))
    return obj


def make_bmesh_obj(name, bm, weight_spec, mat, smooth=True):
    mesh = bpy.data.meshes.new(name)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    return register_part(obj, weight_spec, mat, smooth=smooth)


def smoothstep(edge0, edge1, x):
    if edge1 == edge0:
        return 0.0 if x < edge0 else 1.0
    t = max(0.0, min(1.0, (x - edge0) / (edge1 - edge0)))
    return t * t * (3.0 - 2.0 * t)


def make_z_blend_weights(z_stops):
    """
    z_stops: list of (z_value, bone_name) sorted ascending by z_value.
    Returns callable(v_co) -> dict[bone_name, weight] with smooth linear/smoothstep transitions.
    """
    def weight_fn(co):
        z = co.z
        if z <= z_stops[0][0]:
            return {z_stops[0][1]: 1.0}
        if z >= z_stops[-1][0]:
            return {z_stops[-1][1]: 1.0}
        for i in range(len(z_stops) - 1):
            z0, b0 = z_stops[i]
            z1, b1 = z_stops[i + 1]
            if z0 <= z <= z1:
                if b0 == b1:
                    return {b0: 1.0}
                t = smoothstep(z0, z1, z)
                return {b0: 1.0 - t, b1: t}
        return {z_stops[-1][1]: 1.0}
    return weight_fn


def make_axis_blend_weights(p0, p1, b0, b1, t_start=0.32, t_end=0.68):
    """Smooth weight blend along vector p0 -> p1."""
    v0 = Vector(p0)
    d = Vector(p1) - v0
    d_len2 = max(d.length_squared, 1e-8)

    def weight_fn(co):
        t = (co - v0).dot(d) / d_len2
        w1 = smoothstep(t_start, t_end, t)
        if w1 <= 0.001:
            return {b0: 1.0}
        if w1 >= 0.999:
            return {b1: 1.0}
        return {b0: 1.0 - w1, b1: w1}
    return weight_fn


def create_lathe_mesh(name, rings, segs, weight_spec, mat, cap_bottom=True, cap_top=True, angle_fn=None):
    """
    rings: list of (z, rx, ry, cx, cy)
    angle_fn(ring_idx, theta, x, y, z) -> (x, y, z) optional custom deformation per vertex
    """
    bm = bmesh.new()
    vert_rings = []
    for r_idx, (z, rx, ry, cx, cy) in enumerate(rings):
        ring_verts = []
        for s_idx in range(segs):
            theta = (2.0 * math.pi * s_idx) / segs
            x = cx + rx * math.cos(theta)
            y = cy + ry * math.sin(theta)
            vz = z
            if angle_fn is not None:
                x, y, vz = angle_fn(r_idx, theta, x, y, vz)
            ring_verts.append(bm.verts.new((x, y, vz)))
        vert_rings.append(ring_verts)

    for r_idx in range(len(vert_rings) - 1):
        r0 = vert_rings[r_idx]
        r1 = vert_rings[r_idx + 1]
        for s_idx in range(segs):
            sn = (s_idx + 1) % segs
            bm.faces.new((r0[s_idx], r0[sn], r1[sn], r1[s_idx]))

    if cap_bottom and len(vert_rings) > 0:
        r0 = vert_rings[0]
        c_co = sum((v.co for v in r0), Vector((0, 0, 0))) / len(r0)
        cv = bm.verts.new(c_co)
        for s_idx in range(segs):
            sn = (s_idx + 1) % segs
            bm.faces.new((cv, r0[sn], r0[s_idx]))

    if cap_top and len(vert_rings) > 0:
        rt = vert_rings[-1]
        c_co = sum((v.co for v in rt), Vector((0, 0, 0))) / len(rt)
        cv = bm.verts.new(c_co)
        for s_idx in range(segs):
            sn = (s_idx + 1) % segs
            bm.faces.new((cv, rt[s_idx], rt[sn]))

    return make_bmesh_obj(name, bm, weight_spec, mat)


def create_tube_along_points(name, points_radii, segs, weight_spec, mat, cap_start=True, cap_end=True, flatness=1.0, up_hint=Vector((0, 0, 1))):
    """
    points_radii: list of (Vector_pos, rx, ry)
    Creates a smooth lofted organic tube/strand with clean framing.
    """
    bm = bmesh.new()
    n = len(points_radii)
    rings = []
    prev_nrm = None

    for i, (pos, rx, ry) in enumerate(points_radii):
        p = Vector(pos)
        if i == 0:
            tang = (Vector(points_radii[1][0]) - p).normalized()
        elif i == n - 1:
            tang = (p - Vector(points_radii[i - 1][0])).normalized()
        else:
            tang = (Vector(points_radii[i + 1][0]) - Vector(points_radii[i - 1][0])).normalized()

        if prev_nrm is None:
            ref = up_hint if abs(tang.dot(up_hint)) < 0.92 else Vector((1, 0, 0))
            side = tang.cross(ref).normalized()
            nrm = side.cross(tang).normalized()
        else:
            # Parallel transport frame to prevent twisting
            nrm = (prev_nrm - tang * prev_nrm.dot(tang))
            if nrm.length < 1e-6:
                ref = Vector((1, 0, 0)) if abs(tang.x) < 0.9 else Vector((0, 1, 0))
                nrm = tang.cross(ref).normalized()
            else:
                nrm.normalize()
            side = tang.cross(nrm).normalized()
        prev_nrm = nrm

        ring = []
        for s_idx in range(segs):
            th = (2.0 * math.pi * s_idx) / segs
            # Slightly lenticular/organic cross-section when flatness != 1.0
            ca = math.cos(th)
            sa = math.sin(th)
            offset = side * (rx * ca) + nrm * (ry * flatness * sa)
            ring.append(bm.verts.new(p + offset))
        rings.append(ring)

    for i in range(n - 1):
        r0 = rings[i]
        r1 = rings[i + 1]
        for s_idx in range(segs):
            sn = (s_idx + 1) % segs
            bm.faces.new((r0[s_idx], r0[sn], r1[sn], r1[s_idx]))

    if cap_start:
        c0 = bm.verts.new(Vector(points_radii[0][0]))
        for s_idx in range(segs):
            sn = (s_idx + 1) % segs
            bm.faces.new((c0, rings[0][sn], rings[0][s_idx]))

    if cap_end:
        ce = bm.verts.new(Vector(points_radii[-1][0]))
        for s_idx in range(segs):
            sn = (s_idx + 1) % segs
            bm.faces.new((ce, rings[-1][s_idx], rings[-1][sn]))

    return make_bmesh_obj(name, bm, weight_spec, mat)


def eval_catmull_rom(ctrl_pts, samples_per_seg=5):
    """Smooth Catmull-Rom interpolation through list of (Vector, rx, ry)."""
    if len(ctrl_pts) < 2:
        return ctrl_pts
    pts = [ctrl_pts[0]] + list(ctrl_pts) + [ctrl_pts[-1]]
    out = []
    for i in range(1, len(pts) - 2):
        p0, rx0, ry0 = Vector(pts[i - 1][0]), pts[i - 1][1], pts[i - 1][2]
        p1, rx1, ry1 = Vector(pts[i][0]),     pts[i][1],     pts[i][2]
        p2, rx2, ry2 = Vector(pts[i + 1][0]), pts[i + 1][1], pts[i + 1][2]
        p3, rx3, ry3 = Vector(pts[i + 2][0]), pts[i + 2][1], pts[i + 2][2]
        steps = samples_per_seg
        for s in range(steps):
            t = s / float(steps)
            t2 = t * t
            t3 = t2 * t
            pos = 0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3)
            rx = max(0.0012, rx1 + (rx2 - rx1) * t)
            ry = max(0.0012, ry1 + (ry2 - ry1) * t)
            out.append((pos, rx, ry))
    out.append((Vector(ctrl_pts[-1][0]), ctrl_pts[-1][1], ctrl_pts[-1][2]))
    return out


def add_hair_strand(name, ctrl_pts, mat=MAT_HAIR, segs=10, samples=4):
    """Creates a silky tapered anime hair lock along Catmull-Rom control points."""
    dense = eval_catmull_rom(ctrl_pts, samples_per_seg=samples)
    # Use radial outward hint from head center (0, 0.0, 1.27) so hair ribbon faces outward
    head_c = Vector((0.0, 0.0, 1.27))
    mid_p = Vector(ctrl_pts[len(ctrl_pts) // 2][0])
    out_hint = (mid_p - head_c)
    if out_hint.length < 1e-4:
        out_hint = Vector((0, -1, 0))
    else:
        out_hint.normalize()
    return create_tube_along_points(name, dense, segs, "Head", mat, cap_start=True, cap_end=True, flatness=0.72, up_hint=out_hint)


def add_cross(name, loc, arm_len, arm_thick, depth, weight_spec, mat, rot=(0, 0, 0)):
    bm = bmesh.new()
    # Vertical bar
    m1 = Matrix.Diagonal((arm_thick, depth, arm_len, 1.0))
    bmesh.ops.create_cube(bm, size=1.0, matrix=m1)
    # Horizontal bar
    m2 = Matrix.Diagonal((arm_len, depth, arm_thick, 1.0))
    bmesh.ops.create_cube(bm, size=1.0, matrix=m2)
    bmesh.ops.bevel(bm, geom=bm.edges[:], offset=min(arm_thick, depth) * 0.22, segments=2, affect='EDGES')
    xf = Matrix.Translation(loc) @ Euler(rot, 'XYZ').to_matrix().to_4x4()
    bmesh.ops.transform(bm, matrix=xf, verts=bm.verts)
    return make_bmesh_obj(name, bm, weight_spec, mat)


def add_conforming_disc(name, head_center, head_radii, azim_deg, elev_deg, radius_u, radius_v, push_out, weight_spec, mat, segs=22, rot_2d=0.0):
    """
    Creates an oval/disc conforming smoothly to the curved anime face surface!
    azim_deg=0 is straight front (-Y); positive azim is +X (character's left).
    elev_deg=0 is eye-level equator.
    """
    bm = bmesh.new()
    az = math.radians(azim_deg)
    el = math.radians(elev_deg)

    # Center direction on unit sphere facing -Y at az=0, el=0
    nrm = Vector((math.sin(az) * math.cos(el), -math.cos(az) * math.cos(el), math.sin(el))).normalized()
    tangent_u = Vector((math.cos(az), math.sin(az), 0.0)).normalized()
    tangent_v = tangent_u.cross(nrm).normalized()
    if tangent_v.z < 0:
        tangent_v = -tangent_v

    def surf_pt(u, v, extra_push=0.0):
        c_rot = math.cos(rot_2d)
        s_rot = math.sin(rot_2d)
        ru = u * c_rot - v * s_rot
        rv = u * s_rot + v * c_rot
        # Offset in tangent plane, then project onto ellipsoid
        base = Vector((
            head_center[0] + nrm.x * head_radii[0] + tangent_u.x * ru + tangent_v.x * rv,
            head_center[1] + nrm.y * head_radii[1] + tangent_u.y * ru + tangent_v.y * rv,
            head_center[2] + nrm.z * head_radii[2] + tangent_u.z * ru + tangent_v.z * rv,
        ))
        rel = Vector((
            (base.x - head_center[0]) / head_radii[0],
            (base.y - head_center[1]) / head_radii[1],
            (base.z - head_center[2]) / head_radii[2],
        ))
        rel.normalize()
        # Apply same chin taper as head mesh
        pt = Vector((
            head_center[0] + rel.x * head_radii[0],
            head_center[1] + rel.y * head_radii[1],
            head_center[2] + rel.z * head_radii[2],
        ))
        if pt.z < head_center[2]:
            t_low = min(1.0, (head_center[2] - pt.z) / head_radii[2])
            taper = 1.0 - 0.14 * (t_low ** 1.6)
            pt.x = head_center[0] + (pt.x - head_center[0]) * taper
            pt.y = head_center[1] + (pt.y - head_center[1]) * (1.0 - 0.08 * (t_low ** 1.5))
        out_dir = (pt - Vector(head_center)).normalized()
        return pt + out_dir * (push_out + extra_push)

    # Create thin solid curved lens (front + back) so no backface culling issues
    cv_f = bm.verts.new(surf_pt(0.0, 0.0, 0.0012))
    ring_f = []
    ring_b = []
    for i in range(segs):
        th = (2.0 * math.pi * i) / segs
        u = radius_u * math.cos(th)
        v = radius_v * math.sin(th)
        ring_f.append(bm.verts.new(surf_pt(u, v, 0.0)))
        ring_b.append(bm.verts.new(surf_pt(u * 0.94, v * 0.94, -0.0035)))

    for i in range(segs):
        inext = (i + 1) % segs
        bm.faces.new((cv_f, ring_f[i], ring_f[inext]))
        bm.faces.new((ring_f[i], ring_b[i], ring_b[inext], ring_f[inext]))

    return make_bmesh_obj(name, bm, weight_spec, mat)


# ==============================================================================
# 2. MODELAGEM DA JADE v2 (ALTURA TOTAL ~1.54m, PÉS EM Z=0, FRENTE EM -Y)
# ==============================================================================

# --- 2A. CABEÇA ANIME/CHIBI ESCULPIDA ---
HEAD_C = (0.0, 0.002, 1.255)
HEAD_R = (0.172, 0.166, 0.172)

bm_head = bmesh.new()
bmesh.ops.create_uvsphere(bm_head, u_segments=32, v_segments=22, radius=1.0)
for v in bm_head.verts:
    x = v.co.x * HEAD_R[0] + HEAD_C[0]
    y = v.co.y * HEAD_R[1] + HEAD_C[1]
    z = v.co.z * HEAD_R[2] + HEAD_C[2]
    # Soft chibi anime chin & cheek sculpting
    if z < HEAD_C[2]:
        t_low = min(1.0, (HEAD_C[2] - z) / HEAD_R[2])
        taper = 1.0 - 0.14 * (t_low ** 1.6)
        x = HEAD_C[0] + (x - HEAD_C[0]) * taper
        y = HEAD_C[1] + (y - HEAD_C[1]) * (1.0 - 0.08 * (t_low ** 1.5))
        # Cute subtle lower cheek fullness on front-sides
        if y < HEAD_C[1] and 0.15 < t_low < 0.65:
            cheek = math.sin((t_low - 0.15) / 0.50 * math.pi) * (abs(v.co.x) ** 1.2)
            x += (0.006 if x >= 0 else -0.006) * cheek
            y -= 0.004 * cheek
    # Tiny cute anime nose bump on front center
    if y < HEAD_C[1] - 0.10 and abs(x) < 0.025 and abs(z - 1.200) < 0.022:
        d_nose = math.sqrt((x / 0.022) ** 2 + ((z - 1.200) / 0.020) ** 2)
        if d_nose < 1.0:
            y -= 0.009 * ((1.0 - d_nose) ** 1.6)
    v.co = Vector((x, y, z))
make_bmesh_obj("Head_Skin", bm_head, "Head", MAT_SKIN)

# Cute subtle ears tucked under side hair
for side, s in (("L", 1), ("R", -1)):
    bm_ear = bmesh.new()
    bmesh.ops.create_uvsphere(bm_ear, u_segments=12, v_segments=10, radius=1.0)
    xf = Matrix.Translation((s * 0.165, 0.005, 1.215)) @ Euler((0.0, s * 0.18, s * -0.15), 'XYZ').to_matrix().to_4x4() @ Matrix.Diagonal((0.022, 0.026, 0.036, 1.0))
    bmesh.ops.transform(bm_ear, matrix=xf, verts=bm_ear.verts)
    make_bmesh_obj(f"Ear_{side}", bm_ear, "Head", MAT_SKIN)

# --- 2B. ROSTO EXPRESSIVO (OLHOS GRANDES NÍTIDOS, CÍLIOS, SOBRANCELHAS, BOCA, BLUSH) ---
for side, s in (("L", 1), ("R", -1)):
    az = s * 22.0
    el = -5.0
    # White Sclera (slightly larger, softer anime proportions)
    add_conforming_disc(f"Eye_Sclera_{side}", HEAD_C, HEAD_R, az, el, 0.047, 0.050, 0.0022, "Head", MAT_EYE_WHITE, segs=24)
    # Dark outer iris ring
    add_conforming_disc(f"Eye_IrisRing_{side}", HEAD_C, HEAD_R, az - s * 1.2, el - 0.8, 0.036, 0.042, 0.0040, "Head", MAT_EYE_DARK, segs=24)
    # Mid blue-slate iris
    add_conforming_disc(f"Eye_IrisMid_{side}", HEAD_C, HEAD_R, az - s * 1.2, el - 1.4, 0.031, 0.036, 0.0054, "Head", MAT_EYE_IRIS, segs=22)
    # Lower crescent light iris glow
    add_conforming_disc(f"Eye_IrisGlow_{side}", HEAD_C, HEAD_R, az - s * 1.2, el - 5.5, 0.022, 0.016, 0.0064, "Head", MAT_EYE_IRIS_LIGHT, segs=18)
    # Pupil
    add_conforming_disc(f"Eye_Pupil_{side}", HEAD_C, HEAD_R, az - s * 1.2, el - 0.6, 0.016, 0.020, 0.0072, "Head", MAT_EYE_DARK, segs=18)
    # Main crisp specular highlight (upper)
    add_conforming_disc(f"Eye_Spec1_{side}", HEAD_C, HEAD_R, az + s * 4.5, el + 6.2, 0.012, 0.012, 0.0086, "Head", MAT_EYE_WHITE, segs=14)
    # Secondary tiny sparkle (lower opposite)
    add_conforming_disc(f"Eye_Spec2_{side}", HEAD_C, HEAD_R, az - s * 4.5, el - 7.0, 0.006, 0.006, 0.0086, "Head", MAT_EYE_WHITE, segs=12)

    # Smooth curved upper eyelash arch hugging the top rim of the sclera
    lash_pts = []
    for k in range(7):
        t = k / 6.0  # 0 inner -> 1 outer
        ang = math.radians(az + s * (-15.5 + 32.5 * t))
        elev = math.radians(el + 6.5 + 8.8 * math.sin(t * math.pi) - 2.2 * t)
        p = Vector((
            HEAD_C[0] + math.sin(ang) * math.cos(elev) * (HEAD_R[0] + 0.0070),
            HEAD_C[1] - math.cos(ang) * math.cos(elev) * (HEAD_R[1] + 0.0070),
            HEAD_C[2] + math.sin(elev) * (HEAD_R[2] + 0.0070),
        ))
        thick = 0.0030 + 0.0044 * math.sin(t * math.pi)
        lash_pts.append((p, thick, thick * 0.70))
    create_tube_along_points(f"Eye_Lash_{side}", lash_pts, 8, "Head", MAT_EYE_DARK)

    # Soft expressive eyebrow arch
    brow_pts = []
    for k in range(6):
        t = k / 5.0
        ang = math.radians(az + s * (-11.5 + 24.0 * t))
        elev = math.radians(el + 21.0 + 3.0 * math.sin(t * math.pi))
        p = Vector((
            HEAD_C[0] + math.sin(ang) * math.cos(elev) * (HEAD_R[0] + 0.0052),
            HEAD_C[1] - math.cos(ang) * math.cos(elev) * (HEAD_R[1] + 0.0052),
            HEAD_C[2] + math.sin(elev) * (HEAD_R[2] + 0.0052),
        ))
        thick = 0.0020 + 0.0020 * math.sin(t * math.pi)
        brow_pts.append((p, thick, thick * 0.65))
    create_tube_along_points(f"Eye_Brow_{side}", brow_pts, 8, "Head", MAT_BROW)

    # Flush delicate oval cheek blush positioned cleanly on cheek
    add_conforming_disc(f"Cheek_Blush_{side}", HEAD_C, HEAD_R, s * 33.5, -21.0, 0.024, 0.012, 0.0020, "Head", MAT_BLUSH, segs=18, rot_2d=s * -0.08)

# Gentle anime smile line
mouth_pts = []
for k in range(7):
    t = k / 6.0  # 0..1
    u = (t - 0.5) * 2.0  # -1..1
    ang = math.radians(u * 9.5)
    elev = math.radians(-30.5 + 3.4 * (u * u))
    p = Vector((
        HEAD_C[0] + math.sin(ang) * math.cos(elev) * (HEAD_R[0] + 0.0030),
        HEAD_C[1] - math.cos(ang) * math.cos(elev) * (HEAD_R[1] + 0.0030),
        HEAD_C[2] + math.sin(elev) * (HEAD_R[2] + 0.0030),
    ))
    # Apply chin taper to mouth too
    t_low = min(1.0, (HEAD_C[2] - p.z) / HEAD_R[2])
    taper = 1.0 - 0.14 * (t_low ** 1.6)
    p.x = HEAD_C[0] + (p.x - HEAD_C[0]) * taper
    p.y = HEAD_C[1] + (p.y - HEAD_C[1]) * (1.0 - 0.08 * (t_low ** 1.5)) - 0.0035
    thick = 0.0020 + 0.0016 * (1.0 - u * u)
    mouth_pts.append((p, thick, thick * 0.7))
create_tube_along_points("Mouth_Smile", mouth_pts, 8, "Head", MAT_MOUTH)

# --- 2C. CABELO BOB BRANCO COM MECHAS EM CAMADAS E AHOGE ---
# Sleek inner bob cap (prevents any bald gap between strands, stays smoothly tucked)
bm_cap = bmesh.new()
bmesh.ops.create_uvsphere(bm_cap, u_segments=28, v_segments=20, radius=1.0)
for v in bm_cap.verts:
    x = v.co.x * 0.186
    y = v.co.y * 0.186 + 0.014
    z = v.co.z * 0.182 + 1.278
    # Open the front face area smoothly by pushing lower-front verts back slightly
    if y < -0.05 and z < 1.32:
        t_open = smoothstep(1.32, 1.18, z) * smoothstep(-0.05, -0.16, y)
        y += 0.085 * t_open
    # Slight flare at bottom of back bob
    if z < 1.22 and y > 0.0:
        t_fl = smoothstep(1.22, 1.09, z)
        x *= 1.0 + 0.10 * t_fl
        y += 0.025 * t_fl
    v.co = Vector((x, y, z))
make_bmesh_obj("Hair_BaseCap", bm_cap, "Head", MAT_HAIR)

# Flowing Front Bangs (5 layered curved locks framing the forehead naturally)
bang_specs = [
    # Center main bang sweeping slightly right
    ("Hair_Bang_C",  [((0.004, -0.04, 1.448), 0.036, 0.024), ((0.006, -0.158, 1.398), 0.040, 0.026), ((0.010, -0.194, 1.325), 0.032, 0.020), ((0.018, -0.190, 1.262), 0.005, 0.004)]),
    # Inner Left bang
    ("Hair_Bang_L1", [((0.032, -0.04, 1.444), 0.036, 0.024), ((0.064, -0.152, 1.392), 0.040, 0.025), ((0.078, -0.182, 1.320), 0.030, 0.018), ((0.070, -0.178, 1.258), 0.005, 0.004)]),
    # Inner Right bang
    ("Hair_Bang_R1", [((-0.032, -0.04, 1.444), 0.036, 0.024), ((-0.064, -0.152, 1.392), 0.040, 0.025), ((-0.078, -0.182, 1.320), 0.030, 0.018), ((-0.070, -0.178, 1.258), 0.005, 0.004)]),
    # Outer Left temple bang
    ("Hair_Bang_L2", [((0.060, -0.03, 1.434), 0.038, 0.024), ((0.125, -0.122, 1.374), 0.042, 0.025), ((0.152, -0.138, 1.292), 0.032, 0.019), ((0.140, -0.134, 1.220), 0.005, 0.004)]),
    # Outer Right temple bang
    ("Hair_Bang_R2", [((-0.060, -0.03, 1.434), 0.038, 0.024), ((-0.125, -0.122, 1.374), 0.042, 0.025), ((-0.152, -0.138, 1.292), 0.032, 0.019), ((-0.140, -0.134, 1.220), 0.005, 0.004)]),
]
for bname, pts in bang_specs:
    add_hair_strand(bname, pts, MAT_HAIR, segs=10, samples=4)

# Fluffy layered cheek-framing side bob locks (L & R) with iconic soft outward flick at tips
for side, s in (("L", 1), ("R", -1)):
    # Front cheek lock curving gently inward then softly out
    add_hair_strand(f"Hair_SideFront_{side}", [
        ((s * 0.085, -0.010, 1.425), 0.042, 0.028),
        ((s * 0.175, -0.068, 1.335), 0.048, 0.032),
        ((s * 0.205, -0.075, 1.215), 0.044, 0.028),
        ((s * 0.188, -0.062, 1.128), 0.026, 0.017),
        ((s * 0.208, -0.052, 1.090), 0.005, 0.004),
    ], MAT_HAIR, segs=10, samples=4)

    # Mid voluminous bob lock (creates the signature fluffy silhouette!)
    add_hair_strand(f"Hair_SideMid_{side}", [
        ((s * 0.090,  0.025, 1.420), 0.048, 0.034),
        ((s * 0.195,  0.002, 1.315), 0.058, 0.038),
        ((s * 0.232,  0.008, 1.198), 0.052, 0.034),
        ((s * 0.212,  0.018, 1.115), 0.028, 0.019),
        ((s * 0.235,  0.026, 1.088), 0.006, 0.004),
    ], MAT_HAIR, segs=10, samples=4)

    # Upper wispy flick sticking out subtly on side (just like the reference sheet!)
    add_hair_strand(f"Hair_SideWisp_{side}", [
        ((s * 0.135, -0.010, 1.365), 0.024, 0.016),
        ((s * 0.210, -0.022, 1.292), 0.026, 0.017),
        ((s * 0.254, -0.018, 1.235), 0.014, 0.010),
        ((s * 0.272, -0.012, 1.212), 0.003, 0.003),
    ], MAT_HAIR, segs=8, samples=3)

    # Back-side bob lock
    add_hair_strand(f"Hair_BackSide_{side}", [
        ((s * 0.078,  0.060, 1.412), 0.050, 0.034),
        ((s * 0.172,  0.105, 1.305), 0.056, 0.036),
        ((s * 0.198,  0.125, 1.195), 0.050, 0.032),
        ((s * 0.176,  0.118, 1.112), 0.026, 0.018),
        ((s * 0.190,  0.112, 1.082), 0.006, 0.004),
    ], MAT_HAIR, segs=10, samples=4)

# Back bob layered locks (7 graceful overlapping feathered locks for a lush back silhouette)
for idx, ang_deg in enumerate([-52, -34, -17, 0, 17, 34, 52]):
    a = math.radians(ang_deg)
    sa = math.sin(a)
    ca = math.cos(a)
    # Slight organic length & flare variation
    len_var = 0.016 * math.cos(a * 2.2)
    flare = 0.015 if idx % 2 == 0 else -0.004
    add_hair_strand(f"Hair_BackLock_{idx}", [
        ((sa * 0.068, 0.055 + ca * 0.055, 1.418), 0.046, 0.030),
        ((sa * 0.148, 0.035 + ca * 0.155, 1.315), 0.054, 0.034),
        ((sa * 0.172, 0.030 + ca * 0.186, 1.200), 0.048, 0.030),
        ((sa * (0.156 + flare), 0.028 + ca * (0.174 + flare), 1.108 - len_var), 0.026, 0.016),
        ((sa * (0.168 + flare * 1.4), 0.026 + ca * (0.182 + flare * 1.2), 1.076 - len_var), 0.005, 0.004),
    ], MAT_HAIR, segs=10, samples=4)

# Signature Ahoge cowlick on top of head (smooth graceful S-curve!)
add_hair_strand("Hair_Ahoge", [
    ((0.002, -0.005, 1.448), 0.018, 0.014),
    ((0.012, -0.014, 1.498), 0.015, 0.011),
    ((0.042, -0.018, 1.536), 0.011, 0.008),
    ((0.082, -0.014, 1.544), 0.006, 0.005),
    ((0.106, -0.008, 1.534), 0.002, 0.002),
], MAT_HAIR, segs=10, samples=4)

# --- 2D. PESCOÇO, GOLA, JALECO/TÚNICA MÉDICA (COSTAS 100% LIMPAS, SEM JETPACK!) ---
# Neck
create_lathe_mesh("Neck", [
    (1.020, 0.044, 0.042, 0.0, 0.004),
    (1.055, 0.040, 0.038, 0.0, 0.004),
    (1.095, 0.042, 0.040, 0.0, 0.004),
], 18, make_z_blend_weights([(1.02, "Chest"), (1.05, "Neck"), (1.09, "Head")]), MAT_SKIN)

# High Mandarin Turquoise Collar with clean White Top Rim
create_lathe_mesh("Collar_Turquoise", [
    (1.000, 0.072, 0.064, 0.0, 0.002),
    (1.022, 0.062, 0.056, 0.0, 0.003),
    (1.046, 0.059, 0.053, 0.0, 0.003),
], 24, "Chest", MAT_TURQUOISE, cap_top=False, cap_bottom=False)

create_lathe_mesh("Collar_WhiteTrim", [
    (1.043, 0.061, 0.055, 0.0, 0.003),
    (1.053, 0.060, 0.054, 0.0, 0.003),
    (1.056, 0.054, 0.048, 0.0, 0.003),
], 24, "Chest", MAT_COAT_WHITE, cap_bottom=False)

# Sculpted Upper Torso + Flared A-Line Tunic/Skirt (Turquoise base, continuous clean back!)
torso_skirt_weights = make_z_blend_weights([
    (0.57, "Hips"),
    (0.76, "Hips"),
    (0.84, "Spine"),
    (0.92, "Chest"),
    (1.02, "Chest"),
])

def skirt_pleat_fn(r_idx, theta, x, y, z):
    # Subtle soft pleats in the flared skirt (rings 0..4)
    if r_idx <= 4:
        pleat_amp = (4 - r_idx) * 0.0022
        pleat = math.cos(theta * 8.0) * pleat_amp
        r = math.hypot(x, y)
        if r > 1e-4:
            x += (x / r) * pleat
            y += (y / r) * pleat
    return (x, y, z)

create_lathe_mesh("Tunic_Turquoise_Body", [
    (0.596, 0.214, 0.184, 0.0, 0.004),  # Skirt bottom
    (0.645, 0.194, 0.166, 0.0, 0.004),
    (0.700, 0.166, 0.140, 0.0, 0.003),
    (0.760, 0.132, 0.110, 0.0, 0.002),
    (0.815, 0.106, 0.088, 0.0, 0.002),  # Tapered waist
    (0.855, 0.108, 0.090, 0.0, 0.001),
    (0.905, 0.116, 0.094, 0.0, 0.000),  # Lower chest
    (0.955, 0.118, 0.094, 0.0, 0.000),  # Mid chest
    (0.995, 0.106, 0.082, 0.0, 0.002),  # Shoulders slope
    (1.016, 0.068, 0.058, 0.0, 0.002),  # Collar join
], 32, torso_skirt_weights, MAT_TURQUOISE, cap_bottom=True, cap_top=True, angle_fn=skirt_pleat_fn)

# Crisp White Hem Trim around the bottom of the flared skirt
create_lathe_mesh("Skirt_WhiteHem", [
    (0.584, 0.221, 0.190, 0.0, 0.004),
    (0.598, 0.218, 0.188, 0.0, 0.004),
    (0.610, 0.211, 0.182, 0.0, 0.004),
], 32, "Hips", MAT_COAT_WHITE, cap_bottom=True, cap_top=False, angle_fn=skirt_pleat_fn)

# Back of coat is 100% clean, smooth turquoise matching the reference sheet (no jetpack, no dark stripe)

# Continuous Pink Waist Belt wrapping smoothly around front & back
create_lathe_mesh("Waist_Belt_Pink", [
    (0.816, 0.114, 0.096, 0.0, 0.002),
    (0.832, 0.116, 0.098, 0.0, 0.002),
    (0.848, 0.114, 0.096, 0.0, 0.002),
], 32, make_z_blend_weights([(0.81, "Hips"), (0.832, "Spine"), (0.85, "Spine")]), MAT_PINK)

# Front White Apron / Medical Plastron Panel (conforming smoothly over chest + front skirt)
def build_front_panel(name, z_profile, half_w_profile, push_out, thickness, weight_spec, mat):
    bm = bmesh.new()
    cols = 10
    grid = []
    for (z, ry_body), hw in zip(z_profile, half_w_profile):
        row = []
        for c in range(cols + 1):
            u = (c / float(cols)) * 2.0 - 1.0  # -1..1
            x = u * hw
            # Curve around front of body (-Y)
            curve_y = -math.sqrt(max(0.001, ry_body * ry_body - (x * 0.72) ** 2)) - push_out
            row.append(bm.verts.new((x, curve_y, z)))
        grid.append(row)
    for r in range(len(grid) - 1):
        for c in range(cols):
            bm.faces.new((grid[r][c], grid[r][c + 1], grid[r + 1][c + 1], grid[r + 1][c]))
    bmesh.ops.solidify(bm, geom=bm.faces[:], thickness=thickness)
    return make_bmesh_obj(name, bm, weight_spec, mat)

# Upper front white plastron (from waist to collar)
upper_z_ry = [
    (0.842, 0.092),
    (0.885, 0.094),
    (0.935, 0.096),
    (0.980, 0.088),
    (1.008, 0.068),
]
upper_hw = [0.068, 0.072, 0.076, 0.068, 0.048]
build_front_panel("Coat_FrontUpper_White", upper_z_ry, upper_hw, 0.006, 0.006, make_z_blend_weights([(0.84, "Spine"), (0.90, "Chest")]), MAT_COAT_WHITE)

# Pink trim along upper white plastron sides
for side, s in (("L", 1), ("R", -1)):
    pts = []
    for (z, ry_b), hw in zip(upper_z_ry, upper_hw):
        x = s * (hw + 0.002)
        y = -math.sqrt(max(0.001, ry_b * ry_b - (x * 0.72) ** 2)) - 0.0075
        pts.append((Vector((x, y, z)), 0.0055, 0.0045))
    create_tube_along_points(f"Coat_UpperTrim_Pink_{side}", pts, 8, make_z_blend_weights([(0.84, "Spine"), (0.90, "Chest")]), MAT_PINK)

# Lower front white apron panel (extending smoothly down the skirt)
lower_z_ry = [
    (0.590, 0.186),
    (0.640, 0.168),
    (0.700, 0.142),
    (0.760, 0.112),
    (0.822, 0.092),
]
lower_hw = [0.100, 0.092, 0.082, 0.072, 0.065]
build_front_panel("Coat_FrontApron_White", lower_z_ry, lower_hw, 0.007, 0.006, "Hips", MAT_COAT_WHITE)

# Pink piping border around front apron (left, right & bottom)
for side, s in (("L", 1), ("R", -1)):
    pts = []
    for (z, ry_b), hw in zip(lower_z_ry, lower_hw):
        x = s * (hw + 0.002)
        y = -math.sqrt(max(0.001, ry_b * ry_b - (x * 0.72) ** 2)) - 0.0085
        pts.append((Vector((x, y, z)), 0.006, 0.005))
    create_tube_along_points(f"Coat_ApronTrim_Pink_{side}", pts, 8, "Hips", MAT_PINK)

apron_bot_pts = []
for c in range(9):
    u = (c / 8.0) * 2.0 - 1.0
    x = u * 0.102
    y = -math.sqrt(max(0.001, 0.186 * 0.186 - (x * 0.72) ** 2)) - 0.0085
    apron_bot_pts.append((Vector((x, y, 0.590)), 0.006, 0.005))
create_tube_along_points("Coat_ApronTrim_Pink_Bot", apron_bot_pts, 8, "Hips", MAT_PINK)

# Crisp Pink Medical Cross at Collar Front
add_cross("Emblem_CollarCross", (0.0, -0.092, 0.992), 0.048, 0.017, 0.012, "Chest", MAT_PINK, rot=(-0.18, 0.0, 0.0))

# Left Chest Heart/Shield Medical Emblem (white badge + pink border + tiny pink cross)
bm_heart = bmesh.new()
bmesh.ops.create_uvsphere(bm_heart, u_segments=16, v_segments=12, radius=1.0)
for v in bm_heart.verts:
    # Subtle shield/heart shape
    vx, vy, vz = v.co.x, v.co.y, v.co.z
    if vz < 0:
        vx *= (1.0 + 0.35 * vz)
    v.co = Vector((vx * 0.018 + 0.044, vy * 0.005 - 0.100, vz * 0.018 + 0.942))
make_bmesh_obj("Emblem_HeartBase_Pink", bm_heart, "Chest", MAT_PINK)

bm_heart_in = bmesh.new()
bmesh.ops.create_uvsphere(bm_heart_in, u_segments=14, v_segments=10, radius=1.0)
for v in bm_heart_in.verts:
    vx, vy, vz = v.co.x, v.co.y, v.co.z
    if vz < 0:
        vx *= (1.0 + 0.35 * vz)
    v.co = Vector((vx * 0.013 + 0.044, vy * 0.004 - 0.103, vz * 0.013 + 0.942))
make_bmesh_obj("Emblem_HeartInner_White", bm_heart_in, "Chest", MAT_COAT_WHITE)

add_cross("Emblem_HeartCross", (0.044, -0.1065, 0.942), 0.015, 0.005, 0.004, "Chest", MAT_PINK)

# Subtle tiny pink cross on lower side of apron (visible in profile on sheet!)
add_cross("Emblem_ApronCross", (0.068, -0.180, 0.625), 0.022, 0.007, 0.005, "Hips", MAT_PINK, rot=(0.20, 0.0, 0.38))

# --- 2E. BRAÇOS, MANGAS ESTILIZADAS, PUNHOS TURQUESA E MÃOS CHIBI ---
for side, s in (("L", 1), ("R", -1)):
    sh = Vector((s * 0.118, 0.000, 0.978))
    el = Vector((s * 0.242, 0.002, 0.858))
    wr = Vector((s * 0.348, 0.004, 0.752))
    arm_w = make_axis_blend_weights(sh, wr, f"UpperArm.{side}", f"Forearm.{side}", 0.35, 0.65)

    # Turquoise shoulder cap / puff
    bm_sh = bmesh.new()
    bmesh.ops.create_uvsphere(bm_sh, u_segments=16, v_segments=12, radius=1.0)
    xf_sh = Matrix.Translation(sh + Vector((s * 0.010, 0, -0.004))) @ Euler((0, s * 0.35, 0), 'XYZ').to_matrix().to_4x4() @ Matrix.Diagonal((0.046, 0.044, 0.048, 1.0))
    bmesh.ops.transform(bm_sh, matrix=xf_sh, verts=bm_sh.verts)
    make_bmesh_obj(f"ShoulderCap_{side}", bm_sh, make_axis_blend_weights(sh - Vector((s*0.03,0,0)), el, "Chest", f"UpperArm.{side}", 0.2, 0.6), MAT_TURQUOISE)

    # Continuous sleek White Sleeve (smoothly flaring slightly toward the cuff!)
    sleeve_pts = [
        (sh + (el - sh) * 0.08, 0.036, 0.035),
        (sh + (el - sh) * 0.50, 0.034, 0.033),
        (el,                    0.036, 0.035),
        (el + (wr - el) * 0.52, 0.042, 0.040),
        (wr - (wr - el) * 0.14, 0.047, 0.045),
    ]
    create_tube_along_points(f"Sleeve_White_{side}", sleeve_pts, 18, arm_w, MAT_COAT_WHITE)

    # Stylized Turquoise Cuff with thin Pink Trim band
    dir_arm = (wr - el).normalized()
    cuff_pink_pts = [
        (wr - dir_arm * 0.030, 0.0485, 0.0465),
        (wr - dir_arm * 0.020, 0.0495, 0.0475),
    ]
    create_tube_along_points(f"Cuff_PinkTrim_{side}", cuff_pink_pts, 18, f"Forearm.{side}", MAT_PINK)

    cuff_teal_pts = [
        (wr - dir_arm * 0.020, 0.050, 0.048),
        (wr - dir_arm * 0.002, 0.052, 0.050),
        (wr + dir_arm * 0.006, 0.032, 0.030),
    ]
    create_tube_along_points(f"Cuff_Turquoise_{side}", cuff_teal_pts, 18, f"Forearm.{side}", MAT_TURQUOISE)

    # Stylized Chibi Hand (palm + thumb + curved finger silhouette)
    hand_base = wr + dir_arm * 0.012
    hand_tip  = wr + dir_arm * 0.072
    palm_pts = [
        (hand_base,                     0.020, 0.015),
        (hand_base + dir_arm * 0.024,   0.027, 0.016),
        (hand_base + dir_arm * 0.046,   0.024, 0.013),
        (hand_tip,                      0.011, 0.008),
    ]
    create_tube_along_points(f"Hand_Palm_{side}", palm_pts, 14, f"Forearm.{side}", MAT_SKIN)

    # Cute angled thumb pointing slightly forward-down
    thumb_root = hand_base + dir_arm * 0.018 + Vector((0.0, -0.014, 0.006))
    thumb_dir = (dir_arm * 0.55 + Vector((0.0, -0.75, 0.25))).normalized()
    thumb_pts = [
        (thumb_root,                    0.011, 0.010),
        (thumb_root + thumb_dir * 0.018, 0.010, 0.009),
        (thumb_root + thumb_dir * 0.032, 0.006, 0.006),
    ]
    create_tube_along_points(f"Hand_Thumb_{side}", thumb_pts, 10, f"Forearm.{side}", MAT_SKIN)

# --- 2F. PERNAS (MEIA-CALÇA TURQUESA) & BOTAS FLARE COM PÉTALAS E DETALHE ROSA ---
for side, s in (("L", 1), ("R", -1)):
    lx = s * 0.088
    leg_w = make_z_blend_weights([
        (0.00, f"Shin.{side}"),
        (0.34, f"Shin.{side}"),
        (0.45, f"Thigh.{side}"),
        (0.68, f"Thigh.{side}"),
    ])

    # Turquoise Tights / Leggings (upper thigh down into boot shaft)
    create_lathe_mesh(f"Leg_Tights_{side}", [
        (0.280, 0.046, 0.046, lx, 0.002),
        (0.360, 0.052, 0.052, lx, 0.002),
        (0.415, 0.051, 0.052, lx, 0.000),  # Knee
        (0.510, 0.060, 0.060, lx, 0.000),
        (0.610, 0.068, 0.068, lx, 0.000),
        (0.675, 0.070, 0.068, lx, 0.000),
    ], 20, leg_w, MAT_TURQUOISE)

    # Iconic White Flared Petal-Scalloped Boot Shaft!
    # theta = -pi/2 is straight front (-Y); +pi/2 is straight back (+Y)
    def boot_scallop_fn(r_idx, theta, x, y, z):
        # Front V-dip at top of boot (r_idx == 5 or 6)
        front_factor = max(0.0, -math.sin(theta))  # 1 at front (-Y), 0 at sides/back
        if r_idx >= 4:
            top_blend = (r_idx - 3) / 3.0
            # Iconic V-dip down at front shin, higher at sides/back
            z -= 0.068 * (front_factor ** 1.25) * top_blend
        # Scalloped 3-petal hem at bottom of flare (r_idx <= 1)
        if r_idx <= 1:
            bot_blend = 1.0 - r_idx * 0.5
            # Cute petal wave: higher arch at front instep & back heel, dipping petals at sides
            petal = math.cos(3.0 * (theta + math.pi / 2.0)) * 0.028
            z += petal * bot_blend
        return (x, y, z)

    create_lathe_mesh(f"Boot_Shaft_White_{side}", [
        (0.072, 0.098, 0.106, lx, 0.004),  # Bottom scalloped flare
        (0.115, 0.092, 0.098, lx, 0.004),
        (0.175, 0.078, 0.082, lx, 0.003),
        (0.245, 0.066, 0.068, lx, 0.002),
        (0.310, 0.060, 0.061, lx, 0.002),
        (0.358, 0.058, 0.059, lx, 0.001),
        (0.376, 0.056, 0.057, lx, 0.001),  # Top V-cut edge
    ], 28, f"Shin.{side}", MAT_BOOTS_WHITE, cap_bottom=True, cap_top=True, angle_fn=boot_scallop_fn)

    # Signature Pink V-Shaped Trim along the top rim of the boot!
    trim_pts = []
    segs_t = 28
    for i in range(segs_t + 1):
        th = (2.0 * math.pi * (i % segs_t)) / segs_t
        front_f = max(0.0, -math.sin(th))
        tz = 0.376 - 0.068 * (front_f ** 1.25)
        tx = lx + 0.0595 * math.cos(th)
        ty = 0.001 + 0.0605 * math.sin(th)
        trim_pts.append((Vector((tx, ty, tz)), 0.0075, 0.0065))
    create_tube_along_points(f"Boot_VTrim_Pink_{side}", trim_pts, 8, f"Shin.{side}", MAT_PINK, cap_start=False, cap_end=False)

    # Pink inner lining peeking at the lower back/side flare (matches profile view!)
    create_lathe_mesh(f"Boot_Lining_Pink_{side}", [
        (0.062, 0.086, 0.094, lx, 0.010),
        (0.105, 0.080, 0.086, lx, 0.008),
    ], 20, f"Shin.{side}", MAT_PINK)

    # Rounded White Shoe Upper
    bm_shoe = bmesh.new()
    bmesh.ops.create_uvsphere(bm_shoe, u_segments=20, v_segments=14, radius=1.0)
    for v in bm_shoe.verts:
        vx = v.co.x * 0.064 + lx
        vy = v.co.y * 0.094 - 0.022
        vz = v.co.z * 0.042 + 0.042
        if vz < 0.018:
            vz = 0.018
        v.co = Vector((vx, vy, vz))
    make_bmesh_obj(f"Boot_ShoeUpper_{side}", bm_shoe, f"Shin.{side}", MAT_BOOTS_WHITE)

    # Turquoise Sneaker Sole & Toe Bumper (feet firmly planted at Z = 0.000!)
    create_lathe_mesh(f"Boot_Sole_{side}", [
        (0.000, 0.065, 0.096, lx, -0.022),
        (0.012, 0.068, 0.099, lx, -0.022),
        (0.026, 0.066, 0.096, lx, -0.022),
    ], 22, f"Shin.{side}", MAT_SOLE_DARK)


# ==============================================================================
# 3. ARMATURE (Jade_Armature) + SOCKET UNIVERSAL JetpackSocket EM Chest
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


add_bone("Root",  (0, 0, 0.00), (0, 0, 0.15))
add_bone("Hips",  (0, 0, 0.72), (0, 0, 0.82), "Root")
add_bone("Spine", (0, 0, 0.82), (0, 0, 0.90), "Hips", True)
add_bone("Chest", (0, 0, 0.90), (0, 0, 1.03), "Spine", True)
add_bone("Neck",  (0, 0, 1.03), (0, 0, 1.09), "Chest", True)
add_bone("Head",  (0, 0, 1.09), (0, 0, 1.44), "Neck", True)

for side, s in (("L", 1), ("R", -1)):
    add_bone(f"UpperArm.{side}", (s * 0.118, 0, 0.978), (s * 0.242, 0, 0.858), "Chest")
    add_bone(f"Forearm.{side}",  (s * 0.242, 0, 0.858), (s * 0.365, 0, 0.735), f"UpperArm.{side}", True)
    add_bone(f"Thigh.{side}",    (s * 0.088, 0, 0.655), (s * 0.088, 0, 0.415), "Hips")
    add_bone(f"Shin.{side}",     (s * 0.088, 0, 0.415), (s * 0.088, 0, 0.020), f"Thigh.{side}", True)

bpy.ops.object.mode_set(mode='OBJECT')

# Create JetpackSocket Empty parented to Chest bone, flush with Jade's back!
# In Blender: Back is +Y, chest/scapula height is Z = 0.945, back surface at Y ~ +0.095 -> socket at Y = +0.102
socket_obj = bpy.data.objects.new("JetpackSocket", None)
socket_obj.empty_display_type = 'ARROWS'
socket_obj.empty_display_size = 0.08
jade_col.objects.link(socket_obj)
socket_obj.parent = arm_obj
socket_obj.parent_type = 'BONE'
socket_obj.parent_bone = "Chest"
# Place in world space cleanly (front aligned to Jade's front -Y, +Z up -> glTF +Y up)
socket_obj.matrix_world = Matrix.Translation((0.0, 0.102, 0.945))

# ==============================================================================
# 4. SKINNING SUAVE, JOIN & ABERTURA DE UVs LIMPAS (UVMap)
# ==============================================================================
for obj, weight_spec in parts:
    if isinstance(weight_spec, str):
        vg = obj.vertex_groups.new(name=weight_spec)
        vg.add([v.index for v in obj.data.vertices], 1.0, 'REPLACE')
    else:
        vg_cache = {}
        for v in obj.data.vertices:
            w_dict = weight_spec(v.co)
            total_w = sum(w_dict.values())
            if total_w <= 0:
                continue
            for bname, w in w_dict.items():
                if w <= 0.0001:
                    continue
                if bname not in vg_cache:
                    vg_cache[bname] = obj.vertex_groups.new(name=bname)
                vg_cache[bname].add([v.index], w / total_w, 'REPLACE')

bpy.ops.object.select_all(action='DESELECT')
for obj, _ in parts:
    obj.select_set(True)
bpy.context.view_layer.objects.active = parts[0][0]
bpy.ops.object.join()

jade_mesh = bpy.context.active_object
jade_mesh.name = "Jade_Mesh"
jade_mesh.data.name = "Jade_Mesh"
jade_mesh.parent = arm_obj
arm_mod = jade_mesh.modifiers.new("Armature", 'ARMATURE')
arm_mod.object = arm_obj

# Ensure clean UVMap across all polygons (ready for hand-painted textures!)
if not jade_mesh.data.uv_layers:
    jade_mesh.data.uv_layers.new(name="UVMap")
else:
    jade_mesh.data.uv_layers[0].name = "UVMap"

bpy.ops.object.select_all(action='DESELECT')
jade_mesh.select_set(True)
bpy.context.view_layer.objects.active = jade_mesh
bpy.ops.object.mode_set(mode='EDIT')
bpy.ops.mesh.select_all(action='SELECT')
bpy.ops.uv.smart_project(angle_limit=math.radians(66.0), island_margin=0.018, area_weight=0.0, correct_aspect=True, scale_to_bounds=True)
bpy.ops.object.mode_set(mode='OBJECT')

# ==============================================================================
# 5. ANIMAÇÕES (Idle, Run, Jump, Crouch, Dash, Heal + JetpackDash, Roll)
# ==============================================================================
bpy.ops.object.select_all(action='DESELECT')
arm_obj.select_set(True)
bpy.context.view_layer.objects.active = arm_obj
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


def set_rot(bname, rx_deg, ry_deg, rz_deg):
    arm_obj.pose.bones[bname].rotation_euler = (
        math.radians(rx_deg), math.radians(ry_deg), math.radians(rz_deg)
    )


def set_loc(bname, x, y, z):
    arm_obj.pose.bones[bname].location = (x, y, z)


def build_action(name, end_frame, fn):
    act = bpy.data.actions.new(name=name)
    arm_obj.animation_data_create()
    arm_obj.animation_data.action = act
    reset_pose()
    fn()
    for fcu in act.fcurves:
        for kp in fcu.keyframe_points:
            kp.interpolation = 'BEZIER'
            kp.handle_left_type = 'AUTO_CLAMPED'
            kp.handle_right_type = 'AUTO_CLAMPED'
    track = arm_obj.animation_data.nla_tracks.new()
    track.name = name
    strip = track.strips.new(name, 1, act)
    strip.action_frame_start = 1
    strip.action_frame_end = end_frame
    arm_obj.animation_data.action = None
    reset_pose()


def anim_idle():
    for f, dz, chest_x, head_y, arm_z in [
        (1,  0.000,  0.0,  0.0,  0.0),
        (12, 0.012, -2.5,  3.2, -3.5),
        (24, 0.000,  0.0,  0.0,  0.0),
        (36, 0.012, -2.5, -3.2, -3.5),
        (48, 0.000,  0.0,  0.0,  0.0),
    ]:
        reset_pose()
        set_loc("Hips", 0, 0, dz)
        set_rot("Chest", chest_x, 0, 0)
        set_rot("Head", -chest_x * 0.5, head_y, 0)
        set_rot("UpperArm.L", 0, 0, arm_z)
        set_rot("UpperArm.R", 0, 0, -arm_z)
        key_all(f)


def anim_run():
    poses = [
        (1,  0.022, 14,  38, -26, -34, -10, -28,  28),
        (5, -0.018, 16,   6, -46,   6, -16,   0,   0),
        (9,  0.022, 14, -34, -10,  38, -26,  28, -28),
        (13,-0.018, 16,   6, -16,   6, -46,   0,   0),
        (16, 0.022, 14,  38, -26, -34, -10, -28,  28),
    ]
    for f, dz, lean, tl, sl, tr, sr, al, ar in poses:
        reset_pose()
        set_loc("Hips", 0, 0, dz)
        set_rot("Spine", lean, 0, 0)
        set_rot("Head", -lean * 0.65, 0, 0)
        set_rot("Thigh.L", tl, 0, 0); set_rot("Shin.L", sl, 0, 0)
        set_rot("Thigh.R", tr, 0, 0); set_rot("Shin.R", sr, 0, 0)
        set_rot("UpperArm.L", al, 0, -14); set_rot("Forearm.L", 26, 0, 0)
        set_rot("UpperArm.R", ar, 0,  14); set_rot("Forearm.R", 26, 0, 0)
        key_all(f)


def anim_jump():
    reset_pose()
    set_loc("Hips", 0, 0, -0.08)
    set_rot("Spine", 10, 0, 0)
    set_rot("Thigh.L", 30, 0, 0); set_rot("Shin.L", -52, 0, 0)
    set_rot("Thigh.R", 30, 0, 0); set_rot("Shin.R", -52, 0, 0)
    set_rot("UpperArm.L", 16, 0, -10); set_rot("UpperArm.R", 16, 0, 10)
    key_all(1)
    reset_pose()
    set_loc("Hips", 0, 0, 0.14)
    set_rot("Chest", -8, 0, 0)
    set_rot("Thigh.L", 26, 0, 0); set_rot("Shin.L", -44, 0, 0)
    set_rot("Thigh.R", -16, 0, 0); set_rot("Shin.R", -20, 0, 0)
    set_rot("UpperArm.L", -22, 0, 26); set_rot("UpperArm.R", -22, 0, -26)
    key_all(9)
    reset_pose()
    key_all(18)


def anim_crouch():
    for f, dz, breath in [(1, -0.22, 0.0), (16, -0.235, -2.5), (32, -0.22, 0.0)]:
        reset_pose()
        set_loc("Hips", 0, 0.03, dz)
        set_rot("Spine", 22 + breath, 0, 0)
        set_rot("Chest", 8, 0, 0)
        set_rot("Head", -24, 0, 0)
        set_rot("Thigh.L", 52, 0, -8); set_rot("Shin.L", -86, 0, 0)
        set_rot("Thigh.R", 42, 0,  8); set_rot("Shin.R", -76, 0, 0)
        set_rot("UpperArm.L", 18, 0, -16); set_rot("Forearm.L", 28, 0, 0)
        set_rot("UpperArm.R", 18, 0,  16); set_rot("Forearm.R", 28, 0, 0)
        key_all(f)


def anim_dash():
    for f, tilt, spread in [(1, 24, 18), (6, 38, 28), (12, 24, 18)]:
        reset_pose()
        set_loc("Hips", 0, 0, 0.09)
        set_rot("Hips", tilt, 0, 0)
        set_rot("Head", -tilt * 0.75, 0, 0)
        set_rot("UpperArm.L", 28, 0, -spread)
        set_rot("UpperArm.R", 28, 0,  spread)
        set_rot("Thigh.L", -20, 0, 0); set_rot("Shin.L", -28, 0, 0)
        set_rot("Thigh.R", -12, 0, 0); set_rot("Shin.R", -20, 0, 0)
        key_all(f)


def anim_roll():
    for f, pitch, dz in [(1, 0, 0), (4, 110, -0.20), (8, 235, -0.22), (12, 360, 0)]:
        reset_pose()
        set_loc("Hips", 0, 0, dz)
        set_rot("Hips", pitch, 0, 0)
        set_rot("Thigh.L", 45, 0, 0); set_rot("Shin.L", -75, 0, 0)
        set_rot("Thigh.R", 45, 0, 0); set_rot("Shin.R", -75, 0, 0)
        set_rot("UpperArm.L", 35, 0, -25); set_rot("UpperArm.R", 35, 0, 25)
        key_all(f)


def anim_heal():
    for f, dz, lift in [(1, 0.0, 0), (8, 0.035, 48), (16, 0.045, 58), (24, 0.0, 0)]:
        reset_pose()
        set_loc("Hips", 0, 0, dz)
        set_rot("Chest", -lift * 0.14, 0, 0)
        set_rot("Head", -lift * 0.10, 0, 0)
        set_rot("UpperArm.L", -lift, 0,  22); set_rot("Forearm.L", -22, 0, 0)
        set_rot("UpperArm.R", -lift, 0, -22); set_rot("Forearm.R", -22, 0, 0)
        key_all(f)


build_action("Idle",        48, anim_idle)
build_action("Run",         16, anim_run)
build_action("Jump",        18, anim_jump)
build_action("Crouch",      32, anim_crouch)
build_action("Dash",        12, anim_dash)
build_action("Heal",        24, anim_heal)
build_action("JetpackDash", 12, anim_dash)
build_action("Roll",        12, anim_roll)

bpy.ops.object.mode_set(mode='OBJECT')

# ==============================================================================
# 6. EXPORTAÇÃO GLB PARA GODOT 4.8
# ==============================================================================
bpy.ops.object.select_all(action='DESELECT')
arm_obj.select_set(True)
jade_mesh.select_set(True)
socket_obj.select_set(True)
bpy.context.view_layer.objects.active = arm_obj

bpy.ops.export_scene.gltf(
    filepath=OUT_GLB,
    export_format='GLB',
    use_selection=True,
    export_apply=False,
    export_texcoords=True,
    export_normals=True,
    export_materials='EXPORT',
    export_skins=True,
    export_animations=True,
    export_nla_strips=True,
    export_animation_mode='NLA_TRACKS',
    export_yup=True,
)

# Print mesh stats
mesh_data = jade_mesh.data
mesh_data.calc_loop_triangles()
print(f"[JADE v2] Exported {OUT_GLB}")
print(f"[JADE v2] Verts: {len(mesh_data.vertices)} | Tris: {len(mesh_data.loop_triangles)} | Mats: {len(mesh_data.materials)}")
print(f"[JADE v2] UV layers: {[u.name for u in mesh_data.uv_layers]}")
print(f"[JADE v2] JetpackSocket world pos (Blender): {tuple(round(c, 4) for c in socket_obj.matrix_world.translation)}")
print(f"[JADE v2] Actions: {[t.name for t in arm_obj.animation_data.nla_tracks]}")

# ==============================================================================
# 7. RENDER DE APRESENTAÇÃO LADO A LADO (FRENTE + COSTAS) — 1600x900
# ==============================================================================
scene.render.engine = 'BLENDER_EEVEE_NEXT'
scene.eevee.taa_render_samples = 48
scene.render.resolution_x = 1600
scene.render.resolution_y = 900
scene.render.film_transparent = False
scene.view_settings.view_transform = 'AgX'
scene.view_settings.look = 'AgX - Punchy'

# Show clean rest A-pose in the studio render (animations are already exported in jade.glb!)
arm_obj.data.pose_position = 'REST'

world = bpy.data.worlds.new("StudioWorld")
scene.world = world
world.use_nodes = True
wn = world.node_tree.nodes
bg = wn.get("Background")
bg.inputs["Color"].default_value = (*srgb(0.07, 0.10, 0.16), 1.0)
bg.inputs["Strength"].default_value = 0.65

# Move original character to left (-0.56) with slight 3/4 front angle,
# and create a display-only copy on the right (+0.56) showing the clean back!
arm_obj.location = (-0.56, 0.0, 0.0)
arm_obj.rotation_euler = (0.0, 0.0, math.radians(-12.0))

mesh_back = jade_mesh.copy()
mesh_back.data = jade_mesh.data.copy()
mesh_back.name = "Jade_Back_Preview"
mesh_back.parent = None
mesh_back.modifiers.clear()
jade_col.objects.link(mesh_back)
mesh_back.location = (0.56, 0.0, 0.0)
mesh_back.rotation_euler = (0.0, 0.0, math.radians(180.0 - 12.0))

# Studio Pedestals (one under each view)
mat_ped = make_mat("Studio_Pedestal", (0.14, 0.19, 0.26), roughness=0.35, metallic=0.25)
mat_rim = make_mat("Studio_Rim", (0.28, 0.86, 0.80), roughness=0.20, emission=(0.28, 0.86, 0.80), emission_strength=1.5)
for px in (-0.56, 0.56):
    bpy.ops.mesh.primitive_cylinder_add(vertices=48, radius=0.44, depth=0.04, location=(px, 0.0, -0.02))
    ped = bpy.context.active_object
    ped.data.materials.append(mat_ped)
    bpy.ops.mesh.primitive_torus_add(major_radius=0.43, minor_radius=0.008, major_segments=48, minor_segments=12, location=(px, 0.0, 0.001))
    rim = bpy.context.active_object
    rim.data.materials.append(mat_rim)

# Studio Floor
bpy.ops.mesh.primitive_plane_add(size=12.0, location=(0.0, 0.0, -0.04))
floor = bpy.context.active_object
floor.data.materials.append(make_mat("Studio_Floor", (0.07, 0.10, 0.15), roughness=0.65))

# 3-Point Studio Lighting
def add_light(name, ltype, loc, rot_deg, energy, color=(1, 1, 1), size=2.2):
    ldata = bpy.data.lights.new(name=name, type=ltype)
    ldata.energy = energy
    ldata.color = color
    if ltype == 'AREA':
        ldata.size = size
    lobj = bpy.data.objects.new(name=name, object_data=ldata)
    scene.collection.objects.link(lobj)
    lobj.location = loc
    lobj.rotation_euler = tuple(math.radians(a) for a in rot_deg)
    return lobj

add_light("KeyLight",  'AREA', (0.9, -3.6, 2.6), (56, 0,  15), 210, (1.00, 0.97, 0.94), size=2.8)
add_light("FillLight", 'AREA', (-2.6, -2.4, 1.7), (64, 0, -45), 115, (0.84, 0.93, 1.00), size=3.2)
add_light("RimLight",  'AREA', (0.0,  2.9, 2.5), (118, 0, 180), 190, (0.72, 0.94, 1.00), size=3.2)

# Camera framing both Front (left) and Back (right) head-to-toe with studio margin
cam_data = bpy.data.cameras.new("PreviewCam")
cam_data.lens = 50
cam_obj = bpy.data.objects.new("PreviewCam", cam_data)
scene.collection.objects.link(cam_obj)
scene.camera = cam_obj
cam_obj.location = (0.0, -4.15, 0.92)
direction = Vector((0.0, 0.0, 0.78)) - cam_obj.location
cam_obj.rotation_euler = direction.to_track_quat('-Z', 'Y').to_euler()

scene.render.filepath = OUT_PREVIEW
bpy.ops.render.render(write_still=True)
print(f"[JADE v2] Rendered {OUT_PREVIEW}")
