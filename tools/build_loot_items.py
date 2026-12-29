#!/usr/bin/env python3
"""
build_loot_items.py
Modela o Pack dos 8 Itens de Loot oficiais do Neo Royale no Blender 4.2
a partir de /workspace/neo-royale-godot/references/items-oficial-ref.jpg:
  1. shield_battery.glb
  2. medkit.glb
  3. grenade.glb
  4. ammo_pack.glb
  5. armor_vest.glb
  6. shield_booster.glb
  7. med_syringe.glb
  8. backpack.glb

Cada item e exportado centrado em X/Y com base apoiada em Z=0 (glTF Y=0),
com smooth shading, bevels limpos, WeightedNormal e UVs (TEXCOORD_0).
Ao final, renderiza os 8 itens e compoe o preview 1920x1080 oficial
(/workspace/neo-royale-godot/design/loot_items_v2_preview.png) com o Bau v2
(fechado + aberto) na faixa superior e os 8 itens na faixa inferior.
"""

import math
import os
import bpy
import bmesh
import numpy as np
from mathutils import Vector, Matrix, Euler

ROOT_DIR = "/workspace/neo-royale-godot"
ITEMS_DIR = os.path.join(ROOT_DIR, "assets", "items")
BLEND_OUT = os.path.join(ROOT_DIR, "design", "loot_items_v2.blend")
TMP_DIR = os.path.join(ROOT_DIR, "design", "_tmp_loot_preview")
PREVIEW_OUT = os.path.join(ROOT_DIR, "design", "loot_items_v2_preview.png")


def srgb_to_linear(hex_str):
    h = hex_str.lstrip("#")
    r = int(h[0:2], 16) / 255.0
    g = int(h[2:4], 16) / 255.0
    b = int(h[4:6], 16) / 255.0
    def conv(c):
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (conv(r), conv(g), conv(b), 1.0)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name, hex_color, roughness=0.42, metallic=0.10,
             emission_hex=None, emission_strength=0.0,
             coat_weight=0.0, coat_roughness=0.14, alpha=1.0):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = srgb_to_linear(hex_color)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if coat_weight > 0.0 and "Coat Weight" in bsdf.inputs:
        bsdf.inputs["Coat Weight"].default_value = coat_weight
        bsdf.inputs["Coat Roughness"].default_value = coat_roughness
    if emission_hex is not None and emission_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = srgb_to_linear(emission_hex)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    if alpha < 1.0:
        bsdf.inputs["Alpha"].default_value = alpha
        mat.blend_method = 'BLEND'
    return mat


def create_all_materials():
    return {
        "slate":      make_mat("Mat_Item_Slate", "#556474", roughness=0.42, metallic=0.35, coat_weight=0.08),
        "slate_dark": make_mat("Mat_Item_SlateDark", "#3B4652", roughness=0.46, metallic=0.48),
        "dark":       make_mat("Mat_Item_DarkMetal", "#2B323A", roughness=0.46, metallic=0.55),
        "silver":     make_mat("Mat_Item_SilverMetal", "#9BA7B4", roughness=0.28, metallic=0.78, coat_weight=0.12),
        "white":      make_mat("Mat_Item_White", "#E6EAEF", roughness=0.34, metallic=0.05, coat_weight=0.18),
        "orange":     make_mat("Mat_Item_Orange", "#E8832A", roughness=0.34, metallic=0.10, coat_weight=0.20),
        "cyan":       make_mat("Mat_Item_CyanGlow", "#2CEAFF", roughness=0.14, metallic=0.05,
                               emission_hex="#2CEAFF", emission_strength=6.5),
        "cyan_core":  make_mat("Mat_Item_CyanCore", "#88F6FF", roughness=0.10, metallic=0.0,
                               emission_hex="#68F2FF", emission_strength=9.5),
        "teal":       make_mat("Mat_Item_MedTeal", "#4CB2AA", roughness=0.38, metallic=0.08, coat_weight=0.14),
        "olive":      make_mat("Mat_Item_AmmoOlive", "#6B9E44", roughness=0.48, metallic=0.08),
        "olive_dark": make_mat("Mat_Item_AmmoOliveDark", "#4E7830", roughness=0.52, metallic=0.12),
        "mustard":    make_mat("Mat_Item_AmmoMustard", "#C89E3C", roughness=0.44, metallic=0.15),
        "gold":       make_mat("Mat_Item_AmmoGold", "#E0B848", roughness=0.35, metallic=0.45),
        "lime":       make_mat("Mat_Item_BoltLime", "#C4F85A", roughness=0.24, metallic=0.05,
                               emission_hex="#A8F040", emission_strength=2.2),
        "vest_blue":  make_mat("Mat_Item_VestBlue", "#5B7082", roughness=0.58, metallic=0.12),
        "vest_dark":  make_mat("Mat_Item_VestDark", "#3E4E5C", roughness=0.62, metallic=0.16),
        "brown":      make_mat("Mat_Item_LeatherBrown", "#6D5642", roughness=0.72, metallic=0.04),
        "mint":       make_mat("Mat_Item_MintGlow", "#28E898", roughness=0.14, metallic=0.04,
                               emission_hex="#28E898", emission_strength=6.8),
        "mint_light": make_mat("Mat_Item_MintBubble", "#B8FFE0", roughness=0.10, metallic=0.0,
                               emission_hex="#9CFFD6", emission_strength=8.5),
        "glass":      make_mat("Mat_Item_SyringeGlass", "#C8E8EC", roughness=0.10, metallic=0.08,
                               coat_weight=0.65, coat_roughness=0.05, alpha=0.36),
    }


# ==============================================================================
# BMESH PRIMITIVE HELPERS
# ==============================================================================

def bm_box(sx, sy, sz, loc=(0, 0, 0), rot=(0, 0, 0), bevel=0.0, segs=1):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Diagonal((sx, sy, sz, 1.0)))
    if bevel > 0.0:
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=segs,
                        affect='EDGES', clamp_overlap=True)
    m = Matrix.Translation(loc) @ Euler(rot, 'XYZ').to_matrix().to_4x4()
    bmesh.ops.transform(bm, matrix=m, verts=bm.verts[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bm


def bm_tapered_box(sx_b, sy_b, sx_t, sy_t, sz, loc=(0, 0, 0), rot=(0, 0, 0), bevel=0.0, segs=1):
    bm = bmesh.new()
    hz = sz * 0.5
    v = [
        bm.verts.new((-sx_b * 0.5, -sy_b * 0.5, -hz)),
        bm.verts.new(( sx_b * 0.5, -sy_b * 0.5, -hz)),
        bm.verts.new(( sx_b * 0.5,  sy_b * 0.5, -hz)),
        bm.verts.new((-sx_b * 0.5,  sy_b * 0.5, -hz)),
        bm.verts.new((-sx_t * 0.5, -sy_t * 0.5,  hz)),
        bm.verts.new(( sx_t * 0.5, -sy_t * 0.5,  hz)),
        bm.verts.new(( sx_t * 0.5,  sy_t * 0.5,  hz)),
        bm.verts.new((-sx_t * 0.5,  sy_t * 0.5,  hz)),
    ]
    bm.faces.new((v[0], v[3], v[2], v[1]))
    bm.faces.new((v[4], v[5], v[6], v[7]))
    bm.faces.new((v[0], v[1], v[5], v[4]))
    bm.faces.new((v[1], v[2], v[6], v[5]))
    bm.faces.new((v[2], v[3], v[7], v[6]))
    bm.faces.new((v[3], v[0], v[4], v[7]))
    if bevel > 0.0:
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=segs,
                        affect='EDGES', clamp_overlap=True)
    m = Matrix.Translation(loc) @ Euler(rot, 'XYZ').to_matrix().to_4x4()
    bmesh.ops.transform(bm, matrix=m, verts=bm.verts[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bm


def bm_cyl(r_b, r_t, depth, segs=16, loc=(0, 0, 0), rot=(0, 0, 0), bevel=0.0):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs,
                          radius1=r_b, radius2=r_t, depth=depth)
    if bevel > 0.0:
        cap_edges = [e for e in bm.edges if len(e.link_faces) == 2 and
                     abs(e.link_faces[0].normal.dot(e.link_faces[1].normal)) < 0.7]
        if cap_edges:
            bmesh.ops.bevel(bm, geom=cap_edges, offset=bevel, segments=1,
                            affect='EDGES', clamp_overlap=True)
    m = Matrix.Translation(loc) @ Euler(rot, 'XYZ').to_matrix().to_4x4()
    bmesh.ops.transform(bm, matrix=m, verts=bm.verts[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bm


def bm_sphere(radius, segs=16, rings=10, scale=(1, 1, 1), loc=(0, 0, 0), rot=(0, 0, 0)):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=radius)
    m = Matrix.Translation(loc) @ Euler(rot, 'XYZ').to_matrix().to_4x4() @ Matrix.Diagonal((*scale, 1.0))
    bmesh.ops.transform(bm, matrix=m, verts=bm.verts[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bm


def bm_torus(major_r, minor_r, major_segs=16, minor_segs=8, loc=(0, 0, 0), rot=(0, 0, 0)):
    bm = bmesh.new()
    rings = []
    for i in range(major_segs):
        theta = 2.0 * math.pi * i / major_segs
        ct, st = math.cos(theta), math.sin(theta)
        ring = []
        for j in range(minor_segs):
            phi = 2.0 * math.pi * j / minor_segs
            cp, sp = math.cos(phi), math.sin(phi)
            r = major_r + minor_r * cp
            ring.append(bm.verts.new((r * ct, r * st, minor_r * sp)))
        rings.append(ring)
    for i in range(major_segs):
        ni = (i + 1) % major_segs
        for j in range(minor_segs):
            nj = (j + 1) % minor_segs
            bm.faces.new((rings[i][j], rings[ni][j], rings[ni][nj], rings[i][nj]))
    m = Matrix.Translation(loc) @ Euler(rot, 'XYZ').to_matrix().to_4x4()
    bmesh.ops.transform(bm, matrix=m, verts=bm.verts[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bm


def bm_sweep_strap(points, width, thickness, side_hint=Vector((1, 0, 0))):
    """Varre uma tira retangular chanfrada ao longo de uma polilinha 3D."""
    bm = bmesh.new()
    pts = [Vector(p) for p in points]
    rings = []
    hw = width * 0.5
    ht = thickness * 0.5
    for i, p in enumerate(pts):
        if i == 0:
            tang = (pts[1] - pts[0]).normalized()
        elif i == len(pts) - 1:
            tang = (pts[-1] - pts[-2]).normalized()
        else:
            tang = (pts[i + 1] - pts[i - 1]).normalized()
        side = side_hint - tang * side_hint.dot(tang)
        if side.length < 1e-4:
            side = Vector((0, 1, 0)) - tang * tang.y
        side.normalize()
        norm = tang.cross(side).normalized()
        ring = [
            bm.verts.new(p - side * hw - norm * ht),
            bm.verts.new(p + side * hw - norm * ht),
            bm.verts.new(p + side * hw + norm * ht),
            bm.verts.new(p - side * hw + norm * ht),
        ]
        rings.append(ring)
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    for i in range(len(rings) - 1):
        r0, r1 = rings[i], rings[i + 1]
        for j in range(4):
            nj = (j + 1) % 4
            bm.faces.new((r0[j], r0[nj], r1[nj], r1[j]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bmesh.ops.bevel(bm, geom=bm.edges[:], offset=min(width, thickness) * 0.18,
                    segments=1, affect='EDGES', clamp_overlap=True)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bm


def build_item_object(name, parts, all_mats, auto_ground=True):
    """Combina lista de (bmesh, mat_key) em 1 objeto Mesh centrado em X/Y e apoiado em Z=0."""
    used_keys = []
    for _, mk in parts:
        if mk not in used_keys:
            used_keys.append(mk)
    idx_map = {k: i for i, k in enumerate(used_keys)}

    bm_all = bmesh.new()
    for bm_part, mk in parts:
        mi = idx_map[mk]
        vmap = {v.index: bm_all.verts.new(v.co) for v in bm_part.verts}
        for f in bm_part.faces:
            try:
                nf = bm_all.faces.new([vmap[v.index] for v in f.verts])
                nf.material_index = mi
                nf.smooth = True
            except ValueError:
                pass
        bm_part.free()

    bmesh.ops.recalc_face_normals(bm_all, faces=bm_all.faces[:])

    if auto_ground and len(bm_all.verts) > 0:
        xs = [v.co.x for v in bm_all.verts]
        ys = [v.co.y for v in bm_all.verts]
        zs = [v.co.z for v in bm_all.verts]
        cx = 0.5 * (min(xs) + max(xs))
        cy = 0.5 * (min(ys) + max(ys))
        min_z = min(zs)
        bmesh.ops.translate(bm_all, vec=Vector((-cx, -cy, -min_z)), verts=bm_all.verts[:])

    mesh = bpy.data.meshes.new(name)
    bm_all.to_mesh(mesh)
    bm_all.free()

    for k in used_keys:
        mesh.materials.append(all_mats[k])

    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)

    # Weighted Normal + Smart UV Project
    wn = obj.modifiers.new(name="WeightedNormal", type='WEIGHTED_NORMAL')
    wn.keep_sharp = False

    bpy.ops.object.select_all(action='DESELECT')
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.modifier_apply(modifier=wn.name)
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=math.radians(66.0), island_margin=0.02)
    bpy.ops.object.mode_set(mode='OBJECT')
    obj.select_set(False)
    return obj


# ==============================================================================
# 1. SHIELD BATTERY (celula octogonal de energia ciano brilhante)
# ==============================================================================

def build_shield_battery(mats):
    parts = []
    # Base octogonal blindada
    parts.append((bm_cyl(0.118, 0.128, 0.055, segs=8, loc=(0, 0, 0.028), rot=(0, 0, math.radians(22.5)), bevel=0.008), "slate_dark"))
    parts.append((bm_cyl(0.126, 0.115, 0.036, segs=8, loc=(0, 0, 0.068), rot=(0, 0, math.radians(22.5)), bevel=0.006), "slate"))

    # Nucleo cilindrico ciano emissivo brilhante (dupla camada: interior branco-ciano + casca ciano)
    parts.append((bm_cyl(0.088, 0.088, 0.270, segs=16, loc=(0, 0, 0.215)), "cyan"))
    parts.append((bm_cyl(0.055, 0.055, 0.255, segs=12, loc=(0, 0, 0.215)), "cyan_core"))
    # Aneis sutis ciano luminosos
    for z in (0.115, 0.215, 0.315):
        parts.append((bm_cyl(0.094, 0.094, 0.014, segs=16, loc=(0, 0, z)), "cyan_core"))

    # 4 Travas / nervuras verticais blindadas em torno do nucleo (em 45, 135, 225, 315 deg)
    for k in range(4):
        ang = math.radians(45 + k * 90)
        rx = math.cos(ang) * 0.104
        ry = math.sin(ang) * 0.104
        parts.append((bm_box(0.034, 0.028, 0.295, loc=(rx, ry, 0.215), rot=(0, 0, ang), bevel=0.005, segs=1), "slate"))
        # Travinha inferior e superior na nervura
        parts.append((bm_box(0.042, 0.034, 0.046, loc=(rx * 1.05, ry * 1.05, 0.092), rot=(0, 0, ang), bevel=0.005, segs=1), "slate_dark"))
        parts.append((bm_box(0.042, 0.034, 0.046, loc=(rx * 1.05, ry * 1.05, 0.338), rot=(0, 0, ang), bevel=0.005, segs=1), "slate_dark"))

    # Tampa superior octogonal blindada
    parts.append((bm_cyl(0.116, 0.128, 0.038, segs=8, loc=(0, 0, 0.362), rot=(0, 0, math.radians(22.5)), bevel=0.006), "slate_dark"))
    parts.append((bm_cyl(0.126, 0.112, 0.036, segs=8, loc=(0, 0, 0.394), rot=(0, 0, math.radians(22.5)), bevel=0.007), "slate"))
    # Anel ciano brilhante no topo + pino/tampa octogonal central
    parts.append((bm_cyl(0.082, 0.078, 0.018, segs=8, loc=(0, 0, 0.415), rot=(0, 0, math.radians(22.5))), "cyan"))
    parts.append((bm_cyl(0.058, 0.052, 0.032, segs=8, loc=(0, 0, 0.428), rot=(0, 0, math.radians(22.5)), bevel=0.006), "slate"))

    return build_item_object("ShieldBattery", parts, mats)


# ==============================================================================
# 2. MEDKIT (maleta medica branca/turquesa com cruz e alca)
# ==============================================================================

def build_medkit(mats):
    parts = []
    W, D, H = 0.44, 0.28, 0.27
    # Corpo principal chanfrado branco/off-white (base + tampa com linha divisoria)
    parts.append((bm_box(W, D, H * 0.56, loc=(0, 0, H * 0.28), bevel=0.018, segs=2), "white"))
    parts.append((bm_box(W + 0.006, D + 0.006, H * 0.40, loc=(0, 0, H * 0.78), bevel=0.018, segs=2), "white"))
    # Friso escuro de divisao entre base e tampa
    parts.append((bm_box(W + 0.010, D + 0.010, 0.014, loc=(0, 0, H * 0.57), bevel=0.003, segs=1), "slate_dark"))

    # Faixa central TURQUESA envolvendo frente, topo e tras
    parts.append((bm_box(0.145, D + 0.014, H + 0.010, loc=(0, 0, H * 0.50), bevel=0.010, segs=2), "teal"))

    # 8 Cantoneiras TURQUESA nos 4 cantos superiores e 4 inferiores
    for sx in (-1.0, 1.0):
        for sy in (-1.0, 1.0):
            parts.append((bm_box(0.088, 0.078, 0.068,
                                 loc=(sx * (W * 0.5 - 0.032), sy * (D * 0.5 - 0.026), 0.032),
                                 bevel=0.012, segs=2), "teal"))
            parts.append((bm_box(0.088, 0.078, 0.068,
                                 loc=(sx * (W * 0.5 - 0.032), sy * (D * 0.5 - 0.026), H - 0.026),
                                 bevel=0.012, segs=2), "teal"))

    # CRUZ MEDICA BRANCA (+) EM RELEVO no topo da faixa turquesa
    parts.append((bm_box(0.092, 0.030, 0.016, loc=(0, -0.015, H + 0.008), bevel=0.003, segs=1), "white"))
    parts.append((bm_box(0.030, 0.092, 0.016, loc=(0, -0.015, H + 0.008), bevel=0.003, segs=1), "white"))

    # ALCA SUPERIOR ARTICULADA (alca turquesa + suportes cinza)
    hy = 0.055
    for sx in (-1.0, 1.0):
        parts.append((bm_box(0.032, 0.044, 0.030, loc=(sx * 0.082, hy, H + 0.014), bevel=0.005, segs=1), "slate"))
        parts.append((bm_box(0.022, 0.026, 0.062, loc=(sx * 0.082, hy, H + 0.046), bevel=0.004, segs=1), "teal"))
    parts.append((bm_box(0.188, 0.028, 0.026, loc=(0.0, hy, H + 0.074), bevel=0.007, segs=2), "teal"))

    # FECHO FRONTAL METALICO CINZA (-Y)
    fy = -D * 0.5 - 0.014
    parts.append((bm_box(0.078, 0.028, 0.098, loc=(0.0, fy, H * 0.56), bevel=0.007, segs=2), "slate"))
    parts.append((bm_box(0.046, 0.034, 0.052, loc=(0.0, fy - 0.004, H * 0.56), bevel=0.005, segs=1), "silver"))
    parts.append((bm_box(0.026, 0.038, 0.022, loc=(0.0, fy - 0.006, H * 0.50), bevel=0.003, segs=1), "slate_dark"))

    # Detalhe lateral de encaixe
    for sx in (-1.0, 1.0):
        parts.append((bm_box(0.016, 0.095, 0.032, loc=(sx * (W * 0.5 + 0.005), 0.0, H * 0.42), bevel=0.004, segs=1), "slate"))

    return build_item_object("Medkit", parts, mats)


# ==============================================================================
# 3. GRENADE (granada tatica segmentada com anel ciano e alavanca laranja)
# ==============================================================================

def build_grenade(mats):
    parts = []
    # Nucleo interno ovoide escuro
    parts.append((bm_sphere(0.105, segs=16, rings=12, scale=(1.0, 1.0, 1.18), loc=(0, 0, 0.145)), "dark"))

    # Gomos taticos segmentados em grafite escuro (4 fileiras x 8 gomos cada!)
    rows = [
        (0.056, 0.082, 0.050, 0.038, 0.35),   # fileira inferior
        (0.104, 0.106, 0.054, 0.044, 0.14),   # abaixo do anel ciano
        (0.186, 0.106, 0.054, 0.044, -0.14),  # acima do anel ciano
        (0.234, 0.082, 0.050, 0.038, -0.35),  # fileira superior
    ]
    for z, rad, gw, gh, tilt in rows:
        for k in range(8):
            ang = math.radians(k * 45.0)
            gx = math.cos(ang) * rad
            gy = math.sin(ang) * rad
            # Gomo chanfrado acompanhando curvatura
            rot_m = Euler((0, tilt, ang), 'XYZ')
            parts.append((bm_box(0.036, gw, gh, loc=(gx, gy, z), rot=rot_m, bevel=0.006, segs=1), "slate_dark"))

    # Base metalica inferior
    parts.append((bm_cyl(0.058, 0.072, 0.024, segs=12, loc=(0, 0, 0.016), bevel=0.004), "dark"))

    # ANEL EQUATORIAL CIANO EMISSIVO brilhante
    parts.append((bm_cyl(0.114, 0.114, 0.024, segs=16, loc=(0, 0, 0.145), bevel=0.004), "cyan"))
    parts.append((bm_cyl(0.117, 0.117, 0.010, segs=16, loc=(0, 0, 0.145)), "cyan_core"))

    # Pescoco e espoleta metalica superior
    parts.append((bm_cyl(0.068, 0.056, 0.038, segs=12, loc=(0, 0, 0.272), bevel=0.005), "slate"))
    parts.append((bm_cyl(0.044, 0.044, 0.056, segs=12, loc=(0, 0, 0.308), bevel=0.005), "silver"))
    parts.append((bm_box(0.082, 0.048, 0.038, loc=(0.010, 0, 0.332), bevel=0.006, segs=1), "slate"))

    # ALAVANCA (SPOON) LARANJA VIBRANTE curvada descendo pela lateral (+X)
    spoon_pts = [
        (-0.028, 0.0, 0.354),
        ( 0.048, 0.0, 0.356),
        ( 0.105, 0.0, 0.318),
        ( 0.142, 0.0, 0.242),
        ( 0.154, 0.0, 0.152),
        ( 0.146, 0.0, 0.068),
    ]
    parts.append((bm_sweep_strap(spoon_pts, width=0.044, thickness=0.016, side_hint=Vector((0, 1, 0))), "orange"))

    # ANEL / PINO PRATEADO (argola metalica na lateral frontal/topo)
    parts.append((bm_cyl(0.010, 0.010, 0.066, segs=10, loc=(0.012, -0.024, 0.332), rot=(math.radians(90), 0, 0)), "silver"))
    parts.append((bm_torus(0.042, 0.009, major_segs=10, minor_segs=8,
                           loc=(0.058, -0.058, 0.296), rot=(math.radians(65), math.radians(-22), 0)), "silver"))

    return build_item_object("Grenade", parts, mats)


# ==============================================================================
# 4. AMMO PACK (2 caixas verde-oliva com raio + 1 caixa mostarda + 3 carregadores)
# ==============================================================================

def add_ammo_box(parts, loc, rot_z, sx, sy, sz, body_mat, lid_mat, latch_mat, with_bolt=True):
    m = Matrix.Translation(loc) @ Euler((0, 0, rot_z), 'XYZ').to_matrix().to_4x4()
    def add_local(bm_p, mk):
        bmesh.ops.transform(bm_p, matrix=m, verts=bm_p.verts[:])
        parts.append((bm_p, mk))

    # Corpo da caixa
    add_local(bm_box(sx, sy, sz * 0.72, loc=(0, 0, sz * 0.36), bevel=0.008, segs=1), body_mat)
    # Tampa chanfrada
    add_local(bm_box(sx + 0.010, sy + 0.010, sz * 0.26, loc=(0, 0, sz * 0.85), bevel=0.008, segs=1), lid_mat)
    # Linha divisoria escura
    add_local(bm_box(sx + 0.012, sy + 0.012, 0.008, loc=(0, 0, sz * 0.72)), "dark")
    # Fecho frontal amarelo-dourado (-Y)
    add_local(bm_box(sx * 0.24, 0.018, sz * 0.32, loc=(0, -sy * 0.5 - 0.006, sz * 0.68), bevel=0.004, segs=1), latch_mat)
    # Detalhe de pezinho/cantoneira
    for sxi in (-1.0, 1.0):
        add_local(bm_box(0.024, sy + 0.004, 0.022, loc=(sxi * (sx * 0.5 - 0.014), 0, 0.012), bevel=0.003, segs=1), "olive_dark" if body_mat == "olive" else "dark")

    # Icone de RAIO verde-limao em relevo (lateral +X e topo!)
    if with_bolt:
        # Lateral direita (+X)
        add_local(bm_box(0.010, 0.026, 0.044, loc=(sx * 0.5 + 0.004, -0.008, sz * 0.44), rot=(math.radians(24), 0, 0), bevel=0.002), "lime")
        add_local(bm_box(0.010, 0.026, 0.044, loc=(sx * 0.5 + 0.004,  0.008, sz * 0.28), rot=(math.radians(24), 0, 0), bevel=0.002), "lime")
        # Topo (+Z)
        add_local(bm_box(0.036, 0.020, 0.010, loc=(-0.008,  0.008, sz + 0.002), rot=(0, 0, math.radians(-26)), bevel=0.002), "lime")
        add_local(bm_box(0.036, 0.020, 0.010, loc=( 0.008, -0.008, sz + 0.002), rot=(0, 0, math.radians(-26)), bevel=0.002), "lime")


def build_ammo_pack(mats):
    parts = []
    # Caixa verde-oliva inferior esquerda
    add_ammo_box(parts, loc=(-0.105,  0.020, 0.000), rot_z=math.radians(18),
                 sx=0.23, sy=0.16, sz=0.145, body_mat="olive", lid_mat="olive", latch_mat="gold", with_bolt=True)
    # Caixa verde-oliva superior empilhada
    add_ammo_box(parts, loc=(-0.075,  0.055, 0.145), rot_z=math.radians(12),
                 sx=0.22, sy=0.15, sz=0.140, body_mat="olive", lid_mat="olive", latch_mat="gold", with_bolt=True)
    # Caixa amarelo-mostarda ao lado direito
    add_ammo_box(parts, loc=( 0.125,  0.045, 0.000), rot_z=math.radians(-16),
                 sx=0.18, sy=0.17, sz=0.145, body_mat="mustard", lid_mat="gold", latch_mat="gold", with_bolt=False)

    # 3 Carregadores / pentes taticos empilhados na frente!
    for i in range(3):
        cz = 0.018 + i * 0.030
        ang = math.radians(-22 + i * 4)
        m = Matrix.Translation((0.028, -0.115, cz)) @ Euler((0, 0, ang), 'XYZ').to_matrix().to_4x4()
        for bm_p, mk in [
            (bm_box(0.118, 0.052, 0.025, loc=(0, 0, 0), bevel=0.005, segs=1), "slate_dark"),
            (bm_box(0.032, 0.055, 0.027, loc=(-0.038, 0, 0), bevel=0.004, segs=1), "gold"),
            (bm_box(0.018, 0.055, 0.027, loc=( 0.026, 0, 0), bevel=0.003, segs=1), "gold"),
        ]:
            bmesh.ops.transform(bm_p, matrix=m, verts=bm_p.verts[:])
            parts.append((bm_p, mk))

    return build_item_object("AmmoPack", parts, mats)


# ==============================================================================
# 5. ARMOR VEST (colete tatico cinza-azulado com borda laranja e bolsos)
# ==============================================================================

def build_armor_vest(mats):
    parts = []
    # Nucleo do torso anatomico (afunilado na cintura, mais largo no peito)
    parts.append((bm_tapered_box(0.28, 0.17, 0.34, 0.19, 0.32, loc=(0, 0, 0.18), bevel=0.030, segs=2), "vest_dark"))

    # Placas peitorais facetadas frontais (-Y): esquerda e direita em V
    for sx in (-1.0, 1.0):
        parts.append((bm_tapered_box(0.135, 0.048, 0.155, 0.042, 0.155,
                                     loc=(sx * 0.074, -0.092, 0.258),
                                     rot=(math.radians(8), sx * math.radians(-10), sx * math.radians(14)),
                                     bevel=0.012, segs=2), "vest_blue"))
    # Placa abdominal central
    parts.append((bm_tapered_box(0.24, 0.046, 0.27, 0.048, 0.145,
                                 loc=(0, -0.088, 0.115), bevel=0.014, segs=2), "vest_blue"))
    # Placa traseira blindada (+Y)
    parts.append((bm_tapered_box(0.26, 0.052, 0.30, 0.052, 0.29,
                                 loc=(0, 0.088, 0.195), bevel=0.016, segs=2), "vest_blue"))

    # Alcas de ombro curvadas conectando frente e costas (deixando o decote em U!)
    for sx in (-1.0, 1.0):
        sh_pts = [
            (sx * 0.115, -0.088, 0.315),
            (sx * 0.120, -0.072, 0.395),
            (sx * 0.118,  0.000, 0.432),
            (sx * 0.120,  0.072, 0.395),
            (sx * 0.115,  0.088, 0.315),
        ]
        parts.append((bm_sweep_strap(sh_pts, width=0.072, thickness=0.028, side_hint=Vector((1, 0, 0))), "vest_blue"))
        # Fivela tatica marrom/laranja no ombro frontal
        parts.append((bm_box(0.078, 0.036, 0.032, loc=(sx * 0.118, -0.080, 0.365),
                             rot=(math.radians(24), 0, 0), bevel=0.005, segs=1), "brown"))
        # Acabamento LARANJA na cava do braco (anel lateral)
        cava_pts = [
            (sx * 0.155, -0.082, 0.365),
            (sx * 0.172, -0.075, 0.260),
            (sx * 0.168,  0.000, 0.215),
            (sx * 0.172,  0.075, 0.260),
            (sx * 0.155,  0.082, 0.365),
        ]
        parts.append((bm_sweep_strap(cava_pts, width=0.024, thickness=0.022, side_hint=Vector((1, 0, 0))), "orange"))

    # Acabamento LARANJA na gola em U frontal
    neck_pts = [
        (-0.082, -0.086, 0.382),
        (-0.056, -0.098, 0.338),
        ( 0.000, -0.104, 0.322),
        ( 0.056, -0.098, 0.338),
        ( 0.082, -0.086, 0.382),
    ]
    parts.append((bm_sweep_strap(neck_pts, width=0.024, thickness=0.022, side_hint=Vector((0, 0, 1))), "orange"))

    # Acabamento LARANJA na barra inferior inteira
    parts.append((bm_box(0.305, 0.195, 0.032, loc=(0, 0, 0.018), bevel=0.010, segs=2), "orange"))

    # Cinto tatico MARROM envolvendo a cintura + fivela
    parts.append((bm_box(0.312, 0.205, 0.048, loc=(0, 0, 0.092), bevel=0.008, segs=1), "brown"))
    parts.append((bm_box(0.056, 0.022, 0.056, loc=(0, -0.106, 0.092), bevel=0.005, segs=1), "slate"))

    # 2 Bolsos frontais taticos + 2 bolsos laterais
    for sx in (-1.0, 1.0):
        # Bolso frontal
        parts.append((bm_box(0.084, 0.052, 0.096, loc=(sx * 0.096, -0.112, 0.096), bevel=0.010, segs=2), "vest_blue"))
        parts.append((bm_box(0.088, 0.056, 0.034, loc=(sx * 0.096, -0.114, 0.130), bevel=0.007, segs=1), "vest_dark"))
        parts.append((bm_cyl(0.009, 0.009, 0.012, segs=10, loc=(sx * 0.096, -0.143, 0.122), rot=(math.radians(90), 0, 0)), "silver"))
        # Bolso lateral
        parts.append((bm_box(0.042, 0.086, 0.094, loc=(sx * 0.165, 0.0, 0.096), bevel=0.009, segs=2), "vest_blue"))

    return build_item_object("ArmorVest", parts, mats)


# ==============================================================================
# 6. SHIELD BOOSTER (cilindro laranja com 2 alcas e barras de energia ciano)
# ==============================================================================

def build_shield_booster(mats):
    parts = []
    cz = 0.125
    # Corpo cilindrico principal LARANJA VIBRANTE deitado ao longo de X (frente -X, tras +X)
    parts.append((bm_cyl(0.112, 0.112, 0.34, segs=12, loc=(0, 0, cz), rot=(0, math.radians(90), 0), bevel=0.014), "orange"))
    # 2 Aneis estruturais laranja chanfrados nas extremidades
    for sx in (-1.0, 1.0):
        parts.append((bm_cyl(0.126, 0.122, 0.082, segs=12, loc=(sx * 0.148, 0, cz),
                             rot=(0, math.radians(90), 0), bevel=0.012), "orange"))
        # Faixa metalica escura entre o anel e o corpo
        parts.append((bm_cyl(0.118, 0.118, 0.016, segs=12, loc=(sx * 0.105, 0, cz),
                             rot=(0, math.radians(90), 0)), "dark"))

    # Bocal frontal (-X) e tampa traseira (+X) em grafite metalico
    parts.append((bm_cyl(0.092, 0.074, 0.068, segs=12, loc=(-0.212, 0, cz),
                         rot=(0, math.radians(90), 0), bevel=0.008), "slate"))
    parts.append((bm_cyl(0.056, 0.056, 0.074, segs=12, loc=(-0.216, 0, cz),
                         rot=(0, math.radians(90), 0)), "dark"))
    parts.append((bm_cyl(0.098, 0.086, 0.058, segs=12, loc=( 0.208, 0, cz),
                         rot=(0, math.radians(90), 0), bevel=0.008), "slate"))

    # JANELA SUPERIOR DE 5 BARRAS DE ENERGIA CIANO EMISSIVAS
    parts.append((bm_box(0.185, 0.086, 0.028, loc=(0, 0, cz + 0.106), bevel=0.006, segs=1), "dark"))
    for i in range(5):
        bx = -0.064 + i * 0.032
        parts.append((bm_box(0.020, 0.062, 0.024, loc=(bx, 0, cz + 0.114), bevel=0.003, segs=1), "cyan"))

    # JANELAS LATERAIS CIANO EMISSIVAS (-Y e +Y)
    for sy in (-1.0, 1.0):
        parts.append((bm_box(0.165, 0.024, 0.052, loc=(0, sy * 0.106, cz), bevel=0.005, segs=1), "dark"))
        parts.append((bm_box(0.140, 0.026, 0.034, loc=(0, sy * 0.110, cz), bevel=0.004, segs=1), "cyan"))

    # 2 ALCAS LATERAIS ROBUSTAS (suportes metalicos + empunhaduras marrom-escuro!)
    for sy in (-1.0, 1.0):
        # 2 suportes angulados por alca
        for sx in (-1.0, 1.0):
            parts.append((bm_box(0.028, 0.082, 0.032,
                                 loc=(sx * 0.112, sy * 0.145, cz),
                                 rot=(0, 0, sx * sy * math.radians(-22)),
                                 bevel=0.005, segs=1), "silver"))
        # Barra metalica + empunhadura cilindrica marrom
        parts.append((bm_cyl(0.013, 0.013, 0.215, segs=12,
                             loc=(0, sy * 0.184, cz), rot=(0, math.radians(90), 0)), "dark"))
        parts.append((bm_cyl(0.023, 0.023, 0.148, segs=14,
                             loc=(0, sy * 0.184, cz), rot=(0, math.radians(90), 0), bevel=0.006), "brown"))

    return build_item_object("ShieldBooster", parts, mats)


# ==============================================================================
# 7. MED SYRINGE (seringa futurista com liquido verde-menta emissivo brilhante)
# ==============================================================================

def build_med_syringe(mats):
    parts = []
    # Constroi ao longo de X (agulha em -X, embolo em +X), depois apoia levemente inclinada ou horizontal
    cz = 0.068
    # Corpo de vidro/cilindro externo translucido
    parts.append((bm_cyl(0.044, 0.044, 0.225, segs=18, loc=(-0.010, 0, cz), rot=(0, math.radians(90), 0)), "glass"))

    # LIQUIDO VERDE-MENTA EMISSIVO BRILHANTE interno + bolhinhas claras
    parts.append((bm_cyl(0.036, 0.036, 0.195, segs=16, loc=(-0.022, 0, cz), rot=(0, math.radians(90), 0)), "mint"))
    for bx, by, bz, br in [(-0.060, 0.010, cz + 0.014, 0.010),
                           (-0.015, -0.012, cz + 0.016, 0.008),
                           ( 0.028,  0.006, cz + 0.012, 0.011)]:
        parts.append((bm_sphere(br, segs=10, rings=8, loc=(bx, by, bz)), "mint_light"))

    # Aneis metalicos / colares nas 2 pontas do tubo + graduacoes sutis
    parts.append((bm_cyl(0.052, 0.048, 0.024, segs=16, loc=(-0.128, 0, cz), rot=(0, math.radians(90), 0), bevel=0.004), "silver"))
    parts.append((bm_cyl(0.056, 0.056, 0.026, segs=16, loc=( 0.108, 0, cz), rot=(0, math.radians(90), 0), bevel=0.004), "silver"))
    # Flange de apoio dos dedos (elipse/retangulo chanfrado)
    parts.append((bm_box(0.018, 0.132, 0.108, loc=(0.124, 0, cz), bevel=0.012, segs=2), "silver"))
    # 4 tracos de graduacao bem finos e delicados na lateral do corpo
    for i in range(4):
        gx = -0.085 + i * 0.042
        parts.append((bm_box(0.004, 0.004, 0.016, loc=(gx, -0.045, cz + 0.006)), "silver"))

    # Embolo traseiro (+X): haste + disco de polegar
    parts.append((bm_cyl(0.022, 0.022, 0.082, segs=12, loc=(0.168, 0, cz), rot=(0, math.radians(90), 0)), "slate"))
    parts.append((bm_cyl(0.046, 0.046, 0.022, segs=16, loc=(0.214, 0, cz), rot=(0, math.radians(90), 0), bevel=0.005), "silver"))

    # Bico conico metalico + ponta de agulha chanfrada (-X)
    parts.append((bm_cyl(0.022, 0.044, 0.044, segs=16, loc=(-0.158, 0, cz), rot=(0, math.radians(90), 0), bevel=0.003), "silver"))
    parts.append((bm_cyl(0.012, 0.018, 0.024, segs=12, loc=(-0.188, 0, cz), rot=(0, math.radians(90), 0)), "slate"))
    parts.append((bm_cyl(0.003, 0.008, 0.092, segs=10, loc=(-0.242, 0, cz), rot=(0, math.radians(90), 0)), "silver"))

    return build_item_object("MedSyringe", parts, mats)


# ==============================================================================
# 8. BACKPACK (mochila tatica cinza-azulada com 2 tiras laranja e fivelas)
# ==============================================================================

def build_backpack(mats):
    parts = []
    # Corpo principal volumoso e arredondado em cinza-azulado
    parts.append((bm_tapered_box(0.32, 0.19, 0.27, 0.15, 0.41, loc=(0, 0, 0.21), bevel=0.044, segs=2), "vest_blue"))
    # Base reforcada escura
    parts.append((bm_box(0.31, 0.185, 0.055, loc=(0, 0, 0.032), bevel=0.018, segs=2), "vest_dark"))
    # Aba superior curvada
    parts.append((bm_tapered_box(0.29, 0.17, 0.24, 0.13, 0.115, loc=(0, -0.008, 0.375), bevel=0.028, segs=2), "vest_blue"))

    # Compartimento frontal inferior (-Y)
    parts.append((bm_tapered_box(0.28, 0.092, 0.26, 0.074, 0.185, loc=(0, -0.108, 0.118), bevel=0.024, segs=2), "vest_dark"))
    # Aba do bolso frontal
    parts.append((bm_box(0.27, 0.088, 0.038, loc=(0, -0.106, 0.212), bevel=0.012, segs=2), "vest_blue"))

    # 2 BOLSOS LATERAIS VOLUMOSOS (-X e +X)
    for sx in (-1.0, 1.0):
        parts.append((bm_tapered_box(0.078, 0.135, 0.068, 0.120, 0.175,
                                     loc=(sx * 0.178, -0.010, 0.112), bevel=0.018, segs=2), "vest_dark"))
        parts.append((bm_box(0.082, 0.138, 0.036,
                             loc=(sx * 0.178, -0.010, 0.198), bevel=0.010, segs=1), "vest_blue"))

    # 2 TIRAS VERTICAIS LARANJA + 4 FIVELAS PRATEADAS na frente!
    for sx in (-1.0, 1.0):
        tx = sx * 0.078
        strap_pts = [
            (tx,  0.030, 0.425),
            (tx, -0.062, 0.425),
            (tx, -0.098, 0.355),
            (tx, -0.118, 0.245),
            (tx, -0.148, 0.185),
            (tx, -0.156, 0.085),
            (tx, -0.125, 0.026),
        ]
        parts.append((bm_sweep_strap(strap_pts, width=0.034, thickness=0.012, side_hint=Vector((1, 0, 0))), "orange"))
        # Fivela superior prateada
        parts.append((bm_box(0.044, 0.022, 0.042, loc=(tx, -0.122, 0.245), bevel=0.005, segs=1), "silver"))
        parts.append((bm_box(0.024, 0.026, 0.018, loc=(tx, -0.124, 0.245), bevel=0.003, segs=1), "dark"))
        # Fivela inferior prateada
        parts.append((bm_box(0.044, 0.022, 0.042, loc=(tx, -0.158, 0.095), bevel=0.005, segs=1), "silver"))
        parts.append((bm_box(0.024, 0.026, 0.018, loc=(tx, -0.160, 0.095), bevel=0.003, segs=1), "dark"))

    # ALCA SUPERIOR DE MAO LARANJA
    handle_pts = [
        (-0.056, 0.012, 0.422),
        (-0.048, 0.012, 0.474),
        ( 0.000, 0.012, 0.486),
        ( 0.048, 0.012, 0.474),
        ( 0.056, 0.012, 0.422),
    ]
    parts.append((bm_sweep_strap(handle_pts, width=0.024, thickness=0.016, side_hint=Vector((0, 1, 0))), "orange"))

    # 2 ALCAS ACOLCHOADAS CURVADAS NAS COSTAS (+Y)
    for sx in (-1.0, 1.0):
        back_pts = [
            (sx * 0.076, 0.078, 0.375),
            (sx * 0.112, 0.148, 0.355),
            (sx * 0.132, 0.188, 0.265),
            (sx * 0.136, 0.186, 0.155),
            (sx * 0.125, 0.142, 0.068),
            (sx * 0.112, 0.078, 0.052),
        ]
        parts.append((bm_sweep_strap(back_pts, width=0.054, thickness=0.022, side_hint=Vector((1, 0, 0))), "vest_dark"))

    return build_item_object("Backpack", parts, mats)


# ==============================================================================
# EXPORTACAO INDIVIDUAL + RENDER DE ESTUDIO + COMPOSICAO 1920x1080
# ==============================================================================

ITEMS_SPEC = [
    ("shield_battery", build_shield_battery, ( 0.68, -0.82, 0.64), (0.0, 0.0, 0.22)),
    ("medkit",         build_medkit,         ( 0.68, -0.78, 0.58), (0.0, 0.0, 0.16)),
    ("grenade",        build_grenade,        ( 0.58, -0.72, 0.48), (0.02, 0.0, 0.18)),
    ("ammo_pack",      build_ammo_pack,      ( 0.68, -0.74, 0.56), (0.0, 0.0, 0.14)),
    ("armor_vest",     build_armor_vest,     ( 0.72, -0.96, 0.60), (0.0, 0.0, 0.22)),
    ("shield_booster", build_shield_booster, ( 0.66, -0.78, 0.56), (0.0, 0.0, 0.13)),
    ("med_syringe",    build_med_syringe,    ( 0.42, -0.62, 0.46), (-0.02, 0.0, 0.06)),
    ("backpack",       build_backpack,       ( 0.78, -0.98, 0.66), (0.0, 0.0, 0.24)),
]


def setup_studio(scene):
    scene.render.engine = 'CYCLES'
    scene.cycles.device = 'CPU'
    scene.cycles.samples = 36
    scene.cycles.use_denoising = True
    scene.render.resolution_x = 480
    scene.render.resolution_y = 270
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = 'PNG'
    scene.view_settings.view_transform = 'AgX'
    scene.view_settings.look = 'AgX - Punchy'
    scene.view_settings.exposure = 0.24

    world = bpy.data.worlds.new("ItemsStudioWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = srgb_to_linear("#262D36")
    bg.inputs["Strength"].default_value = 0.78

    bpy.ops.mesh.primitive_plane_add(size=8.0, location=(0.0, 0.0, 0.0))
    floor = bpy.context.active_object
    floor.name = "StudioFloor"
    floor.data.materials.append(make_mat("FloorMat", "#2C333D", roughness=0.78, metallic=0.05))

    def add_light(name, loc, target, energy, size, hex_c):
        ld = bpy.data.lights.new(name, type='AREA')
        ld.energy = energy
        ld.size = size
        ld.color = srgb_to_linear(hex_c)[:3]
        lo = bpy.data.objects.new(name, ld)
        bpy.context.collection.objects.link(lo)
        lo.location = loc
        lo.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
        return lo

    center = Vector((0, 0, 0.18))
    add_light("KeyLight",  ( 1.25, -1.45, 1.45), center, 115.0, 1.2, "#FFF6EB")
    add_light("FillLight", (-1.35, -1.10, 0.95), center,  65.0, 1.4, "#DCEAFF")
    add_light("RimLight",  ( 0.00,  1.50, 1.25), center,  80.0, 1.2, "#E8F4FF")

    cam_d = bpy.data.cameras.new("ItemCam")
    cam_d.lens = 48.0
    cam_o = bpy.data.objects.new("ItemCam", cam_d)
    bpy.context.collection.objects.link(cam_o)
    scene.camera = cam_o
    return cam_o


def compose_final_preview(item_render_paths):
    grid = np.zeros((1080, 1920, 4), dtype=np.float32)

    # Faixa superior (1920x540 -> Y in [540..1080]): Bau Fechado + Bau Aberto
    top_panels = [
        (os.path.join(TMP_DIR, "crate_closed.png"), 0,   540, 960, 540),
        (os.path.join(TMP_DIR, "crate_open.png"),   960, 540, 960, 540),
    ]
    for p, ox, oy, w, h in top_panels:
        img = bpy.data.images.load(p)
        px = np.array(img.pixels[:], dtype=np.float32).reshape((h, w, 4))
        grid[oy:oy + h, ox:ox + w, :] = px
        bpy.data.images.remove(img)

    # Faixa inferior (1920x540 -> 4 colunas x 2 linhas, cada item 480x270)
    for idx, p in enumerate(item_render_paths):
        col = idx % 4
        row = idx // 4  # 0 = primeira linha de itens (oy=270), 1 = segunda linha (oy=0)
        ox = col * 480
        oy = 270 if row == 0 else 0
        img = bpy.data.images.load(p)
        px = np.array(img.pixels[:], dtype=np.float32).reshape((270, 480, 4))
        grid[oy:oy + 270, ox:ox + 480, :] = px
        bpy.data.images.remove(img)

    # Linhas divisorias limpas
    grid[538:542, :, :3] = 0.08
    grid[269:271, :, :3] = 0.08
    grid[540:, 958:962, :3] = 0.08
    for cx in (480, 960, 1440):
        grid[:540, cx - 1:cx + 1, :3] = 0.08

    out_img = bpy.data.images.new("LootItemsV2Preview", width=1920, height=1080, alpha=False)
    out_img.pixels = grid.ravel().tolist()
    out_img.filepath_raw = PREVIEW_OUT
    out_img.file_format = 'PNG'
    out_img.save()
    bpy.data.images.remove(out_img)
    print(f"[OK] Composed 1920x1080 preview -> {PREVIEW_OUT}")


def main():
    os.makedirs(ITEMS_DIR, exist_ok=True)
    os.makedirs(TMP_DIR, exist_ok=True)
    os.makedirs(os.path.dirname(BLEND_OUT), exist_ok=True)

    clear_scene()
    mats = create_all_materials()

    built_objs = []
    # 1) Construir e exportar cada item isoladamente em /assets/items/<name>.glb
    for name, builder, _, _ in ITEMS_SPEC:
        obj = builder(mats)
        built_objs.append((name, obj))

        bpy.ops.object.select_all(action='DESELECT')
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj

        glb_path = os.path.join(ITEMS_DIR, f"{name}.glb")
        bpy.ops.export_scene.gltf(
            filepath=glb_path,
            export_format='GLB',
            use_selection=True,
            export_yup=True,
            export_apply=True,
            export_texcoords=True,
            export_normals=True,
            export_materials='EXPORT',
            export_extras=False,
            export_cameras=False,
            export_lights=False,
        )
        print(f"[OK] Exported {name}.glb ({os.path.getsize(glb_path) / 1024.0:.1f} KB)")

    # 2) Organizar em grade no .blend de referencia e salvar
    for idx, (name, obj) in enumerate(built_objs):
        obj.location = ((idx % 4) * 0.70 - 1.05, -(idx // 4) * 0.70 + 0.35, 0.0)
    bpy.ops.wm.save_as_mainfile(filepath=BLEND_OUT)
    print(f"[OK] Saved .blend -> {BLEND_OUT}")

    # 3) Renderizar cada item centrado na origem do estudio
    cam_o = setup_studio(bpy.context.scene)
    for _, obj in built_objs:
        obj.location = (0.0, 0.0, 0.0)
        obj.hide_render = True

    item_render_paths = []
    for (name, obj), (_, _, cam_loc, cam_tgt) in zip(built_objs, ITEMS_SPEC):
        obj.hide_render = False
        cam_o.location = cam_loc
        cam_o.rotation_euler = (Vector(cam_tgt) - Vector(cam_loc)).to_track_quat('-Z', 'Y').to_euler()
        out_p = os.path.join(TMP_DIR, f"item_{name}.png")
        bpy.context.scene.render.filepath = out_p
        bpy.ops.render.render(write_still=True)
        obj.hide_render = True
        item_render_paths.append(out_p)
        print(f"[OK] Rendered {name} -> {out_p}")

    # 4) Compor preview oficial 1920x1080
    compose_final_preview(item_render_paths)


if __name__ == "__main__":
    main()
