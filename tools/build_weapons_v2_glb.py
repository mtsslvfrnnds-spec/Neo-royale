#!/usr/bin/env python3
"""
Neo Royale - 5 Armas v2 (fieis a ficha oficial weapons-oficial-ref.jpg)

Uso:
  /home/box/tools/blender/blender -b --factory-startup --python tools/build_weapons_v2_glb.py

Saidas:
  assets/weapons/ar_neo.glb
  assets/weapons/smg_viper.glb
  assets/weapons/shotgun_titan.glb
  assets/weapons/sniper_nova.glb
  assets/weapons/pistol_pulse.glb
  design/weapons_v2_preview.png (1600x900)

Convencao de eixos (Blender Z-up -> glTF Y-up com export_yup=True):
  Blender +Y -> glTF -Z (frente / cano)
  Blender +Z -> glTF +Y (topo)
  Blender +X -> glTF +X (direita)
"""

import json
import math
import os
import struct
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
OUT_DIR = os.path.join(ROOT, "assets", "weapons")
PREVIEW = os.path.join(ROOT, "design", "weapons_v2_preview.png")

SMOOTH_ANGLE = math.radians(38.0)


# ============================================================================
# Cena e Materiais (paleta unificada da ficha oficial)
# ============================================================================
def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for coll in (bpy.data.meshes, bpy.data.materials, bpy.data.objects, bpy.data.lights, bpy.data.cameras):
        for item in list(coll):
            coll.remove(item)


def srgb(hex_color):
    hex_color = hex_color.lstrip("#")
    out = []
    for i in (0, 2, 4):
        c = int(hex_color[i:i + 2], 16) / 255.0
        out.append(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4)
    return tuple(out)


def make_mat(name, color, metallic=0.0, roughness=0.45, emission=None, strength=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    base = srgb(color)
    bsdf.inputs["Base Color"].default_value = (*base, 1.0)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if emission is not None:
        e = srgb(emission)
        bsdf.inputs["Emission Color"].default_value = (*e, 1.0)
        bsdf.inputs["Emission Strength"].default_value = strength
        m.diffuse_color = (*e, 1.0)
    else:
        m.diffuse_color = (*base, 1.0)
    return m


# Indices de material fixos em todas as malhas
M_WHITE = 0    # Mat_ArmorWhite
M_DARK = 1     # Mat_GunmetalDark
M_SLATE = 2    # Mat_FrameSlate
M_RUBBER = 3   # Mat_RubberDark
M_ORANGE = 4   # Mat_AccentOrange
M_CYAN = 5     # Mat_GlowCyan
M_LENS = 6     # Mat_OpticLens


def create_palette():
    return [
        make_mat("Mat_ArmorWhite",   "#dde3ea", metallic=0.18, roughness=0.34),
        make_mat("Mat_GunmetalDark", "#333944", metallic=0.68, roughness=0.40),
        make_mat("Mat_FrameSlate",   "#505968", metallic=0.52, roughness=0.38),
        make_mat("Mat_RubberDark",   "#20242c", metallic=0.08, roughness=0.76),
        make_mat("Mat_AccentOrange", "#de7b28", metallic=0.30, roughness=0.36),
        make_mat("Mat_GlowCyan",     "#0c3e4f", metallic=0.05, roughness=0.22, emission="#32e8ff", strength=5.5),
        make_mat("Mat_OpticLens",    "#092230", metallic=0.25, roughness=0.08, emission="#24c8ee", strength=1.8),
    ]


# ============================================================================
# Helpers geometricos (bmesh)
# ============================================================================
def _assign_mat(faces, mat_idx):
    for f in faces:
        f.material_index = mat_idx


def add_box(bm, y0, y1, z0, z1, hx, mat_idx, cx=0.0, chamfer=0.0):
    if y1 < y0:
        y0, y1 = y1, y0
    if z1 < z0:
        z0, z1 = z1, z0
    if hx <= 0:
        return []
    if chamfer > 0.0:
        c = min(chamfer, (y1 - y0) * 0.35, (z1 - z0) * 0.35, hx * 0.6)
        pts = [
            (y0 + c, z0), (y1 - c, z0), (y1, z0 + c), (y1, z1 - c),
            (y1 - c, z1), (y0 + c, z1), (y0, z1 - c), (y0, z0 + c),
        ]
        return add_profile(bm, pts, cx - hx, cx + hx, mat_idx)
    sx, sy, sz = hx * 2.0, y1 - y0, z1 - z0
    mx, my, mz = cx, (y0 + y1) * 0.5, (z0 + z1) * 0.5
    mat = Matrix.Translation((mx, my, mz)) @ Matrix.Diagonal((sx, sy, sz, 1.0))
    ret = bmesh.ops.create_cube(bm, size=1.0, matrix=mat)
    verts = ret["verts"]
    faces = list({f for v in verts for f in v.link_faces})
    _assign_mat(faces, mat_idx)
    return faces


def add_sym_box(bm, y0, y1, z0, z1, x_in, x_out, mat_idx, chamfer=0.0):
    hx = (x_out - x_in) * 0.5
    cx = (x_in + x_out) * 0.5
    f1 = add_box(bm, y0, y1, z0, z1, hx, mat_idx, cx=cx, chamfer=chamfer)
    f2 = add_box(bm, y0, y1, z0, z1, hx, mat_idx, cx=-cx, chamfer=chamfer)
    return f1 + f2


def add_profile(bm, pts_yz, x0, x1, mat_idx, bevel_x=0.0):
    if x1 < x0:
        x0, x1 = x1, x0
    n = len(pts_yz)
    if n < 3:
        return []
    area = 0.0
    for i in range(n):
        y1_, z1_ = pts_yz[i]
        y2_, z2_ = pts_yz[(i + 1) % n]
        area += (y1_ * z2_ - y2_ * z1_)
    pts = list(pts_yz) if area > 0 else list(reversed(pts_yz))

    if bevel_x > 0.0 and (x1 - x0) > bevel_x * 2.5:
        cy = sum(p[0] for p in pts) / n
        cz = sum(p[1] for p in pts) / n
        inset = []
        for y, z in pts:
            dy, dz = y - cy, z - cz
            d = math.hypot(dy, dz) or 1.0
            s = max(0.2, (d - bevel_x * 0.85) / d)
            inset.append((cy + dy * s, cz + dz * s))
        layers = [
            (x0, inset),
            (x0 + bevel_x, pts),
            (x1 - bevel_x, pts),
            (x1, inset),
        ]
        rings = [[bm.verts.new((x, y, z)) for (y, z) in lpts] for (x, lpts) in layers]
        faces = []
        try:
            faces.append(bm.faces.new(list(reversed(rings[0]))))
        except ValueError:
            pass
        try:
            faces.append(bm.faces.new(rings[-1]))
        except ValueError:
            pass
        for li in range(len(rings) - 1):
            rA, rB = rings[li], rings[li + 1]
            for i in range(n):
                j = (i + 1) % n
                try:
                    faces.append(bm.faces.new((rA[i], rA[j], rB[j], rB[i])))
                except ValueError:
                    pass
        _assign_mat(faces, mat_idx)
        return faces

    v0 = [bm.verts.new((x0, y, z)) for (y, z) in pts]
    v1 = [bm.verts.new((x1, y, z)) for (y, z) in pts]
    faces = []
    try:
        faces.append(bm.faces.new(list(reversed(v0))))
    except ValueError:
        pass
    try:
        faces.append(bm.faces.new(v1))
    except ValueError:
        pass
    for i in range(n):
        j = (i + 1) % n
        try:
            faces.append(bm.faces.new((v0[i], v0[j], v1[j], v1[i])))
        except ValueError:
            pass
    _assign_mat(faces, mat_idx)
    return faces


def add_sym_profile(bm, pts_yz, x_in, x_out, mat_idx):
    f1 = add_profile(bm, pts_yz, x_in, x_out, mat_idx)
    f2 = add_profile(bm, pts_yz, -x_out, -x_in, mat_idx)
    return f1 + f2


def add_strip_path(bm, path_yz, half_w, x_in, x_out, mat_idx, symmetric=True):
    faces = []
    for i in range(len(path_yz) - 1):
        y0, z0 = path_yz[i]
        y1, z1 = path_yz[i + 1]
        dy, dz = y1 - y0, z1 - z0
        L = math.hypot(dy, dz)
        if L < 1e-6:
            continue
        ny, nz = -dz / L * half_w, dy / L * half_w
        ey, ez = dy / L * (half_w * 0.7), dz / L * (half_w * 0.7)
        p0y, p0z = y0 - (ey if i > 0 else 0.0), z0 - (ez if i > 0 else 0.0)
        p1y, p1z = y1 + (ey if i < len(path_yz) - 2 else 0.0), z1 + (ez if i < len(path_yz) - 2 else 0.0)
        quad = [
            (p0y - ny, p0z - nz),
            (p1y - ny, p1z - nz),
            (p1y + ny, p1z + nz),
            (p0y + ny, p0z + nz),
        ]
        if symmetric:
            faces.extend(add_sym_profile(bm, quad, x_in, x_out, mat_idx))
        else:
            faces.extend(add_profile(bm, quad, x_in, x_out, mat_idx))
    return faces


def add_cyl_y(bm, y0, y1, cz, r0, r1=None, segs=16, cx=0.0, mat_idx=M_DARK):
    if r1 is None:
        r1 = r0
    if y1 < y0:
        y0, y1 = y1, y0
    depth = y1 - y0
    my = (y0 + y1) * 0.5
    mat = Matrix.Translation((cx, my, cz)) @ Matrix.Rotation(math.radians(-90.0), 4, "X")
    ret = bmesh.ops.create_cone(
        bm, cap_ends=True, cap_tris=False, segments=segs,
        radius1=r0, radius2=r1, depth=depth, matrix=mat
    )
    faces = list({f for v in ret["verts"] for f in v.link_faces})
    _assign_mat(faces, mat_idx)
    return faces


def add_cyl_x(bm, x0, x1, cy, cz, r0, r1=None, segs=12, mat_idx=M_DARK):
    if r1 is None:
        r1 = r0
    if x1 < x0:
        x0, x1 = x1, x0
    depth = x1 - x0
    mx = (x0 + x1) * 0.5
    mat = Matrix.Translation((mx, cy, cz)) @ Matrix.Rotation(math.radians(90.0), 4, "Y")
    ret = bmesh.ops.create_cone(
        bm, cap_ends=True, cap_tris=False, segments=segs,
        radius1=r0, radius2=r1, depth=depth, matrix=mat
    )
    faces = list({f for v in ret["verts"] for f in v.link_faces})
    _assign_mat(faces, mat_idx)
    return faces


def add_cyl_z(bm, z0, z1, cy, r0, r1=None, segs=12, cx=0.0, mat_idx=M_DARK):
    if r1 is None:
        r1 = r0
    if z1 < z0:
        z0, z1 = z1, z0
    depth = z1 - z0
    mz = (z0 + z1) * 0.5
    mat = Matrix.Translation((cx, cy, mz))
    ret = bmesh.ops.create_cone(
        bm, cap_ends=True, cap_tris=False, segments=segs,
        radius1=r0, radius2=r1, depth=depth, matrix=mat
    )
    faces = list({f for v in ret["verts"] for f in v.link_faces})
    _assign_mat(faces, mat_idx)
    return faces


def add_rail_y(bm, y0, y1, z_base, hx, h_base, h_tooth, pitch, mat_idx=M_DARK, invert=False):
    sgn = -1.0 if invert else 1.0
    add_box(bm, y0, y1, z_base, z_base + sgn * h_base, hx * 0.85, mat_idx)
    y = y0 + pitch * 0.3
    tooth_len = pitch * 0.52
    while y + tooth_len <= y1 - pitch * 0.15:
        add_box(
            bm, y, y + tooth_len,
            z_base + sgn * h_base, z_base + sgn * (h_base + h_tooth),
            hx, mat_idx
        )
        y += pitch


def add_curved_mag(bm, y_top, z_top, length, width_y, hx, angle_deg, curve_deg,
                   mat_body=M_DARK, mat_cyan=M_CYAN, mat_base=M_ORANGE, segs=4):
    rad0 = math.radians(angle_deg)
    rad_step = math.radians(curve_deg) / max(1, segs)
    seg_len = length / segs
    cy, cz = y_top, z_top
    pts_left = []
    pts_right = []
    for i in range(segs + 1):
        a = rad0 + rad_step * i
        dy_dir = math.sin(a)
        dz_dir = -math.cos(a)
        ny, nz = math.cos(a) * (width_y * 0.5), math.sin(a) * (width_y * 0.5)
        pts_left.append((cy - ny, cz - nz))
        pts_right.append((cy + ny, cz + nz))
        if i < segs:
            cy += dy_dir * seg_len
            cz += dz_dir * seg_len
    poly = pts_left + list(reversed(pts_right))
    add_profile(bm, poly, -hx, hx, mat_body, bevel_x=min(0.0025, hx * 0.25))

    if mat_cyan is not None:
        strip_pts = []
        for i in range(len(pts_left)):
            if i == 0:
                continue
            ly, lz = pts_left[i]
            ry, rz = pts_right[i]
            t = 0.38
            strip_pts.append((ly + (ry - ly) * t, lz + (rz - lz) * t))
        if len(strip_pts) >= 2:
            ly0, lz0 = pts_left[0]
            ry0, rz0 = pts_right[0]
            t = 0.38
            p0 = (ly0 + (ry0 - ly0) * t, lz0 + (rz0 - lz0) * t)
            p1 = strip_pts[0]
            start = (p0[0] * 0.65 + p1[0] * 0.35, p0[1] * 0.65 + p1[1] * 0.35)
            path = [start] + strip_pts[:-1] + [
                (strip_pts[-2][0] * 0.25 + strip_pts[-1][0] * 0.75,
                 strip_pts[-2][1] * 0.25 + strip_pts[-1][1] * 0.75)
            ]
            add_strip_path(bm, path, width_y * 0.11, hx - 0.0005, hx + 0.0018, mat_cyan, symmetric=True)

    if mat_base is not None:
        a_end = rad0 + rad_step * segs
        dy_dir = math.sin(a_end)
        dz_dir = -math.cos(a_end)
        ny, nz = math.cos(a_end) * (width_y * 0.56), math.sin(a_end) * (width_y * 0.56)
        by, bz = cy, cz
        bh = 0.014
        base_poly = [
            (by - ny, bz - nz),
            (by + ny, bz + nz),
            (by + ny + dy_dir * bh, bz + nz + dz_dir * bh),
            (by - ny + dy_dir * bh, bz - nz + dz_dir * bh),
        ]
        add_profile(bm, base_poly, -(hx + 0.002), (hx + 0.002), mat_base, bevel_x=0.002)


# ============================================================================
# Acabamento: UVs cubicas limpas, Bevel, Smooth by angle, Pivot local
# ============================================================================
def apply_box_uvs(bm, uv_scale=2.0):
    uv_layer = bm.loops.layers.uv.verify()
    for f in bm.faces:
        nx, ny, nz = abs(f.normal.x), abs(f.normal.y), abs(f.normal.z)
        for loop in f.loops:
            co = loop.vert.co
            if nx >= ny and nx >= nz:
                u, v = co.y * uv_scale, co.z * uv_scale
            elif ny >= nx and ny >= nz:
                u, v = co.x * uv_scale, co.z * uv_scale
            else:
                u, v = co.x * uv_scale, co.y * uv_scale
            loop[uv_layer].uv = (u + 0.5, v + 0.5)


def build_mesh_object(name, bm, mats, pivot=(0.0, 0.0, 0.0), parent=None,
                      bevel_width=0.0016, bevel_segments=1):
    px, py, pz = pivot
    if px != 0.0 or py != 0.0 or pz != 0.0:
        bmesh.ops.translate(bm, verts=bm.verts, vec=Vector((-px, -py, -pz)))

    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.00015)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    apply_box_uvs(bm, uv_scale=1.8)

    mesh = bpy.data.meshes.new(name + "_Mesh")
    bm.to_mesh(mesh)
    bm.free()

    for m in mats:
        mesh.materials.append(m)

    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    obj.location = (px, py, pz)

    if parent is not None:
        obj.parent = parent
        obj.matrix_parent_inverse = parent.matrix_world.inverted()

    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj

    if bevel_width > 0.0:
        mod = obj.modifiers.new("Bevel", "BEVEL")
        mod.width = bevel_width
        mod.segments = bevel_segments
        mod.limit_method = "ANGLE"
        mod.angle_limit = math.radians(82.0)
        mod.harden_normals = False
        mod.use_clamp_overlap = True
        bpy.ops.object.modifier_apply(modifier=mod.name)

    bm2 = bmesh.new()
    bm2.from_mesh(obj.data)
    bmesh.ops.recalc_face_normals(bm2, faces=bm2.faces)
    apply_box_uvs(bm2, uv_scale=1.8)
    bm2.to_mesh(obj.data)
    bm2.free()

    try:
        bpy.ops.object.shade_smooth_by_angle(angle=SMOOTH_ANGLE)
    except Exception:
        bpy.ops.object.shade_smooth()

    return obj


def add_empty(name, loc, parent):
    emp = bpy.data.objects.new(name, None)
    emp.empty_display_type = "PLAIN_AXES"
    emp.empty_display_size = 0.04
    bpy.context.scene.collection.objects.link(emp)
    emp.location = loc
    emp.parent = parent
    emp.matrix_parent_inverse = parent.matrix_world.inverted()
    return emp


# ============================================================================
# 1. AR_NEO (~0.84 m)
#    Body + Magazine + Bolt + MuzzlePoint + GripPoint
# ============================================================================
def build_ar_neo(mats):
    bm_body = bmesh.new()

    # Coronha vazada triangular (y: -0.37 .. -0.14)
    add_box(bm_body, -0.370, -0.354, -0.075, 0.042, 0.017, M_RUBBER, chamfer=0.003)
    add_box(bm_body, -0.354, -0.336, -0.074, 0.044, 0.018, M_ORANGE, chamfer=0.002)
    add_box(bm_body, -0.336, -0.312, -0.074, 0.044, 0.019, M_DARK, chamfer=0.003)
    add_profile(bm_body, [
        (-0.336, 0.022), (-0.155, 0.022), (-0.142, 0.048), (-0.326, 0.048)
    ], -0.019, 0.019, M_WHITE, bevel_x=0.003)
    add_box(bm_body, -0.320, -0.135, 0.004, 0.026, 0.017, M_SLATE, chamfer=0.002)
    add_profile(bm_body, [
        (-0.322, -0.072), (-0.285, -0.072), (-0.155, 0.006), (-0.185, 0.006)
    ], -0.015, 0.015, M_DARK, bevel_x=0.002)
    add_box(bm_body, -0.158, -0.125, -0.018, 0.042, 0.020, M_DARK, chamfer=0.003)

    # Receptor inferior + empunhadura + guarda-mato + gatilho
    add_profile(bm_body, [
        (-0.130, -0.036), (0.095, -0.036), (0.112, -0.010), (0.112, 0.015),
        (-0.130, 0.015)
    ], -0.021, 0.021, M_DARK, bevel_x=0.003)
    add_profile(bm_body, [
        (0.012, -0.056), (0.098, -0.046), (0.106, -0.010), (0.012, -0.010)
    ], -0.023, 0.023, M_SLATE, bevel_x=0.003)
    add_profile(bm_body, [
        (-0.088, -0.032), (-0.040, -0.032), (-0.082, -0.138), (-0.128, -0.126)
    ], -0.017, 0.017, M_DARK, bevel_x=0.003)
    add_sym_profile(bm_body, [
        (-0.085, -0.044), (-0.054, -0.044), (-0.086, -0.124), (-0.116, -0.116)
    ], 0.016, 0.019, M_RUBBER)
    add_box(bm_body, -0.055, 0.016, -0.056, -0.048, 0.009, M_DARK)
    add_box(bm_body, 0.008, 0.016, -0.056, -0.030, 0.009, M_DARK)
    add_profile(bm_body, [
        (-0.025, -0.028), (-0.016, -0.028), (-0.026, -0.050), (-0.034, -0.048)
    ], -0.004, 0.004, M_ORANGE)
    add_sym_box(bm_body, -0.072, -0.044, -0.008, 0.001, 0.020, 0.024, M_ORANGE)
    add_sym_box(bm_body, 0.022, 0.042, -0.018, -0.008, 0.020, 0.024, M_ORANGE)

    # Receptor superior BRANCO + faixa diagonal laranja
    add_profile(bm_body, [
        (-0.132, 0.006), (0.125, 0.006), (0.140, 0.018), (0.315, 0.018),
        (0.326, 0.038), (0.312, 0.060), (-0.110, 0.060), (-0.132, 0.042)
    ], -0.022, 0.022, M_WHITE, bevel_x=0.004)
    add_sym_profile(bm_body, [
        (-0.010, 0.024), (0.088, 0.024), (0.088, 0.044), (-0.010, 0.044)
    ], 0.020, 0.0235, M_SLATE)
    add_sym_profile(bm_body, [
        (0.105, 0.059), (0.135, 0.059), (0.168, 0.022), (0.138, 0.022)
    ], 0.021, 0.0242, M_ORANGE)
    add_box(bm_body, 0.108, 0.138, 0.058, 0.062, 0.021, M_ORANGE)

    # Linha emissiva CIANO em Z na lateral
    cyan_path = [
        (-0.105, 0.042), (-0.065, 0.042), (-0.032, 0.016),
        (0.085, 0.016), (0.115, 0.034), (0.295, 0.034)
    ]
    add_strip_path(bm_body, cyan_path, 0.0045, 0.0215, 0.025, M_CYAN, symmetric=True)

    # Handguard ventilado escuro + Foregrip angular triangular (AFG)
    add_profile(bm_body, [
        (0.112, -0.024), (0.312, -0.024), (0.324, 0.004), (0.312, 0.022),
        (0.125, 0.022), (0.112, 0.008)
    ], -0.023, 0.023, M_DARK, bevel_x=0.003)
    for i in range(4):
        vy = 0.215 + i * 0.022
        add_sym_box(bm_body, vy, vy + 0.010, 0.022, 0.046, 0.021, 0.025, M_DARK)
    add_rail_y(bm_body, 0.130, 0.305, -0.024, 0.013, 0.004, 0.005, 0.026, M_DARK, invert=True)

    # Foregrip Angular Triangular (AFG) vazado
    add_profile(bm_body, [
        (0.148, -0.028), (0.180, -0.028), (0.220, -0.095), (0.190, -0.102)
    ], -0.015, 0.015, M_SLATE, bevel_x=0.002)
    add_profile(bm_body, [
        (0.190, -0.102), (0.220, -0.095), (0.298, -0.028), (0.264, -0.028)
    ], -0.015, 0.015, M_DARK, bevel_x=0.002)
    add_box(bm_body, 0.148, 0.298, -0.038, -0.026, 0.016, M_DARK, chamfer=0.002)

    # Trilho Picatinny superior + alca/massa de mira
    add_rail_y(bm_body, -0.100, 0.305, 0.060, 0.013, 0.005, 0.005, 0.024, M_DARK)
    add_profile(bm_body, [(-0.112, 0.060), (-0.088, 0.060), (-0.095, 0.078), (-0.108, 0.078)], -0.012, 0.012, M_SLATE)
    add_profile(bm_body, [(0.285, 0.060), (0.312, 0.060), (0.304, 0.080), (0.292, 0.080)], -0.010, 0.010, M_SLATE)
    add_box(bm_body, 0.295, 0.303, 0.074, 0.082, 0.004, M_ORANGE)

    # Mira otica compacta acoplada no trilho
    add_box(bm_body, -0.048, 0.052, 0.065, 0.082, 0.016, M_DARK, chamfer=0.002)
    add_cyl_y(bm_body, -0.055, 0.042, 0.102, 0.021, 0.021, segs=16, mat_idx=M_SLATE)
    add_cyl_y(bm_body, -0.064, -0.050, 0.102, 0.023, 0.023, segs=16, mat_idx=M_DARK)
    add_profile(bm_body, [
        (0.010, 0.080), (0.062, 0.080), (0.076, 0.125), (0.026, 0.125)
    ], -0.024, 0.024, M_WHITE, bevel_x=0.004)
    add_cyl_y(bm_body, 0.058, 0.066, 0.102, 0.016, 0.016, segs=14, mat_idx=M_LENS)
    add_cyl_y(bm_body, -0.066, -0.060, 0.102, 0.017, 0.017, segs=14, mat_idx=M_LENS)
    add_cyl_z(bm_body, 0.118, 0.130, -0.012, 0.010, segs=12, mat_idx=M_DARK)

    # Cano + Freio de boca tatico (y: 0.315 .. 0.470) -> total ~0.84 m
    add_cyl_y(bm_body, 0.315, 0.402, 0.024, 0.012, 0.012, segs=16, mat_idx=M_DARK)
    add_cyl_y(bm_body, 0.375, 0.398, 0.024, 0.015, 0.015, segs=12, mat_idx=M_SLATE)
    add_cyl_y(bm_body, 0.402, 0.470, 0.024, 0.017, 0.016, segs=12, mat_idx=M_DARK)
    add_sym_box(bm_body, 0.415, 0.432, 0.016, 0.032, 0.013, 0.0185, M_RUBBER)
    add_sym_box(bm_body, 0.440, 0.456, 0.016, 0.032, 0.013, 0.0185, M_RUBBER)
    add_cyl_y(bm_body, 0.466, 0.471, 0.024, 0.009, 0.009, segs=12, mat_idx=M_RUBBER)

    body = build_mesh_object("Body", bm_body, mats, pivot=(0.0, 0.0, 0.0))

    # Sub-no movel: Magazine
    bm_mag = bmesh.new()
    add_curved_mag(
        bm_mag, y_top=0.056, z_top=-0.035, length=0.140, width_y=0.062, hx=0.015,
        angle_deg=12.0, curve_deg=10.0, mat_body=M_DARK, mat_cyan=M_CYAN, mat_base=M_ORANGE, segs=4
    )
    build_mesh_object("Magazine", bm_mag, mats, pivot=(0.0, 0.068, -0.105), parent=body)

    # Sub-no movel: Bolt
    bm_bolt = bmesh.new()
    add_box(bm_bolt, 0.005, 0.082, 0.026, 0.042, 0.0225, M_SLATE, chamfer=0.002)
    add_box(bm_bolt, 0.055, 0.072, 0.031, 0.039, 0.012, M_ORANGE, cx=0.031, chamfer=0.002)
    add_box(bm_bolt, 0.055, 0.072, 0.031, 0.039, 0.012, M_ORANGE, cx=-0.031, chamfer=0.002)
    build_mesh_object("Bolt", bm_bolt, mats, pivot=(0.0, 0.044, 0.034), parent=body)

    # Empties
    add_empty("MuzzlePoint", (0.0, 0.470, 0.024), parent=body)
    add_empty("GripPoint", (0.0, -0.082, -0.085), parent=body)

    return body


# ============================================================================
# 2. SMG_VIPER (~0.54 m)
#    Body + Magazine + Bolt + MuzzlePoint + GripPoint
# ============================================================================
def build_smg_viper(mats):
    bm_body = bmesh.new()

    # Coronha compacta vazada triangular (y: -0.275 .. -0.100)
    add_box(bm_body, -0.275, -0.258, -0.052, 0.044, 0.015, M_RUBBER, chamfer=0.003)
    add_box(bm_body, -0.258, -0.240, -0.052, 0.044, 0.016, M_SLATE, chamfer=0.002)
    add_box(bm_body, -0.250, -0.100, 0.018, 0.042, 0.015, M_SLATE, chamfer=0.002)
    add_profile(bm_body, [
        (-0.252, -0.050), (-0.222, -0.050), (-0.108, 0.018), (-0.135, 0.018)
    ], -0.013, 0.013, M_DARK, bevel_x=0.002)
    add_box(bm_body, -0.115, -0.092, -0.015, 0.044, 0.019, M_DARK, chamfer=0.003)

    # Receptor inferior + empunhadura + guarda-mato
    add_profile(bm_body, [
        (-0.096, -0.032), (0.075, -0.032), (0.090, -0.005), (0.090, 0.014), (-0.096, 0.014)
    ], -0.019, 0.019, M_DARK, bevel_x=0.003)
    add_profile(bm_body, [
        (-0.072, -0.028), (-0.030, -0.028), (-0.068, -0.120), (-0.108, -0.110)
    ], -0.015, 0.015, M_DARK, bevel_x=0.003)
    add_sym_profile(bm_body, [
        (-0.068, -0.040), (-0.042, -0.040), (-0.072, -0.108), (-0.096, -0.100)
    ], 0.014, 0.017, M_RUBBER)
    add_box(bm_body, -0.045, 0.018, -0.050, -0.043, 0.008, M_DARK)
    add_box(bm_body, 0.010, 0.018, -0.050, -0.026, 0.008, M_DARK)
    add_profile(bm_body, [
        (-0.018, -0.026), (-0.010, -0.026), (-0.020, -0.045), (-0.027, -0.043)
    ], -0.0035, 0.0035, M_ORANGE)
    add_sym_box(bm_body, -0.055, -0.030, -0.004, 0.005, 0.018, 0.022, M_ORANGE)

    # Magwell branco chanfrado para frente
    add_profile(bm_body, [
        (0.018, -0.052), (0.078, -0.044), (0.095, -0.008), (0.042, -0.002), (0.015, -0.034)
    ], -0.022, 0.022, M_WHITE, bevel_x=0.004)

    # Receptor superior BRANCO + handguard curto
    add_profile(bm_body, [
        (-0.098, 0.006), (0.102, 0.006), (0.115, 0.014), (0.208, 0.014),
        (0.218, 0.034), (0.208, 0.054), (-0.088, 0.054), (-0.098, 0.040)
    ], -0.020, 0.020, M_WHITE, bevel_x=0.004)
    add_strip_path(bm_body, [(-0.078, 0.034), (0.050, 0.034), (0.068, 0.026)],
                   0.0042, 0.0195, 0.0228, M_CYAN, symmetric=True)
    add_box(bm_body, 0.085, 0.212, -0.018, 0.018, 0.021, M_DARK, chamfer=0.003)
    add_sym_box(bm_body, 0.135, 0.190, -0.006, 0.004, 0.020, 0.0235, M_CYAN)
    for i in range(3):
        vy = 0.140 + i * 0.020
        add_sym_box(bm_body, vy, vy + 0.009, 0.020, 0.042, 0.019, 0.0225, M_DARK)
    add_rail_y(bm_body, 0.098, 0.204, -0.018, 0.012, 0.004, 0.005, 0.016, M_DARK, invert=True)

    # Trilho Picatinny superior + alca/massa de mira
    add_rail_y(bm_body, -0.080, 0.202, 0.054, 0.012, 0.005, 0.005, 0.016, M_DARK)
    add_profile(bm_body, [(-0.086, 0.054), (-0.062, 0.054), (-0.070, 0.072), (-0.082, 0.072)], -0.011, 0.011, M_SLATE)
    add_box(bm_body, -0.078, -0.070, 0.068, 0.076, 0.004, M_ORANGE)
    add_profile(bm_body, [(0.184, 0.054), (0.208, 0.054), (0.200, 0.074), (0.190, 0.074)], -0.010, 0.010, M_SLATE)

    # Cano curto + quebra-chamas (y: 0.212 .. 0.265) -> total ~0.54 m
    add_cyl_y(bm_body, 0.210, 0.236, 0.018, 0.011, 0.011, segs=16, mat_idx=M_DARK)
    add_cyl_y(bm_body, 0.234, 0.265, 0.018, 0.015, 0.015, segs=12, mat_idx=M_SLATE)
    add_sym_box(bm_body, 0.242, 0.256, 0.012, 0.024, 0.012, 0.0165, M_RUBBER)
    add_cyl_y(bm_body, 0.261, 0.266, 0.018, 0.008, 0.008, segs=12, mat_idx=M_RUBBER)

    body = build_mesh_object("Body", bm_body, mats, pivot=(0.0, 0.0, 0.0))

    # Sub-no movel: Magazine
    bm_mag = bmesh.new()
    add_curved_mag(
        bm_mag, y_top=0.052, z_top=-0.032, length=0.135, width_y=0.038, hx=0.012,
        angle_deg=-15.0, curve_deg=0.0, mat_body=M_DARK, mat_cyan=M_CYAN, mat_base=None, segs=2
    )
    build_mesh_object("Magazine", bm_mag, mats, pivot=(0.0, 0.035, -0.098), parent=body)

    # Sub-no movel: Bolt
    bm_bolt = bmesh.new()
    add_box(bm_bolt, 0.052, 0.110, 0.022, 0.036, 0.021, M_SLATE, chamfer=0.0015)
    add_profile(bm_bolt, [
        (0.088, 0.030), (0.100, 0.030), (0.120, 0.052), (0.108, 0.054)
    ], 0.019, 0.032, M_ORANGE)
    add_profile(bm_bolt, [
        (0.088, 0.030), (0.100, 0.030), (0.120, 0.052), (0.108, 0.054)
    ], -0.032, -0.019, M_ORANGE)
    build_mesh_object("Bolt", bm_bolt, mats, pivot=(0.0, 0.092, 0.035), parent=body)

    add_empty("MuzzlePoint", (0.0, 0.265, 0.018), parent=body)
    add_empty("GripPoint", (0.0, -0.068, -0.075), parent=body)

    return body


# ============================================================================
# 3. SHOTGUN_TITAN (~0.84 m)
#    Body + Pump + MuzzlePoint + GripPoint
# ============================================================================
def build_shotgun_titan(mats):
    bm_body = bmesh.new()

    # Coronha tatica vazada (y: -0.415 .. -0.155)
    add_box(bm_body, -0.415, -0.398, -0.072, 0.030, 0.018, M_RUBBER, chamfer=0.003)
    add_box(bm_body, -0.398, -0.372, -0.072, 0.032, 0.019, M_SLATE, chamfer=0.003)
    add_profile(bm_body, [
        (-0.390, 0.002), (-0.165, 0.002), (-0.150, 0.026), (-0.380, 0.034)
    ], -0.019, 0.019, M_SLATE, bevel_x=0.003)
    add_profile(bm_body, [
        (-0.385, -0.070), (-0.285, -0.066), (-0.220, -0.022), (-0.250, -0.012), (-0.365, -0.048)
    ], -0.016, 0.016, M_DARK, bevel_x=0.002)
    add_profile(bm_body, [
        (-0.180, -0.012), (-0.118, -0.012), (-0.162, -0.118), (-0.205, -0.105)
    ], -0.017, 0.017, M_DARK, bevel_x=0.003)
    add_sym_profile(bm_body, [
        (-0.175, -0.024), (-0.132, -0.024), (-0.166, -0.104), (-0.194, -0.095)
    ], 0.016, 0.019, M_RUBBER)
    add_profile(bm_body, [(-0.155, 0.024), (-0.115, 0.044), (-0.125, 0.052), (-0.168, 0.032)],
                -0.014, 0.014, M_ORANGE)

    # Receptor robusto grafite escuro + janela ciano + colar laranja
    add_profile(bm_body, [
        (-0.140, -0.028), (0.095, -0.028), (0.102, 0.048), (-0.112, 0.052), (-0.140, 0.030)
    ], -0.023, 0.023, M_DARK, bevel_x=0.004)
    add_sym_profile(bm_body, [
        (-0.105, -0.014), (0.080, -0.014), (0.080, 0.038), (-0.105, 0.038)
    ], 0.021, 0.0245, M_SLATE)
    add_sym_box(bm_body, -0.025, 0.058, 0.014, 0.030, 0.023, 0.0265, M_CYAN, chamfer=0.003)
    add_box(bm_body, -0.128, -0.052, -0.054, -0.046, 0.009, M_DARK)
    add_box(bm_body, -0.060, -0.052, -0.054, -0.024, 0.009, M_DARK)
    add_profile(bm_body, [
        (-0.095, -0.024), (-0.085, -0.024), (-0.096, -0.046), (-0.104, -0.044)
    ], -0.004, 0.004, M_ORANGE)
    add_rail_y(bm_body, -0.075, 0.082, 0.050, 0.013, 0.005, 0.005, 0.016, M_DARK)
    add_profile(bm_body, [(-0.095, 0.050), (-0.068, 0.050), (-0.076, 0.066), (-0.088, 0.066)], -0.012, 0.012, M_SLATE)

    # Colar LARANJA entre o receptor e o cano
    add_box(bm_body, 0.088, 0.128, -0.028, 0.050, 0.0245, M_ORANGE, chamfer=0.003)
    add_box(bm_body, 0.080, 0.094, -0.028, -0.008, 0.025, M_ORANGE)

    # Duplo tubo frontal (cano superior + tubo carregador inferior)
    add_cyl_y(bm_body, 0.122, 0.425, 0.026, 0.017, 0.017, segs=14, mat_idx=M_DARK)
    add_cyl_y(bm_body, 0.420, 0.426, 0.026, 0.011, 0.011, segs=14, mat_idx=M_RUBBER)
    add_cyl_y(bm_body, 0.122, 0.415, -0.012, 0.015, 0.015, segs=16, mat_idx=M_SLATE)
    add_cyl_y(bm_body, 0.398, 0.418, -0.012, 0.017, 0.016, segs=16, mat_idx=M_DARK)
    add_sym_box(bm_body, 0.132, 0.195, -0.002, 0.008, 0.015, 0.0195, M_CYAN)
    add_box(bm_body, 0.375, 0.395, -0.028, 0.044, 0.019, M_DARK, chamfer=0.002)

    # Carenagem BRANCA superior do cano com 5 fendas diagonais
    add_profile(bm_body, [
        (0.185, 0.006), (0.395, 0.006), (0.410, 0.022), (0.398, 0.054), (0.208, 0.054), (0.185, 0.036)
    ], -0.024, 0.024, M_WHITE, bevel_x=0.004)
    for i in range(5):
        sy = 0.215 + i * 0.034
        add_sym_profile(bm_body, [
            (sy, 0.018), (sy + 0.012, 0.018), (sy + 0.024, 0.044), (sy + 0.012, 0.044)
        ], 0.022, 0.026, M_DARK)
    add_profile(bm_body, [(0.365, 0.054), (0.392, 0.054), (0.386, 0.068), (0.372, 0.068)], -0.008, 0.008, M_ORANGE)

    body = build_mesh_object("Body", bm_body, mats, pivot=(0.0, 0.0, 0.0))

    # Sub-no movel: Pump
    bm_pump = bmesh.new()
    add_box(bm_pump, 0.175, 0.365, -0.042, 0.006, 0.027, M_DARK, chamfer=0.005)
    for i in range(6):
        ry = 0.192 + i * 0.028
        add_box(bm_pump, ry, ry + 0.016, -0.045, 0.004, 0.030, M_RUBBER, chamfer=0.002)
    add_box(bm_pump, 0.170, 0.186, -0.040, 0.008, 0.028, M_SLATE, chamfer=0.003)
    add_box(bm_pump, 0.354, 0.370, -0.040, 0.008, 0.028, M_SLATE, chamfer=0.003)
    build_mesh_object("Pump", bm_pump, mats, pivot=(0.0, 0.270, -0.018), parent=body)

    add_empty("MuzzlePoint", (0.0, 0.425, 0.026), parent=body)
    add_empty("GripPoint", (0.0, -0.165, -0.068), parent=body)

    return body


# ============================================================================
# 4. SNIPER_NOVA (~1.22 m)
#    Body + Bolt + Magazine + MuzzlePoint + GripPoint
# ============================================================================
def build_sniper_nova(mats):
    bm_body = bmesh.new()

    # Coronha skeleton / thumbhole (y: -0.545 .. -0.160)
    add_box(bm_body, -0.545, -0.526, -0.092, 0.042, 0.019, M_RUBBER, chamfer=0.003)
    add_box(bm_body, -0.526, -0.506, -0.090, 0.042, 0.020, M_ORANGE, chamfer=0.002)
    add_box(bm_body, -0.506, -0.478, -0.090, 0.042, 0.020, M_WHITE, chamfer=0.003)
    add_box(bm_body, -0.470, -0.320, 0.024, 0.050, 0.018, M_RUBBER, chamfer=0.004)
    add_box(bm_body, -0.485, -0.155, -0.004, 0.028, 0.019, M_SLATE, chamfer=0.003)
    add_box(bm_body, -0.485, -0.375, -0.088, -0.064, 0.015, M_DARK, chamfer=0.002)
    add_profile(bm_body, [
        (-0.388, -0.088), (-0.280, -0.116), (-0.235, -0.106), (-0.255, -0.086), (-0.382, -0.064)
    ], -0.015, 0.015, M_DARK, bevel_x=0.002)
    add_box(bm_body, -0.478, -0.440, -0.096, -0.084, 0.012, M_ORANGE)
    add_profile(bm_body, [
        (-0.395, -0.072), (-0.365, -0.072), (-0.335, 0.002), (-0.365, 0.002)
    ], -0.015, 0.015, M_WHITE, bevel_x=0.002)
    add_profile(bm_body, [
        (-0.245, -0.012), (-0.195, -0.012), (-0.235, -0.116), (-0.282, -0.106)
    ], -0.017, 0.017, M_DARK, bevel_x=0.003)

    # Receptor inferior + guarda-mato + gatilho
    add_profile(bm_body, [
        (-0.210, -0.036), (0.045, -0.036), (0.060, -0.008), (0.060, 0.016), (-0.210, 0.016)
    ], -0.022, 0.022, M_DARK, bevel_x=0.003)
    add_box(bm_body, -0.205, -0.125, -0.058, -0.050, 0.009, M_DARK)
    add_box(bm_body, -0.133, -0.125, -0.058, -0.032, 0.009, M_DARK)
    add_profile(bm_body, [
        (-0.170, -0.030), (-0.161, -0.030), (-0.170, -0.052), (-0.178, -0.050)
    ], -0.004, 0.004, M_ORANGE)

    # Receptor superior + Handguard longo BRANCO
    add_profile(bm_body, [
        (-0.215, 0.006), (0.065, 0.006), (0.085, 0.012), (0.375, 0.012),
        (0.395, 0.030), (0.382, 0.054), (-0.195, 0.054), (-0.215, 0.038)
    ], -0.022, 0.022, M_WHITE, bevel_x=0.004)
    add_sym_profile(bm_body, [
        (0.015, 0.053), (0.048, 0.053), (0.088, 0.010), (0.055, 0.010)
    ], 0.021, 0.0245, M_ORANGE)
    add_box(bm_body, 0.018, 0.050, 0.052, 0.056, 0.021, M_ORANGE)
    add_profile(bm_body, [
        (0.040, -0.024), (0.365, -0.024), (0.385, 0.002), (0.370, 0.018), (0.055, 0.018)
    ], -0.023, 0.023, M_DARK, bevel_x=0.003)

    # Longo conduíte / trilho emissivo CIANO
    cyan_sniper = [
        (0.095, 0.032), (0.175, 0.032), (0.205, 0.042), (0.385, 0.042)
    ]
    add_strip_path(bm_body, cyan_sniper, 0.0046, 0.021, 0.025, M_CYAN, symmetric=True)
    add_sym_box(bm_body, 0.385, 0.588, 0.028, 0.040, 0.010, 0.015, M_CYAN)

    # Trilho Picatinny superior longo
    add_rail_y(bm_body, -0.185, 0.370, 0.054, 0.013, 0.005, 0.005, 0.028, M_DARK)

    # Luneta GRANDE multi-anel com faixa laranja na objetiva
    for my in (-0.115, 0.015):
        add_box(bm_body, my - 0.014, my + 0.014, 0.058, 0.092, 0.015, M_DARK, chamfer=0.002)
        add_cyl_y(bm_body, my - 0.016, my + 0.016, 0.106, 0.026, 0.026, segs=16, mat_idx=M_DARK)
    add_cyl_y(bm_body, -0.155, 0.045, 0.106, 0.020, 0.020, segs=14, mat_idx=M_SLATE)
    add_cyl_y(bm_body, -0.228, -0.152, 0.106, 0.025, 0.024, segs=14, mat_idx=M_DARK)
    add_cyl_y(bm_body, -0.232, -0.222, 0.106, 0.026, 0.026, segs=14, mat_idx=M_RUBBER)
    add_cyl_y(bm_body, -0.234, -0.228, 0.106, 0.018, 0.018, segs=16, mat_idx=M_LENS)
    add_cyl_y(bm_body, 0.042, 0.105, 0.106, 0.020, 0.032, segs=14, mat_idx=M_SLATE)
    add_cyl_y(bm_body, 0.102, 0.132, 0.106, 0.032, 0.032, segs=14, mat_idx=M_DARK)
    add_cyl_y(bm_body, 0.128, 0.144, 0.106, 0.0335, 0.0335, segs=14, mat_idx=M_ORANGE)
    add_cyl_y(bm_body, 0.142, 0.156, 0.106, 0.032, 0.032, segs=14, mat_idx=M_DARK)
    add_cyl_y(bm_body, 0.150, 0.157, 0.106, 0.025, 0.025, segs=16, mat_idx=M_LENS)
    add_box(bm_body, -0.072, -0.036, 0.088, 0.124, 0.024, M_DARK, chamfer=0.003)
    add_cyl_z(bm_body, 0.122, 0.144, -0.054, 0.014, segs=14, mat_idx=M_SLATE)
    add_cyl_x(bm_body, -0.038, 0.038, -0.054, 0.106, 0.014, segs=14, mat_idx=M_SLATE)

    # Bipe dobrado compacto sob o handguard
    add_box(bm_body, 0.238, 0.278, -0.044, -0.022, 0.018, M_DARK, chamfer=0.002)
    add_cyl_x(bm_body, -0.026, 0.026, 0.258, -0.034, 0.009, segs=12, mat_idx=M_SLATE)
    for sx in (-1.0, 1.0):
        add_cyl_y(bm_body, 0.255, 0.365, -0.036, 0.007, 0.007, segs=10, cx=sx * 0.021, mat_idx=M_DARK)
        add_cyl_y(bm_body, 0.355, 0.378, -0.036, 0.010, 0.010, segs=10, cx=sx * 0.021, mat_idx=M_RUBBER)

    # Cano longo + Freio de boca tatico com rasgos (y: 0.380 .. 0.675) -> total ~1.22 m
    add_cyl_y(bm_body, 0.378, 0.592, 0.034, 0.012, 0.011, segs=16, mat_idx=M_DARK)
    add_box(bm_body, 0.590, 0.675, 0.016, 0.052, 0.018, M_SLATE, chamfer=0.004)
    for ry in (0.608, 0.638):
        add_sym_profile(bm_body, [
            (ry, 0.022), (ry + 0.012, 0.022), (ry + 0.022, 0.046), (ry + 0.010, 0.046)
        ], 0.015, 0.020, M_RUBBER)
    add_cyl_y(bm_body, 0.671, 0.676, 0.034, 0.009, 0.009, segs=12, mat_idx=M_RUBBER)

    body = build_mesh_object("Body", bm_body, mats, pivot=(0.0, 0.0, 0.0), bevel_width=0.0)

    # Sub-no movel: Bolt
    bm_bolt = bmesh.new()
    add_cyl_y(bm_bolt, -0.175, -0.105, 0.028, 0.011, 0.011, segs=14, mat_idx=M_SLATE)
    add_cyl_x(bm_bolt, 0.016, 0.042, -0.145, 0.026, 0.0055, segs=10, mat_idx=M_DARK)
    add_cyl_z(bm_bolt, -0.008, 0.028, -0.145, 0.0055, segs=10, cx=0.042, mat_idx=M_DARK)
    add_cyl_z(bm_bolt, -0.018, -0.004, -0.145, 0.010, segs=12, cx=0.042, mat_idx=M_RUBBER)
    build_mesh_object("Bolt", bm_bolt, mats, pivot=(0.0, -0.145, 0.028), parent=body)

    # Sub-no movel: Magazine
    bm_mag = bmesh.new()
    add_curved_mag(
        bm_mag, y_top=-0.045, z_top=-0.032, length=0.105, width_y=0.092, hx=0.016,
        angle_deg=3.0, curve_deg=0.0, mat_body=M_DARK, mat_cyan=M_CYAN, mat_base=M_ORANGE, segs=2
    )
    build_mesh_object("Magazine", bm_mag, mats, pivot=(0.0, -0.042, -0.088), parent=body)

    add_empty("MuzzlePoint", (0.0, 0.675, 0.034), parent=body)
    add_empty("GripPoint", (0.0, -0.235, -0.068), parent=body)

    return body


# ============================================================================
# 5. PISTOL_PULSE (~0.24 m)
#    Body + Slide + Magazine + MuzzlePoint + GripPoint
# ============================================================================
def build_pistol_pulse(mats):
    bm_body = bmesh.new()

    # Armacao inferior grafite escuro
    add_profile(bm_body, [
        (-0.102, 0.002), (0.122, 0.002), (0.126, 0.018), (0.118, 0.026),
        (-0.088, 0.026), (-0.102, 0.014)
    ], -0.016, 0.016, M_DARK, bevel_x=0.0025)
    add_profile(bm_body, [
        (-0.092, 0.006), (-0.026, 0.006), (-0.062, -0.102), (-0.118, -0.090)
    ], -0.0155, 0.0155, M_DARK, bevel_x=0.003)
    add_sym_profile(bm_body, [
        (-0.084, -0.006), (-0.042, -0.006), (-0.068, -0.090), (-0.106, -0.082)
    ], 0.0145, 0.0175, M_SLATE)
    add_box(bm_body, -0.042, 0.036, -0.028, -0.020, 0.008, M_DARK)
    add_box(bm_body, 0.028, 0.038, -0.028, 0.006, 0.008, M_DARK)
    add_profile(bm_body, [
        (-0.008, 0.004), (0.002, 0.004), (-0.006, -0.020), (-0.014, -0.018)
    ], -0.0035, 0.0035, M_ORANGE)
    add_profile(bm_body, [
        (-0.104, 0.028), (-0.088, 0.028), (-0.098, 0.052), (-0.112, 0.046)
    ], -0.006, 0.006, M_ORANGE)
    add_sym_box(bm_body, -0.056, -0.022, 0.014, 0.024, 0.0155, 0.0195, M_ORANGE)
    add_sym_box(bm_body, -0.048, -0.034, -0.012, -0.002, 0.0155, 0.0185, M_ORANGE)

    # Cano interno fixo
    add_cyl_y(bm_body, -0.020, 0.132, 0.034, 0.0085, 0.0085, segs=14, mat_idx=M_DARK)
    add_cyl_y(bm_body, 0.128, 0.133, 0.034, 0.0055, 0.0055, segs=12, mat_idx=M_RUBBER)

    # Mira laser compacta inferior sob o cano
    add_box(bm_body, 0.046, 0.124, -0.026, 0.004, 0.014, M_DARK, chamfer=0.0025)
    add_sym_box(bm_body, 0.056, 0.106, -0.020, -0.006, 0.013, 0.0165, M_SLATE)
    add_cyl_y(bm_body, 0.120, 0.128, -0.012, 0.007, 0.007, segs=12, mat_idx=M_RUBBER)
    add_cyl_y(bm_body, 0.126, 0.129, -0.012, 0.004, 0.004, segs=10, mat_idx=M_LENS)

    body = build_mesh_object("Body", bm_body, mats, pivot=(0.0, 0.0, 0.0), bevel_width=0.0010)

    # Sub-no movel: Slide
    bm_slide = bmesh.new()
    add_profile(bm_slide, [
        (-0.095, 0.022), (0.126, 0.022), (0.128, 0.046), (0.118, 0.058),
        (-0.088, 0.058), (-0.098, 0.044)
    ], -0.0175, 0.0175, M_WHITE, bevel_x=0.003)
    add_strip_path(bm_slide, [(-0.078, 0.036), (0.018, 0.036), (0.036, 0.044), (0.112, 0.044)],
                   0.0035, 0.0165, 0.0195, M_CYAN, symmetric=True)
    for i in range(3):
        sy = 0.076 + i * 0.012
        add_sym_profile(bm_slide, [
            (sy, 0.048), (sy + 0.005, 0.048), (sy + 0.009, 0.056), (sy + 0.004, 0.056)
        ], 0.016, 0.0192, M_DARK)
    for i in range(4):
        sy = -0.082 + i * 0.009
        add_sym_box(bm_slide, sy, sy + 0.004, 0.032, 0.054, 0.016, 0.0192, M_DARK)
    add_box(bm_slide, -0.088, -0.074, 0.058, 0.066, 0.010, M_DARK)
    add_box(bm_slide, 0.106, 0.118, 0.058, 0.066, 0.005, M_ORANGE)
    build_mesh_object("Slide", bm_slide, mats, pivot=(0.0, 0.015, 0.040), parent=body, bevel_width=0.0009)

    # Sub-no movel: Magazine
    bm_mag = bmesh.new()
    add_curved_mag(
        bm_mag, y_top=-0.060, z_top=-0.008, length=0.095, width_y=0.042, hx=0.011,
        angle_deg=-18.0, curve_deg=0.0, mat_body=M_DARK, mat_cyan=None, mat_base=None, segs=2
    )
    add_profile(bm_mag, [
        (-0.116, -0.094), (-0.060, -0.106), (-0.066, -0.116), (-0.122, -0.104)
    ], -0.0155, 0.0155, M_SLATE, bevel_x=0.002)
    build_mesh_object("Magazine", bm_mag, mats, pivot=(0.0, -0.085, -0.062), parent=body, bevel_width=0.0008)

    add_empty("MuzzlePoint", (0.0, 0.132, 0.034), parent=body)
    add_empty("GripPoint", (0.0, -0.075, -0.048), parent=body)

    return body


# ============================================================================
# Exportacao glTF (.glb) e Validacao
# ============================================================================
def export_weapon(root_obj, filename):
    filepath = os.path.join(OUT_DIR, filename)
    bpy.ops.object.select_all(action="DESELECT")
    root_obj.select_set(True)
    for child in root_obj.children_recursive:
        child.select_set(True)
    bpy.context.view_layer.objects.active = root_obj

    bpy.ops.export_scene.gltf(
        filepath=filepath,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=False,
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
        export_extras=False,
        export_cameras=False,
        export_lights=False,
    )
    return filepath


def validate_glb(path):
    size_bytes = os.path.getsize(path)
    with open(path, "rb") as f:
        magic, version, total_len = struct.unpack("<4sII", f.read(12))
        chunk_len, chunk_type = struct.unpack("<I4s", f.read(8))
        gltf = json.loads(f.read(chunk_len).decode("utf-8"))

    nodes = gltf.get("nodes", [])
    node_names = [n.get("name", "") for n in nodes]
    meshes = gltf.get("meshes", [])
    accessors = gltf.get("accessors", [])

    total_verts = 0
    total_tris = 0
    all_have_uv = True
    bmin = [1e9, 1e9, 1e9]
    bmax = [-1e9, -1e9, -1e9]

    node_trans = {}
    for idx, n in enumerate(nodes):
        node_trans[idx] = n.get("translation", [0.0, 0.0, 0.0])

    mesh_to_node_t = {}
    for idx, n in enumerate(nodes):
        if "mesh" in n:
            mesh_to_node_t[n["mesh"]] = node_trans[idx]

    for mi, m in enumerate(meshes):
        t = mesh_to_node_t.get(mi, [0.0, 0.0, 0.0])
        for p in m.get("primitives", []):
            attrs = p.get("attributes", {})
            if "TEXCOORD_0" not in attrs:
                all_have_uv = False
            pos_acc = accessors[attrs["POSITION"]]
            total_verts += pos_acc["count"]
            if "min" in pos_acc and "max" in pos_acc:
                for k in range(3):
                    bmin[k] = min(bmin[k], pos_acc["min"][k] + t[k])
                    bmax[k] = max(bmax[k], pos_acc["max"][k] + t[k])
            if "indices" in p:
                idx_acc = accessors[p["indices"]]
                total_tris += idx_acc["count"] // 3
            else:
                total_tris += pos_acc["count"] // 3

    return {
        "file": os.path.basename(path),
        "kb": round(size_bytes / 1024.0, 1),
        "verts": total_verts,
        "tris": total_tris,
        "has_uv": all_have_uv,
        "nodes": node_names,
        "min_xyz": [round(x, 3) for x in bmin],
        "max_xyz": [round(x, 3) for x in bmax],
        "size_xyz": [round(bmax[k] - bmin[k], 3) for k in range(3)],
    }


# ============================================================================
# Render de apresentacao (1600x900) - 5 armas bem enquadradas estilo ficha
# ============================================================================
def render_preview(glb_paths):
    reset_scene()
    scene = bpy.context.scene

    groups = []
    for p in glb_paths:
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=p)
        added = [o for o in bpy.data.objects if o not in before]
        roots = [o for o in added if o.parent is None]
        groups.append((os.path.basename(p), roots, [o for o in added if o.type == "MESH"]))

    layout = {
        "ar_neo.glb":        {"pos": (-0.22, 0.0,  0.44), "scale": 1.0,  "rot_z": -96.0},
        "smg_viper.glb":     {"pos": (-0.34, 0.0,  0.13), "scale": 1.0,  "rot_z": -96.0},
        "shotgun_titan.glb": {"pos": (-0.22, 0.0, -0.15), "scale": 1.0,  "rot_z": -96.0},
        "sniper_nova.glb":   {"pos": (-0.04, 0.0, -0.46), "scale": 1.0,  "rot_z": -96.0},
        "pistol_pulse.glb":  {"pos": ( 0.54, 0.0,  0.14), "scale": 1.75, "rot_z": -100.0},
    }

    all_meshes = []
    for fname, roots, meshes in groups:
        cfg = layout[fname]
        for r in roots:
            r.rotation_mode = "XYZ"
            r.scale = (cfg["scale"], cfg["scale"], cfg["scale"])
            r.rotation_euler = (0.0, 0.0, math.radians(cfg["rot_z"]))
            r.location = cfg["pos"]
        all_meshes.extend(meshes)
    bpy.context.view_layer.update()

    world = bpy.data.worlds.new("StudioWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (*srgb("#1c2028"), 1.0)
    bg.inputs[1].default_value = 0.65

    bpy.ops.mesh.primitive_plane_add(size=6.0, location=(0.0, 0.6, 0.0), rotation=(math.radians(90.0), 0.0, 0.0))
    backdrop = bpy.context.active_object
    bm_mat = make_mat("Backdrop", "#232832", metallic=0.0, roughness=0.85)
    backdrop.data.materials.append(bm_mat)

    def add_area(name, loc, energy, size, color=(1.0, 1.0, 1.0)):
        ld = bpy.data.lights.new(name, "AREA")
        ld.energy = energy
        ld.size = size
        ld.color = color
        lo = bpy.data.objects.new(name, ld)
        scene.collection.objects.link(lo)
        lo.location = loc
        direction = Vector((0.0, 0.0, 0.0)) - Vector(loc)
        lo.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()

    add_area("Key",  (-1.4, -2.6,  1.6), 420, 2.2, (1.0, 0.98, 0.96))
    add_area("Fill", ( 1.8, -2.2,  0.4), 220, 2.4, (0.85, 0.92, 1.0))
    add_area("Rim",  ( 0.2,  1.2,  1.8), 260, 2.0, (0.80, 0.93, 1.0))

    pts = [ob.matrix_world @ Vector(c) for ob in all_meshes for c in ob.bound_box]
    bmin = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    bmax = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    center = (bmin + bmax) * 0.5
    span_x = bmax.x - bmin.x
    span_z = bmax.z - bmin.z
    ortho = max(span_x * 1.12, span_z * (16.0 / 9.0) * 1.14)

    cam_data = bpy.data.cameras.new("StudioCam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = ortho
    cam = bpy.data.objects.new("StudioCam", cam_data)
    scene.collection.objects.link(cam)
    cam.location = center + Vector((0.0, -3.2, 0.12))
    cam.rotation_euler = (center - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.camera = cam

    scene.render.engine = "BLENDER_EEVEE_NEXT"
    scene.eevee.taa_render_samples = 24
    scene.render.resolution_x = 1600
    scene.render.resolution_y = 900
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = False
    scene.view_settings.exposure = -0.35
    transforms = [v.identifier for v in scene.view_settings.bl_rna.properties["view_transform"].enum_items]
    scene.view_settings.view_transform = "AgX" if "AgX" in transforms else "Filmic"
    scene.render.image_settings.file_format = "PNG"
    scene.render.filepath = PREVIEW
    bpy.ops.render.render(write_still=True)


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    os.makedirs(os.path.dirname(PREVIEW), exist_ok=True)
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []

    specs = [
        ("ar_neo.glb",        build_ar_neo),
        ("smg_viper.glb",     build_smg_viper),
        ("shotgun_titan.glb", build_shotgun_titan),
        ("sniper_nova.glb",   build_sniper_nova),
        ("pistol_pulse.glb",  build_pistol_pulse),
    ]

    paths = []
    reports = []
    for fname, builder in specs:
        reset_scene()
        mats = create_palette()
        root = builder(mats)
        p = export_weapon(root, fname)
        paths.append(p)
        reports.append(validate_glb(p))

    print("=== VALIDACAO GLB V2 ===")
    for r in reports:
        print(json.dumps(r, ensure_ascii=False))

    if "--no-preview" not in argv:
        render_preview(paths)
        print("PREVIEW_OK:", PREVIEW)


if __name__ == "__main__":
    main()
