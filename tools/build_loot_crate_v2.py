#!/usr/bin/env python3
"""
build_loot_crate_v2.py
Modela o Bau de Loot Oficial v2 do Neo Royale no Blender 4.2
a partir das 6 vistas em /workspace/neo-royale-godot/references/loot-crate-oficial-ref.jpg.

Convencao de eixos:
  Blender:
    -Y = Frente do bau (fecho central dianteiro)  -> glTF +Z
    +Y = Traseira do bau (dobradica LidPivot)     -> glTF -Z
    +Z = Cima                                     -> glTF +Y
    +X = Direita (olhando de frente)              -> glTF +X

LidPivot:
  Posicionado na dobradica traseira superior em Blender (0.0, +0.335, 0.420)
  -> glTF (0.0, 0.420, -0.335).
  Rotacao X de 0 deg (fechada) ate -105 deg (aberta) gira a tampa perfeitamente
  para tras sem atravessar o corpo, revelando o interior tecnologico ciano.
"""

import math
import os
import bpy
import bmesh
from mathutils import Vector, Matrix, Euler

ROOT_DIR = "/workspace/neo-royale-godot"
BLEND_OUT = os.path.join(ROOT_DIR, "design", "loot_crate_v2.blend")
GLB_OUT = os.path.join(ROOT_DIR, "assets", "weapons", "loot_crate.glb")
TMP_DIR = os.path.join(ROOT_DIR, "design", "_tmp_loot_preview")

# Dimensoes principais do Bau (m) - compativel com loot_crate anterior (1.06 x 0.70 x 0.58)
W = 1.04   # largura X (-0.52 .. +0.52)
D = 0.68   # profundidade Y (-0.34 .. +0.34)
H_BODY = 0.42  # altura do corpo inferior (Z: 0.00 .. 0.42)
H_LID = 0.20   # altura da tampa (Z: 0.42 .. 0.62)
HINGE_Y = 0.336
HINGE_Z = 0.420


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


def make_pbr_material(name, hex_color, roughness=0.42, metallic=0.1,
                      emission_hex=None, emission_strength=0.0,
                      coat_weight=0.0, coat_roughness=0.14):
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
    return mat


def create_materials():
    return {
        "white": make_pbr_material(
            "Mat_Crate_White", "#E2E6EA",
            roughness=0.38, metallic=0.06, coat_weight=0.14
        ),
        "slate": make_pbr_material(
            "Mat_Crate_Slate", "#55606B",
            roughness=0.44, metallic=0.32, coat_weight=0.06
        ),
        "dark": make_pbr_material(
            "Mat_Crate_DarkMetal", "#2C333B",
            roughness=0.46, metallic=0.55
        ),
        "orange": make_pbr_material(
            "Mat_Crate_Orange", "#E8882C",
            roughness=0.34, metallic=0.10, coat_weight=0.18
        ),
        "cyan": make_pbr_material(
            "Mat_Crate_CyanGlow", "#2CEAFF",
            roughness=0.14, metallic=0.05,
            emission_hex="#2CEAFF", emission_strength=7.0
        ),
        "handle": make_pbr_material(
            "Mat_Crate_HandleBrown", "#6B5440",
            roughness=0.72, metallic=0.04
        ),
    }


MAT_ORDER = ["white", "slate", "dark", "orange", "cyan", "handle"]
MAT_IDX = {k: i for i, k in enumerate(MAT_ORDER)}


# ==============================================================================
# BMESH HELPERS
# ==============================================================================

def bm_box(sx, sy, sz, loc=(0, 0, 0), rot=(0, 0, 0), bevel=0.0, segs=1):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Diagonal((sx, sy, sz, 1.0)))
    if bevel > 0.0:
        bmesh.ops.bevel(
            bm, geom=bm.edges[:], offset=bevel, segments=segs,
            affect='EDGES', clamp_overlap=True
        )
    m = Matrix.Translation(loc) @ Euler(rot, 'XYZ').to_matrix().to_4x4()
    bmesh.ops.transform(bm, matrix=m, verts=bm.verts[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bm


def bm_tapered_box(sx_bot, sy_bot, sx_top, sy_top, sz, loc=(0, 0, 0), rot=(0, 0, 0), bevel=0.0, segs=1):
    bm = bmesh.new()
    hz = sz * 0.5
    v = [
        bm.verts.new((-sx_bot * 0.5, -sy_bot * 0.5, -hz)),
        bm.verts.new(( sx_bot * 0.5, -sy_bot * 0.5, -hz)),
        bm.verts.new(( sx_bot * 0.5,  sy_bot * 0.5, -hz)),
        bm.verts.new((-sx_bot * 0.5,  sy_bot * 0.5, -hz)),
        bm.verts.new((-sx_top * 0.5, -sy_top * 0.5,  hz)),
        bm.verts.new(( sx_top * 0.5, -sy_top * 0.5,  hz)),
        bm.verts.new(( sx_top * 0.5,  sy_top * 0.5,  hz)),
        bm.verts.new((-sx_top * 0.5,  sy_top * 0.5,  hz)),
    ]
    bm.faces.new((v[0], v[3], v[2], v[1]))
    bm.faces.new((v[4], v[5], v[6], v[7]))
    bm.faces.new((v[0], v[1], v[5], v[4]))
    bm.faces.new((v[1], v[2], v[6], v[5]))
    bm.faces.new((v[2], v[3], v[7], v[6]))
    bm.faces.new((v[3], v[0], v[4], v[7]))
    if bevel > 0.0:
        bmesh.ops.bevel(
            bm, geom=bm.edges[:], offset=bevel, segments=segs,
            affect='EDGES', clamp_overlap=True
        )
    m = Matrix.Translation(loc) @ Euler(rot, 'XYZ').to_matrix().to_4x4()
    bmesh.ops.transform(bm, matrix=m, verts=bm.verts[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bm


def bm_cylinder(r_bot, r_top, depth, segs=16, loc=(0, 0, 0), rot=(0, 0, 0), bevel=0.0):
    bm = bmesh.new()
    bmesh.ops.create_cone(
        bm, cap_ends=True, cap_tris=False, segments=segs,
        radius1=r_bot, radius2=r_top, depth=depth
    )
    if bevel > 0.0:
        cap_edges = [e for e in bm.edges if len(e.link_faces) == 2 and
                     abs(e.link_faces[0].normal.dot(e.link_faces[1].normal)) < 0.7]
        if cap_edges:
            bmesh.ops.bevel(bm, geom=cap_edges, offset=bevel, segments=1, affect='EDGES', clamp_overlap=True)
    m = Matrix.Translation(loc) @ Euler(rot, 'XYZ').to_matrix().to_4x4()
    bmesh.ops.transform(bm, matrix=m, verts=bm.verts[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bm


def add_hazard_stripes(parts, center, width, height, depth, face="front", count=4, rot_sign=1.0):
    """Adiciona placa escura com faixas diagonais laranja de alerta (3D real, sem textura)."""
    cx, cy, cz = center
    if face in ("front", "back"):
        sign = -1.0 if face == "front" else 1.0
        parts.append((bm_box(width, depth, height, loc=(cx, cy, cz), bevel=0.004, segs=1), "dark"))
        # Listras diagonais laranja finas e bem separadas sobre fundo escuro
        stripe_w = width / (count * 2.55)
        stripe_h = height * 0.64
        for i in range(count):
            t = (i + 0.5) / count - 0.5
            sx = cx + t * (width * 0.72)
            parts.append((bm_box(
                stripe_w, depth * 0.42, stripe_h,
                loc=(sx, cy + sign * (depth * 0.42), cz),
                rot=(0.0, rot_sign * math.radians(34.0), 0.0),
                bevel=0.0015, segs=1
            ), "orange"))
    else:
        sign = 1.0 if face == "right" else -1.0
        parts.append((bm_box(depth, width, height, loc=(cx, cy, cz), bevel=0.004, segs=1), "dark"))
        stripe_w = width / (count * 2.55)
        stripe_h = height * 0.64
        for i in range(count):
            t = (i + 0.5) / count - 0.5
            sy = cy + t * (width * 0.72)
            parts.append((bm_box(
                depth * 0.42, stripe_w, stripe_h,
                loc=(cx + sign * (depth * 0.42), sy, cz),
                rot=(rot_sign * math.radians(34.0), 0.0, 0.0),
                bevel=0.0015, segs=1
            ), "orange"))


def combine_parts_to_object(name, parts, mats, parent=None, location=(0, 0, 0), rotation=(0, 0, 0)):
    bm_all = bmesh.new()
    for bm_part, mat_key in parts:
        m_idx = MAT_IDX[mat_key]
        vert_map = {}
        for v in bm_part.verts:
            vert_map[v.index] = bm_all.verts.new(v.co)
        for f in bm_part.faces:
            try:
                nf = bm_all.faces.new([vert_map[v.index] for v in f.verts])
                nf.material_index = m_idx
                nf.smooth = True
            except ValueError:
                pass
        bm_part.free()

    bmesh.ops.recalc_face_normals(bm_all, faces=bm_all.faces[:])
    mesh = bpy.data.meshes.new(name)
    bm_all.to_mesh(mesh)
    bm_all.free()

    for k in MAT_ORDER:
        mesh.materials.append(mats[k])

    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.location = location
    obj.rotation_euler = rotation
    if parent is not None:
        obj.parent = parent

    # Weighted Normal para bevels limpos e smooth shading em Blender 4.2
    wn = obj.modifiers.new(name="WeightedNormal", type='WEIGHTED_NORMAL')
    wn.keep_sharp = False
    return obj


# ==============================================================================
# 1. CORPO INFERIOR DO BAU (CAVIDADE OCA + EXTERIOR BLINDADO + INTERIOR CIANO)
# ==============================================================================

def build_crate_body(root, mats):
    parts = []
    hw = W * 0.5   # 0.52
    hd = D * 0.5   # 0.34
    wall_t = 0.068
    floor_h = 0.085

    # --- A. Estrutura Oca Principal (piso + 4 paredes em metal escuro/slate) ---
    # Piso solido
    parts.append((bm_box(W - 0.04, D - 0.04, floor_h, loc=(0.0, 0.0, floor_h * 0.5), bevel=0.012, segs=1), "dark"))
    # Paredes frente (-Y) e tras (+Y)
    wall_h = H_BODY - floor_h
    wall_cz = floor_h + wall_h * 0.5
    parts.append((bm_box(W - 0.04, wall_t, wall_h, loc=(0.0, -hd + wall_t * 0.5 + 0.01, wall_cz), bevel=0.008, segs=1), "slate"))
    parts.append((bm_box(W - 0.04, wall_t, wall_h, loc=(0.0,  hd - wall_t * 0.5 - 0.01, wall_cz), bevel=0.008, segs=1), "slate"))
    # Paredes esquerda (-X) e direita (+X)
    parts.append((bm_box(wall_t, D - 0.04, wall_h, loc=(-hw + wall_t * 0.5 + 0.01, 0.0, wall_cz), bevel=0.008, segs=1), "slate"))
    parts.append((bm_box(wall_t, D - 0.04, wall_h, loc=( hw - wall_t * 0.5 - 0.01, 0.0, wall_cz), bevel=0.008, segs=1), "slate"))

    # Borda superior da cavidade (anel de encaixe escuro)
    rim_z = H_BODY - 0.012
    parts.append((bm_box(W - 0.08, 0.032, 0.024, loc=(0.0, -hd + 0.052, rim_z), bevel=0.004, segs=1), "dark"))
    parts.append((bm_box(W - 0.08, 0.032, 0.024, loc=(0.0,  hd - 0.052, rim_z), bevel=0.004, segs=1), "dark"))
    parts.append((bm_box(0.032, D - 0.08, 0.024, loc=(-hw + 0.052, 0.0, rim_z), bevel=0.004, segs=1), "dark"))
    parts.append((bm_box(0.032, D - 0.08, 0.024, loc=( hw - 0.052, 0.0, rim_z), bevel=0.004, segs=1), "dark"))

    # --- B. 4 Cantoneiras Blindadas Inferiores e Pilares Verticais ---
    for sx in (-1.0, 1.0):
        for sy in (-1.0, 1.0):
            # Pe / cantoneira pesada inferior
            parts.append((bm_box(0.165, 0.145, 0.125,
                                 loc=(sx * (hw - 0.072), sy * (hd - 0.062), 0.062),
                                 bevel=0.016, segs=2), "slate"))
            # Pilar vertical de quina branco-acizentado (painel lateral externo branco)
            parts.append((bm_box(0.132, 0.118, 0.252,
                                 loc=(sx * (hw - 0.056), sy * (hd - 0.050), 0.250),
                                 bevel=0.012, segs=1), "white"))
            # Borda superior de quina cinza-ardosia (sem Z-fighting)
            parts.append((bm_box(0.144, 0.128, 0.042,
                                 loc=(sx * (hw - 0.062), sy * (hd - 0.055), 0.399),
                                 bevel=0.008, segs=1), "slate"))

            # LED VERTICAL CIANO EMISSIVO NA QUINA (face frontal/traseira + face lateral!)
            # Face frontal/traseira
            parts.append((bm_box(0.036, 0.022, 0.114,
                                 loc=(sx * (hw - 0.048), sy * (hd + 0.006), 0.308),
                                 bevel=0.004, segs=1), "dark"))
            parts.append((bm_box(0.022, 0.024, 0.090,
                                 loc=(sx * (hw - 0.048), sy * (hd + 0.010), 0.308),
                                 bevel=0.003, segs=1), "cyan"))
            # Face lateral
            parts.append((bm_box(0.022, 0.036, 0.114,
                                 loc=(sx * (hw + 0.006), sy * (hd - 0.046), 0.308),
                                 bevel=0.004, segs=1), "dark"))
            parts.append((bm_box(0.024, 0.022, 0.090,
                                 loc=(sx * (hw + 0.010), sy * (hd - 0.046), 0.308),
                                 bevel=0.003, segs=1), "cyan"))

            # Parafuso/rebite sutil na cantoneira inferior
            parts.append((bm_cylinder(0.012, 0.012, 0.012, segs=8,
                                      loc=(sx * (hw - 0.032), sy * (hd + 0.005), 0.062),
                                      rot=(math.radians(90), 0, 0)), "dark"))

    # --- C. Frente (-Y) e Traseira (+Y): Paineis Brancos, Escudo Central, Travas Laranja e Faixas Alerta ---
    for sy_side, is_front in ((-1.0, True), (1.0, False)):
        fy = sy_side * hd
        # Barra inferior horizontal cinza escuro
        parts.append((bm_box(0.68, 0.045, 0.082, loc=(0.0, fy - sy_side * 0.006, 0.048), bevel=0.008, segs=1), "dark"))
        # Barra central cinza-ardosia entre as 2 travas laranja
        parts.append((bm_box(0.36, 0.056, 0.066, loc=(0.0, fy + sy_side * 0.004, 0.052), bevel=0.008, segs=1), "slate"))

        # 2 Travas/garras inferiores verticais LARANJA (iguais a referencia!)
        for sx in (-1.0, 1.0):
            parts.append((bm_box(0.076, 0.074, 0.132,
                                 loc=(sx * 0.185, fy + sy_side * 0.006, 0.068),
                                 bevel=0.010, segs=2), "orange"))
            # Friso escuro no meio da garra
            parts.append((bm_box(0.080, 0.024, 0.022,
                                 loc=(sx * 0.185, fy + sy_side * 0.032, 0.068),
                                 bevel=0.003, segs=1), "dark"))

        # Painel principal branco (flancos esquerdo e direito em torno do escudo central)
        for sx in (-1.0, 1.0):
            parts.append((bm_box(0.24, 0.028, 0.235,
                                 loc=(sx * 0.295, fy - sy_side * 0.002, 0.268),
                                 bevel=0.008, segs=1), "white"))

        # Escudo/moldura em U branca + interior cinza-ardosia no centro (sob o fecho)
        parts.append((bm_tapered_box(0.28, 0.040, 0.40, 0.040, 0.18,
                                     loc=(0.0, fy + sy_side * 0.004, 0.295),
                                     bevel=0.008, segs=1), "white"))
        parts.append((bm_tapered_box(0.20, 0.046, 0.30, 0.046, 0.145,
                                     loc=(0.0, fy + sy_side * 0.008, 0.312),
                                     bevel=0.006, segs=1), "slate"))

        # Recorte do fecho frontal (so na frente)
        if is_front:
            parts.append((bm_box(0.165, 0.040, 0.105,
                                 loc=(0.0, fy - 0.016, 0.348),
                                 bevel=0.006, segs=1), "dark"))
            # 2 clips/travas secundarios ao lado do fecho
            for sx in (-1.0, 1.0):
                parts.append((bm_box(0.056, 0.036, 0.072,
                                     loc=(sx * 0.225, fy - 0.014, 0.376),
                                     bevel=0.006, segs=1), "slate"))
                parts.append((bm_box(0.032, 0.040, 0.048,
                                     loc=(sx * 0.225, fy - 0.018, 0.376),
                                     bevel=0.004, segs=1), "dark"))

            # Faixas diagonais de alerta (laranja + grafite) nos 2 cantos inferiores frontais!
            for sx in (-1.0, 1.0):
                add_hazard_stripes(
                    parts,
                    center=(sx * 0.292, fy - 0.006, 0.148),
                    width=0.118, height=0.095, depth=0.022,
                    face="front", count=3, rot_sign=sx
                )

    # --- D. Laterais (-X e +X): Painel Central, Ranhuras, Bloco Laranja e Alcas de Transporte ---
    for sx in (-1.0, 1.0):
        lx = sx * hw
        # Painel central cinza-ardosia rebaixado
        parts.append((bm_box(0.032, 0.34, 0.29, loc=(lx - sx * 0.004, 0.0, 0.255), bevel=0.008, segs=1), "slate"))
        # 3 Ranhuras horizontais de ventilacao
        for rz in (0.175, 0.212, 0.249):
            parts.append((bm_box(0.016, 0.17, 0.016, loc=(lx + sx * 0.008, 0.0, rz), bevel=0.003, segs=1), "dark"))
        # Bloco inferior central LARANJA (igual a vista lateral da ficha!)
        parts.append((bm_box(0.046, 0.26, 0.095, loc=(lx + sx * 0.004, 0.0, 0.056), bevel=0.010, segs=2), "orange"))
        # Frisos escuros flanqueando o bloco laranja
        for sy in (-1.0, 1.0):
            parts.append((bm_box(0.050, 0.028, 0.098, loc=(lx + sx * 0.006, sy * 0.142, 0.056), bevel=0.004, segs=1), "dark"))

        # ALCA DE TRANSPORTE LATERAL (suportes metalicos + barra cilindrica marrom)
        hx = lx + sx * 0.058
        hz = 0.305
        # 2 suportes/bracos da alca
        for sy in (-1.0, 1.0):
            parts.append((bm_box(0.068, 0.030, 0.034, loc=(lx + sx * 0.032, sy * 0.118, hz), bevel=0.005, segs=1), "dark"))
            parts.append((bm_box(0.024, 0.044, 0.052, loc=(lx + sx * 0.008, sy * 0.118, hz), bevel=0.005, segs=1), "slate"))
        # Barra metalica fina + empunhadura cilindrica marrom-escuro
        parts.append((bm_cylinder(0.013, 0.013, 0.240, segs=12,
                                  loc=(hx, 0.0, hz), rot=(math.radians(90), 0, 0)), "dark"))
        parts.append((bm_cylinder(0.021, 0.021, 0.155, segs=14,
                                  loc=(hx, 0.0, hz), rot=(math.radians(90), 0, 0), bevel=0.005), "handle"))

    # --- E. Dobradicas Traseiras (+Y) alinhadas em Y = HINGE_Y, Z = HINGE_Z ---
    for sx in (-1.0, 1.0):
        parts.append((bm_box(0.115, 0.044, 0.072, loc=(sx * 0.28, HINGE_Y - 0.010, HINGE_Z - 0.032), bevel=0.006, segs=1), "dark"))
        parts.append((bm_cylinder(0.020, 0.020, 0.125, segs=12,
                                  loc=(sx * 0.28, HINGE_Y, HINGE_Z), rot=(0, math.radians(90), 0)), "slate"))

    # --- F. INTERIOR TECNOLOGICO (visivel ao abrir a tampa!) ---
    in_z = floor_h + 0.085  # 0.170 (bandejas e painel holografico bem visiveis ao abrir!)
    # Moldura do piso interno
    parts.append((bm_box(W - 0.19, D - 0.19, 0.022, loc=(0.0, 0.0, in_z + 0.011), bevel=0.004, segs=1), "dark"))

    # PAINEL HOLOGRAFICO CENTRAL EMISSIVO CIANO NO FUNDO
    parts.append((bm_box(0.32, 0.28, 0.026, loc=(0.0, 0.0, in_z + 0.020), bevel=0.005, segs=1), "slate"))
    parts.append((bm_box(0.26, 0.22, 0.030, loc=(0.0, 0.0, in_z + 0.024), bevel=0.004, segs=1), "cyan"))
    # Grade holografica sutil (4 cantoneiras escuras sobre a borda do painel)
    for sx in (-1.0, 1.0):
        for sy in (-1.0, 1.0):
            parts.append((bm_box(0.036, 0.036, 0.012,
                                 loc=(sx * 0.122, sy * 0.102, in_z + 0.038),
                                 bevel=0.002, segs=1), "dark"))

    # BANDEJA ESQUERDA DE LOOT (-X): 3 slots horizontais compartimentados
    parts.append((bm_box(0.23, 0.42, 0.115, loc=(-0.315, 0.0, in_z + 0.058), bevel=0.008, segs=1), "slate"))
    for iy in (-0.13, 0.0, 0.13):
        parts.append((bm_box(0.185, 0.095, 0.028, loc=(-0.315, iy, in_z + 0.115), bevel=0.004, segs=1), "dark"))
        parts.append((bm_box(0.145, 0.016, 0.014, loc=(-0.315, iy, in_z + 0.126), bevel=0.002, segs=1), "cyan"))

    # BANDEJA DIREITA DE LOOT (+X): 3 compartimentos verticais/slots de celulas
    parts.append((bm_box(0.23, 0.42, 0.115, loc=(0.315, 0.0, in_z + 0.058), bevel=0.008, segs=1), "slate"))
    for ix in (0.245, 0.315, 0.385):
        parts.append((bm_box(0.046, 0.34, 0.028, loc=(ix, 0.0, in_z + 0.115), bevel=0.004, segs=1), "dark"))
    for iy in (-0.12, 0.0, 0.12):
        parts.append((bm_box(0.195, 0.016, 0.014, loc=(0.315, iy, in_z + 0.128), bevel=0.002, segs=1), "cyan"))

    # Filetes ciano nas paredes internas frontal/traseira
    parts.append((bm_box(0.30, 0.014, 0.022, loc=(0.0, -hd + wall_t + 0.016, 0.305), bevel=0.002, segs=1), "cyan"))
    parts.append((bm_box(0.30, 0.014, 0.022, loc=(0.0,  hd - wall_t - 0.016, 0.305), bevel=0.002, segs=1), "cyan"))

    return combine_parts_to_object("CrateBody", parts, mats, parent=root)


# ==============================================================================
# 2. TAMPA ARTICULADA (FILHA DE LidPivot NA DOBRADICA TRASEIRA)
# ==============================================================================

def build_crate_lid(root, mats):
    # Empty exato LidPivot na dobradica traseira superior
    lid_pivot = bpy.data.objects.new("LidPivot", None)
    lid_pivot.empty_display_type = 'ARROWS'
    lid_pivot.empty_display_size = 0.15
    bpy.context.collection.objects.link(lid_pivot)
    lid_pivot.parent = root
    lid_pivot.location = (0.0, HINGE_Y, HINGE_Z)
    lid_pivot.rotation_euler = (0.0, 0.0, 0.0)

    # Coordenadas locais relativas ao LidPivot (0, 0, 0) = (0, HINGE_Y, HINGE_Z) em world!
    # Centro da tampa em Y local: -HINGE_Y = -0.336
    cy = -HINGE_Y
    hw = W * 0.5   # 0.52
    hd = D * 0.5   # 0.34
    wt = 0.068     # espessura das paredes da tampa oca
    roof_t = 0.056

    parts = []

    # --- A. Casca Oca da Tampa (teto + 4 paredes chanfradas para ficar oca por dentro!) ---
    # Teto superior (levemente afunilado no topo, Z local: 0.140 .. 0.200)
    parts.append((bm_tapered_box(
        W - 0.06, D - 0.06, W - 0.14, D - 0.14, roof_t,
        loc=(0.0, cy, H_LID - roof_t * 0.5), bevel=0.012, segs=2
    ), "slate"))

    # 4 paredes laterais da tampa (Z local: 0.004 .. 0.152)
    sw_h = 0.148
    sw_cz = 0.004 + sw_h * 0.5
    # Parede frontal (-Y local) e traseira (+Y local)
    parts.append((bm_tapered_box(W - 0.02, wt, W - 0.09, wt * 0.9, sw_h,
                                 loc=(0.0, cy - hd + wt * 0.5 + 0.004, sw_cz), bevel=0.008, segs=1), "slate"))
    parts.append((bm_tapered_box(W - 0.02, wt, W - 0.09, wt * 0.9, sw_h,
                                 loc=(0.0, cy + hd - wt * 0.5 - 0.004, sw_cz), bevel=0.008, segs=1), "slate"))
    # Paredes esquerda (-X) e direita (+X)
    parts.append((bm_tapered_box(wt, D - 0.02, wt * 0.9, D - 0.09, sw_h,
                                 loc=(-hw + wt * 0.5 + 0.004, cy, sw_cz), bevel=0.008, segs=1), "slate"))
    parts.append((bm_tapered_box(wt, D - 0.02, wt * 0.9, D - 0.09, sw_h,
                                 loc=( hw - wt * 0.5 - 0.004, cy, sw_cz), bevel=0.008, segs=1), "slate"))

    # Aro escuro interno na borda inferior da tampa
    parts.append((bm_box(W - 0.08, 0.028, 0.022, loc=(0.0, cy - hd + 0.052, 0.012), bevel=0.003, segs=1), "dark"))
    parts.append((bm_box(W - 0.08, 0.028, 0.022, loc=(0.0, cy + hd - 0.052, 0.012), bevel=0.003, segs=1), "dark"))
    parts.append((bm_box(0.028, D - 0.08, 0.022, loc=(-hw + 0.052, cy, 0.012), bevel=0.003, segs=1), "dark"))
    parts.append((bm_box(0.028, D - 0.08, 0.022, loc=( hw - 0.052, cy, 0.012), bevel=0.003, segs=1), "dark"))

    # --- B. Exterior da Tampa: 4 Paineis Brancos + Reforco Blindado em X + 4 Batentes Laranja ---
    top_z = H_LID  # 0.200

    # 4 Paineis brancos/off-white em volta do reforco em X (exatamente como na vista de topo!)
    # Frente e tras
    parts.append((bm_box(0.46, 0.145, 0.026, loc=(0.0, cy - 0.215, top_z - 0.004), bevel=0.006, segs=1), "white"))
    parts.append((bm_box(0.46, 0.145, 0.026, loc=(0.0, cy + 0.215, top_z - 0.004), bevel=0.006, segs=1), "white"))
    # Esquerda e direita
    parts.append((bm_box(0.165, 0.36, 0.026, loc=(-0.385, cy, top_z - 0.004), bevel=0.006, segs=1), "white"))
    parts.append((bm_box(0.165, 0.36, 0.026, loc=( 0.385, cy, top_z - 0.004), bevel=0.006, segs=1), "white"))

    # REFORCO BLINDADO EM X NO TOPO (placa central + 4 bracos diagonais cinza-ardosia)
    parts.append((bm_box(0.28, 0.22, 0.032, loc=(0.0, cy, top_z + 0.006), bevel=0.008, segs=2), "slate"))
    # 4 bracos diagonais do X indo ate as 4 quinas chanfradas
    for sx in (-1.0, 1.0):
        for sy in (-1.0, 1.0):
            angle = math.atan2(sy * 0.22, sx * 0.36)
            parts.append((bm_box(0.32, 0.095, 0.030,
                                 loc=(sx * 0.22, cy + sy * 0.135, top_z + 0.005),
                                 rot=(0.0, 0.0, angle), bevel=0.007, segs=1), "slate"))
            # Cantoneira chanfrada da tampa nos 4 cantos (com pequeno recorte branco)
            parts.append((bm_box(0.165, 0.145, 0.145,
                                 loc=(sx * (hw - 0.075), cy + sy * (hd - 0.065), 0.098),
                                 bevel=0.016, segs=2), "slate"))
            parts.append((bm_box(0.044, 0.044, 0.018,
                                 loc=(sx * (hw - 0.098), cy + sy * (hd - 0.085), top_z + 0.008),
                                 rot=(0, 0, math.radians(45)), bevel=0.004, segs=1), "white"))

    # 4 BATENTES / BLOCOS LARANJA VIBRANTES NAS BORDAS DA TAMPA (vista de topo!)
    # Frontal central (atras do fecho) e traseiro central
    parts.append((bm_tapered_box(0.22, 0.115, 0.19, 0.095, 0.052,
                                 loc=(0.0, cy - hd + 0.068, top_z - 0.006), bevel=0.009, segs=2), "orange"))
    parts.append((bm_tapered_box(0.22, 0.115, 0.19, 0.095, 0.052,
                                 loc=(0.0, cy + hd - 0.068, top_z - 0.006), bevel=0.009, segs=2), "orange"))
    # Esquerdo e direito (mais largos, descendo levemente na borda lateral!)
    for sx in (-1.0, 1.0):
        parts.append((bm_tapered_box(0.125, 0.255, 0.105, 0.225, 0.056,
                                     loc=(sx * (hw - 0.072), cy, top_z - 0.008), bevel=0.009, segs=2), "orange"))
        # Faixa branca lateral na tampa logo abaixo do batente laranja
        parts.append((bm_box(0.026, 0.28, 0.078,
                             loc=(sx * (hw - 0.018), cy, 0.095), bevel=0.006, segs=1), "white"))
        # Faixa de alerta lateral da tampa
        add_hazard_stripes(
            parts,
            center=(sx * (hw - 0.010), cy, 0.036),
            width=0.22, height=0.038, depth=0.020,
            face="right" if sx > 0 else "left", count=4, rot_sign=sx
        )

    # Faixas frontais brancas na tampa + 2 blocos de faixas diagonais de alerta nas quinas frontais da tampa!
    parts.append((bm_box(0.58, 0.026, 0.095, loc=(0.0, cy - hd + 0.016, 0.088), bevel=0.006, segs=1), "white"))
    for sx in (-1.0, 1.0):
        # Costela cinza vertical na frente da tampa
        parts.append((bm_box(0.058, 0.056, 0.165,
                             loc=(sx * 0.215, cy - hd + 0.028, 0.096), bevel=0.008, segs=1), "slate"))
        # Faixa de alerta frontal na tampa
        add_hazard_stripes(
            parts,
            center=(sx * 0.295, cy - hd + 0.018, 0.096),
            width=0.076, height=0.088, depth=0.024,
            face="front", count=3, rot_sign=-sx
        )

    # --- C. FECHO CENTRAL DIANTEIRO DETALHADO (desce ate a linha do corpo e abre com a tampa!) ---
    fy_loc = cy - hd
    # Corpo principal do fecho (cinza-ardosia)
    parts.append((bm_box(0.155, 0.072, 0.185, loc=(0.0, fy_loc - 0.012, 0.022), bevel=0.012, segs=2), "slate"))
    # Moldura branca no topo do fecho
    parts.append((bm_box(0.115, 0.078, 0.115, loc=(0.0, fy_loc - 0.016, 0.044), bevel=0.008, segs=1), "white"))
    # Lingua/trava central cinza-escura
    parts.append((bm_box(0.078, 0.086, 0.095, loc=(0.0, fy_loc - 0.020, 0.036), bevel=0.006, segs=1), "dark"))
    # Botao/detalhe LARANJA na base do fecho (exatamente como na vista frontal!)
    parts.append((bm_box(0.074, 0.082, 0.034, loc=(0.0, fy_loc - 0.018, -0.042), bevel=0.005, segs=1), "orange"))

    # --- D. INTERIOR DA TAMPA (PAINEL CIANO CENTRAL + 4 BARRAS EMISSIVAS + REFORCOS) ---
    in_roof_z = H_LID - roof_t - 0.004  # ~0.140
    # Placa interna escura do teto da tampa
    parts.append((bm_box(W - 0.18, D - 0.18, 0.018, loc=(0.0, cy, in_roof_z), bevel=0.004, segs=1), "dark"))

    # PAINEL LUMINOSO RETANGULAR CIANO CENTRAL NA TAMPA
    parts.append((bm_box(0.28, 0.16, 0.026, loc=(0.0, cy, in_roof_z - 0.010), bevel=0.006, segs=1), "slate"))
    parts.append((bm_box(0.22, 0.11, 0.030, loc=(0.0, cy, in_roof_z - 0.014), bevel=0.004, segs=1), "cyan"))

    # 2 BARRAS EMISSIVAS CIANO LATERAIS (esquerda e direita do painel central)
    for sx in (-1.0, 1.0):
        parts.append((bm_box(0.046, 0.24, 0.022, loc=(sx * 0.305, cy, in_roof_z - 0.008), bevel=0.004, segs=1), "slate"))
        parts.append((bm_box(0.026, 0.19, 0.026, loc=(sx * 0.305, cy, in_roof_z - 0.012), bevel=0.003, segs=1), "cyan"))

    # 4 SEGMENTOS DIAGONAIS EMISSIVOS CIANO NOS CANTOS APONTANDO PARA O CENTRO (fiel a vista aberta!)
    for sx in (-1.0, 1.0):
        for sy in (-1.0, 1.0):
            ang = math.atan2(sy * 0.12, sx * 0.18)
            parts.append((bm_box(0.095, 0.024, 0.022,
                                 loc=(sx * 0.195, cy + sy * 0.135, in_roof_z - 0.010),
                                 rot=(0.0, 0.0, ang), bevel=0.003, segs=1), "cyan"))

    # 2 bracos de dobradica na traseira da tampa
    for sx in (-1.0, 1.0):
        parts.append((bm_box(0.088, 0.052, 0.058, loc=(sx * 0.28, -0.018, 0.016), bevel=0.006, segs=1), "dark"))

    lid_obj = combine_parts_to_object("CrateLid", parts, mats, parent=lid_pivot)
    return lid_pivot, lid_obj


# ==============================================================================
# 3. FINALIZACAO, EXPORTACAO E RENDER DOS 2 PAINEIS DO BAU (FECHADO + ABERTO)
# ==============================================================================

def finalize_meshes_and_uvs(mesh_objs):
    bpy.ops.object.select_all(action='DESELECT')
    for obj in mesh_objs:
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        for mod in list(obj.modifiers):
            bpy.ops.object.modifier_apply(modifier=mod.name)
        bpy.ops.object.mode_set(mode='EDIT')
        bpy.ops.mesh.select_all(action='SELECT')
        bpy.ops.uv.smart_project(angle_limit=math.radians(66.0), island_margin=0.02)
        bpy.ops.object.mode_set(mode='OBJECT')
        obj.select_set(False)


def export_assets(lid_pivot):
    os.makedirs(os.path.dirname(BLEND_OUT), exist_ok=True)
    os.makedirs(os.path.dirname(GLB_OUT), exist_ok=True)

    # Garante tampa fechada em 0 deg antes de salvar .blend e exportar .glb
    lid_pivot.rotation_euler = (0.0, 0.0, 0.0)
    bpy.context.view_layer.update()

    bpy.ops.wm.save_as_mainfile(filepath=BLEND_OUT)
    print(f"[OK] Saved .blend -> {BLEND_OUT}")

    bpy.ops.export_scene.gltf(
        filepath=GLB_OUT,
        export_format='GLB',
        export_yup=True,
        export_apply=True,
        export_texcoords=True,
        export_normals=True,
        export_materials='EXPORT',
        export_extras=False,
        export_cameras=False,
        export_lights=False,
    )
    print(f"[OK] Exported .glb -> {GLB_OUT} ({os.path.getsize(GLB_OUT) / 1024.0:.1f} KB)")


def render_crate_panels(lid_pivot):
    os.makedirs(TMP_DIR, exist_ok=True)
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.cycles.device = 'CPU'
    scene.cycles.samples = 44
    scene.cycles.use_denoising = True
    scene.render.resolution_x = 960
    scene.render.resolution_y = 540
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = 'PNG'
    scene.view_settings.view_transform = 'AgX'
    scene.view_settings.look = 'AgX - Punchy'
    scene.view_settings.exposure = 0.22

    # Fundo estudio neutro-slate
    world = bpy.data.worlds.new("CrateStudioWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = srgb_to_linear("#262D36")
    bg.inputs["Strength"].default_value = 0.72

    # Chao sutil de estudio para sombra de contato
    bpy.ops.mesh.primitive_plane_add(size=10.0, location=(0.0, 0.0, 0.0))
    floor = bpy.context.active_object
    floor.name = "StudioFloor"
    fmat = make_pbr_material("StudioFloorMat", "#2C333D", roughness=0.78, metallic=0.05)
    floor.data.materials.append(fmat)

    def add_area_light(name, loc, target, energy, size, color_hex="#FFFFFF"):
        ld = bpy.data.lights.new(name=name, type='AREA')
        ld.energy = energy
        ld.size = size
        ld.color = srgb_to_linear(color_hex)[:3]
        lo = bpy.data.objects.new(name, ld)
        bpy.context.collection.objects.link(lo)
        lo.location = loc
        direction = Vector(target) - Vector(loc)
        lo.rotation_euler = direction.to_track_quat('-Z', 'Y').to_euler()
        return lo

    center = Vector((0.0, 0.0, 0.34))
    add_area_light("KeyLight",  ( 1.65, -1.95, 1.85), center, 170.0, 1.6, "#FFF6EB")
    add_area_light("FillLight", (-1.85, -1.35, 1.15), center,  85.0, 1.8, "#DCEAFF")
    add_area_light("RimLight",  ( 0.00,  2.10, 1.75), center, 110.0, 1.5, "#E8F4FF")

    cam_data = bpy.data.cameras.new("PreviewCam")
    cam_data.lens = 45.0
    cam_obj = bpy.data.objects.new("PreviewCam", cam_data)
    bpy.context.collection.objects.link(cam_obj)
    scene.camera = cam_obj

    # 1) Bau Fechado 3/4
    lid_pivot.rotation_euler = (0.0, 0.0, 0.0)
    bpy.context.view_layer.update()
    cam_obj.location = (1.28, -1.48, 0.96)
    cam_obj.rotation_euler = (Vector((0.0, 0.0, 0.28)) - cam_obj.location).to_track_quat('-Z', 'Y').to_euler()
    out_closed = os.path.join(TMP_DIR, "crate_closed.png")
    scene.render.filepath = out_closed
    bpy.ops.render.render(write_still=True)
    print(f"[OK] Rendered closed crate -> {out_closed}")

    # 2) Bau Aberto a -105 deg revelando o interior ciano
    lid_pivot.rotation_euler = (math.radians(-105.0), 0.0, 0.0)
    bpy.context.view_layer.update()
    # Luz pontual ciano suave dentro do bau so para realcar o glow no render de apresentacao
    pl_d = bpy.data.lights.new("InteriorGlow", type='POINT')
    pl_d.energy = 14.0
    pl_d.color = srgb_to_linear("#2CEAFF")[:3]
    pl_d.shadow_soft_size = 0.18
    pl_o = bpy.data.objects.new("InteriorGlow", pl_d)
    bpy.context.collection.objects.link(pl_o)
    pl_o.location = (0.0, 0.0, 0.36)

    cam_obj.location = (-1.56, -1.96, 1.62)
    cam_obj.rotation_euler = (Vector((0.0, 0.12, 0.46)) - cam_obj.location).to_track_quat('-Z', 'Y').to_euler()
    out_open = os.path.join(TMP_DIR, "crate_open.png")
    scene.render.filepath = out_open
    bpy.ops.render.render(write_still=True)
    print(f"[OK] Rendered open crate (-105 deg) -> {out_open}")


def main():
    clear_scene()
    mats = create_materials()

    root = bpy.data.objects.new("LootCrateRoot", None)
    bpy.context.collection.objects.link(root)

    body_obj = build_crate_body(root, mats)
    lid_pivot, lid_obj = build_crate_lid(root, mats)

    finalize_meshes_and_uvs([body_obj, lid_obj])
    export_assets(lid_pivot)
    render_crate_panels(lid_pivot)


if __name__ == "__main__":
    main()
