#!/usr/bin/env python3
"""
build_jetpack_universal.py
Modela o Jetpack Universal oficial do Neo Royale no Blender 4.2
a partir da ficha oficial em 4 vistas (/workspace/neo-royale-godot/references/jetpack-oficial-ref.jpg).

Convencao de eixos (padronizada 100% com a Jade em build_jade_blender.py):
  Blender:
    -Y = Frente do personagem (lado de montagem / placa dorsal / alcas taticas)
    +Y = Costas do personagem (lado traseiro blindado / pods / propulsores)
    +Z = Cima
    +X = Esquerda do personagem (_L), -X = Direita do personagem (_R)

  glTF / Godot (export_yup=True):
    +Z = Frente do personagem (alcas taticas apontam para +Z)
    -Z = Costas do personagem (blindagem traseira aponta para -Z)
    +Y = Cima
    +X = Esquerda do personagem (_L), -X = Direita do personagem (_R)

MountRoot:
  Origem (0, 0, 0) na superficie de ancoragem da placa dorsal.
  Dimensoes alvo: ~0.62 m altura x ~0.84 m envergadura com mini-asas x ~0.40 m profundidade (com alcas).
"""

import math
import os
import bpy
import bmesh
from mathutils import Vector, Matrix, Euler

ROOT_DIR = "/workspace/neo-royale-godot"
BLEND_OUT = os.path.join(ROOT_DIR, "design", "jetpack_universal.blend")
GLB_OUT = os.path.join(ROOT_DIR, "assets", "equipment", "jetpack_universal.glb")
PREVIEW_OUT = os.path.join(ROOT_DIR, "design", "jetpack_v2_preview.png")
TMP_DIR = os.path.join(ROOT_DIR, "design", "_tmp_jetpack_v2")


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
                      coat_weight=0.0, coat_roughness=0.12):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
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
    """Exatamente os 5 materiais PBR nomeados exigidos no GLB."""
    return {
        "white": make_pbr_material(
            "Mat_Jetpack_White", "#E4E8EC",
            roughness=0.36, metallic=0.08, coat_weight=0.16, coat_roughness=0.14
        ),
        "dark": make_pbr_material(
            "Mat_Jetpack_DarkMetal", "#3F4852",
            roughness=0.42, metallic=0.58, coat_weight=0.05
        ),
        "orange": make_pbr_material(
            "Mat_Jetpack_Orange", "#E8832A",
            roughness=0.34, metallic=0.10, coat_weight=0.22, coat_roughness=0.12
        ),
        "cyan": make_pbr_material(
            "Mat_Jetpack_CyanGlow", "#2CEAFF",
            roughness=0.16, metallic=0.05,
            emission_hex="#2CEAFF", emission_strength=6.5
        ),
        "straps": make_pbr_material(
            "Mat_Jetpack_Straps", "#8D7550",
            roughness=0.82, metallic=0.0
        ),
    }


MAT_ORDER = ["white", "dark", "orange", "cyan", "straps"]
MAT_IDX = {k: i for i, k in enumerate(MAT_ORDER)}


# ==============================================================================
# BMESH PRIMITIVE HELPERS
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


def bm_cylinder(r_bot, r_top, depth, segs=20, loc=(0, 0, 0), rot=(0, 0, 0), cap=True):
    bm = bmesh.new()
    bmesh.ops.create_cone(
        bm, cap_ends=cap, cap_tris=False, segments=segs,
        radius1=r_bot, radius2=r_top, depth=depth
    )
    m = Matrix.Translation(loc) @ Euler(rot, 'XYZ').to_matrix().to_4x4()
    bmesh.ops.transform(bm, matrix=m, verts=bm.verts[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bm


def bm_prism_y(pts_xz, y0, y1, bevel=0.0, segs=1, scale_back=1.0, offset_back=(0.0, 0.0)):
    """Extruda um poligono 2D no plano XZ de y=y0 (frente) ate y=y1 (tras),
    com suporte a afinamento/chanfro na face traseira."""
    bm = bmesh.new()
    cx = sum(p[0] for p in pts_xz) / len(pts_xz)
    cz = sum(p[1] for p in pts_xz) / len(pts_xz)
    front_v = [bm.verts.new((px, y0, pz)) for (px, pz) in pts_xz]
    back_v = [
        bm.verts.new((
            cx + (px - cx) * scale_back + offset_back[0],
            y1,
            cz + (pz - cz) * scale_back + offset_back[1],
        ))
        for (px, pz) in pts_xz
    ]
    n = len(pts_xz)
    bm.faces.new(front_v)
    bm.faces.new(list(reversed(back_v)))
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((front_v[i], front_v[j], back_v[j], back_v[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    if bevel > 0.0:
        bmesh.ops.bevel(
            bm, geom=bm.edges[:], offset=bevel, segments=segs,
            affect='EDGES', clamp_overlap=True
        )
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bm


def bm_nozzle(r_mount, r_throat, r_exit, length, segs=22):
    """Bocal de propulsao detalhado (eixo local: entrada em z=0, saida em z=-length).
    Inclui colar superior, nervura externa, cone segmentado e cavidade interna profunda."""
    bm = bmesh.new()
    # Perfil revolucionado fechado (externo de cima p/ baixo, depois interno de baixo p/ cima)
    profile = [
        (r_mount * 0.96,  0.000),
        (r_mount * 1.05, -0.006),
        (r_mount * 1.05, -length * 0.22),
        (r_throat * 0.94, -length * 0.28),
        (r_throat * 0.98, -length * 0.36),
        (r_exit * 0.96,  -length * 0.86),
        (r_exit * 1.03,  -length * 0.92),
        (r_exit * 1.00,  -length * 1.00),
        # Labio e interior fundo
        (r_exit * 0.80,  -length * 1.00),
        (r_throat * 0.68, -length * 0.34),
        (r_throat * 0.42, -length * 0.14),
    ]
    rings = []
    for (r, z) in profile:
        ring = []
        for i in range(segs):
            a = 2.0 * math.pi * i / segs
            ring.append(bm.verts.new((r * math.cos(a), r * math.sin(a), z)))
        rings.append(ring)

    for k in range(len(rings) - 1):
        r0 = rings[k]
        r1 = rings[k + 1]
        for i in range(segs):
            j = (i + 1) % segs
            bm.faces.new((r0[i], r0[j], r1[j], r1[i]))

    # Fechar topo e fundo da cavidade interna
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bm


def bm_sweep_strap(points, width, thickness, side_hint=Vector((1, 0, 0))):
    """Varre uma fita tatica de secao retangular limpa ao longo de uma polilinha 3D.
    side_hint define a direcao aproximada da LARGURA da fita."""
    bm = bmesh.new()
    pts = [Vector(p) for p in points]
    n = len(pts)
    rings = []
    hw = width * 0.5
    ht = thickness * 0.5

    for i, p in enumerate(pts):
        if i == 0:
            tangent = (pts[1] - pts[0]).normalized()
        elif i == n - 1:
            tangent = (pts[-1] - pts[-2]).normalized()
        else:
            t1 = (pts[i] - pts[i - 1]).normalized()
            t2 = (pts[i + 1] - pts[i]).normalized()
            tangent = (t1 + t2)
            if tangent.length < 1e-5:
                tangent = t1
            else:
                tangent.normalize()

        # Projeta side_hint ortogonalmente a tangente -> largura sempre plana!
        side = side_hint - tangent * side_hint.dot(tangent)
        if side.length < 1e-4:
            alt = Vector((0, 0, 1)) if abs(tangent.z) < 0.9 else Vector((1, 0, 0))
            side = alt - tangent * alt.dot(tangent)
        side.normalize()
        normal = tangent.cross(side).normalized()

        # 4 cantos com leve chanfro (6 verts por secao para quina suave)
        c = [
            p - side * hw - normal * ht,
            p + side * hw - normal * ht,
            p + side * hw + normal * ht,
            p - side * hw + normal * ht,
        ]
        rings.append([bm.verts.new(v) for v in c])

    for k in range(n - 1):
        r0 = rings[k]
        r1 = rings[k + 1]
        for i in range(4):
            j = (i + 1) % 4
            bm.faces.new((r0[i], r0[j], r1[j], r1[i]))

    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bm


def bm_buckle_at(p_a, p_b, width, thickness, side_hint=Vector((1, 0, 0)), length=0.022):
    """Cria uma fivela retangular metalica envolvendo uma fita entre p_a e p_b."""
    pa = Vector(p_a)
    pb = Vector(p_b)
    mid = (pa + pb) * 0.5
    tangent = (pb - pa).normalized()
    side = side_hint - tangent * side_hint.dot(tangent)
    if side.length < 1e-4:
        alt = Vector((0, 0, 1)) if abs(tangent.z) < 0.9 else Vector((1, 0, 0))
        side = alt - tangent * alt.dot(tangent)
    side.normalize()
    normal = tangent.cross(side).normalized()

    # Matriz local onde X=side, Y=tangent, Z=normal
    rot_m = Matrix((
        (side.x, tangent.x, normal.x, 0.0),
        (side.y, tangent.y, normal.y, 0.0),
        (side.z, tangent.z, normal.z, 0.0),
        (0.0,    0.0,       0.0,      1.0),
    ))
    mat = Matrix.Translation(mid) @ rot_m

    bm = bmesh.new()
    bw = width + 0.011
    bt = thickness + 0.010
    bar = 0.0045
    # 2 barras laterais + 2 barras transversais (moldura vazada realista)
    pieces = [
        (bw, bar, bt, (0.0, -length * 0.5 + bar * 0.5, 0.0)),
        (bw, bar, bt, (0.0,  length * 0.5 - bar * 0.5, 0.0)),
        (bar, length, bt, (-bw * 0.5 + bar * 0.5, 0.0, 0.0)),
        (bar, length, bt, ( bw * 0.5 - bar * 0.5, 0.0, 0.0)),
        # Trava central
        (bw - bar, bar * 0.85, bt * 0.92, (0.0, 0.0, 0.0)),
    ]
    for sx, sy, sz, loc in pieces:
        m = Matrix.Translation(loc) @ Matrix.Diagonal((sx, sy, sz, 1.0))
        bmesh.ops.create_cube(bm, size=1.0, matrix=m)
    bmesh.ops.bevel(bm, geom=bm.edges[:], offset=0.0012, segments=1, affect='EDGES', clamp_overlap=True)
    bmesh.ops.transform(bm, matrix=mat, verts=bm.verts[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bm


def combine_parts_to_object(name, parts, mats_dict, parent=None, location=(0, 0, 0), rotation=(0, 0, 0)):
    """Combina lista de (bmesh, mat_key) em um unico Mesh Object com os 5 slots padronizados."""
    bm_all = bmesh.new()
    for bm_p, mat_key in parts:
        mi = MAT_IDX[mat_key]
        bmesh.ops.recalc_face_normals(bm_p, faces=bm_p.faces[:])
        for f in bm_p.faces:
            f.material_index = mi
        me_tmp = bpy.data.meshes.new("_tmp_merge")
        bm_p.to_mesh(me_tmp)
        bm_p.free()
        bm_all.from_mesh(me_tmp)
        bpy.data.meshes.remove(me_tmp)

    mesh = bpy.data.meshes.new(name)
    bm_all.to_mesh(mesh)
    bm_all.free()

    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.location = location
    obj.rotation_euler = rotation
    if parent is not None:
        obj.parent = parent

    for k in MAT_ORDER:
        obj.data.materials.append(mats_dict[k])

    # Smooth shading limpo (Blender 4.2 - sem use_auto_smooth)
    for poly in obj.data.polygons:
        poly.use_smooth = True

    # Weighted Normal modifier para quinas chanfradas super nitidas
    wn = obj.modifiers.new(name="WeightedNormal", type='WEIGHTED_NORMAL')
    wn.keep_sharp = True

    return obj


def mirror_bm_x(bm):
    """Espelha um bmesh no eixo X preservando normais corretas."""
    bm_c = bm.copy()
    bmesh.ops.transform(bm_c, matrix=Matrix.Diagonal((-1.0, 1.0, 1.0, 1.0)), verts=bm_c.verts[:])
    bmesh.ops.recalc_face_normals(bm_c, faces=bm_c.faces[:])
    return bm_c


# ==============================================================================
# 1. CORPO CENTRAL BLINDADO + PLACA DORSAL + BOCAIS AUXILIARES
# ==============================================================================

def build_central_body(mount_root, mats):
    parts = []

    # --- A. Placa Dorsal Ergonomica (Front / Mounting side, y = 0.00 -> 0.045) ---
    # Moldura externa branca em formato escudo hexagonal
    shield_outer = [
        (-0.055,  0.228),
        ( 0.055,  0.228),
        ( 0.088,  0.195),
        ( 0.122,  0.135),
        ( 0.118,  0.005),
        ( 0.095, -0.145),
        ( 0.062, -0.225),
        (-0.062, -0.225),
        (-0.095, -0.145),
        (-0.118,  0.005),
        (-0.122,  0.135),
        (-0.088,  0.195),
    ]
    parts.append((bm_prism_y(shield_outer, 0.004, 0.055, bevel=0.007, segs=2, scale_back=1.02), "white"))

    # Placa interna cinza-ardosia escura na frente (lado de contato com as costas)
    shield_inner = [
        (-0.046,  0.205),
        ( 0.046,  0.205),
        ( 0.076,  0.175),
        ( 0.104,  0.120),
        ( 0.100,  0.005),
        ( 0.082, -0.135),
        ( 0.052, -0.208),
        (-0.052, -0.208),
        (-0.082, -0.135),
        (-0.100,  0.005),
        (-0.104,  0.120),
        (-0.076,  0.175),
    ]
    parts.append((bm_prism_y(shield_inner, 0.000, 0.025, bevel=0.004, segs=1), "dark"))

    # 4 Almofadas ergonomicas simetricas na placa dorsal (frente, y = -0.008 -> 0.005)
    for sx in (-1.0, 1.0):
        # Almofada superior (ombro/escapula)
        pad_top = [
            (sx * 0.012,  0.148),
            (sx * 0.080,  0.138),
            (sx * 0.088,  0.045),
            (sx * 0.068, -0.015),
            (sx * 0.014, -0.010),
        ]
        if sx < 0:
            pad_top.reverse()
        parts.append((bm_prism_y(pad_top, -0.007, 0.006, bevel=0.003, segs=1, scale_back=1.05), "dark"))

        # Almofada inferior (lombar)
        pad_bot = [
            (sx * 0.014, -0.032),
            (sx * 0.076, -0.040),
            (sx * 0.066, -0.155),
            (sx * 0.040, -0.192),
            (sx * 0.012, -0.188),
        ]
        if sx < 0:
            pad_bot.reverse()
        parts.append((bm_prism_y(pad_bot, -0.007, 0.006, bevel=0.003, segs=1, scale_back=1.05), "dark"))

    # Recorte superior escuro na placa frontal (topo do escudo)
    parts.append((bm_box(0.064, 0.020, 0.024, loc=(0.0, 0.004, 0.195), bevel=0.003, segs=1), "dark"))

    # --- B. Estrutura Mecanica Interna Cinza-Ardosia (Nucleo Central) ---
    core_poly = [
        (-0.068,  0.220),
        ( 0.068,  0.220),
        ( 0.118,  0.145),
        ( 0.114, -0.020),
        ( 0.092, -0.155),
        ( 0.056, -0.232),
        (-0.056, -0.232),
        (-0.092, -0.155),
        (-0.114, -0.020),
        (-0.118,  0.145),
    ]
    parts.append((bm_prism_y(core_poly, 0.040, 0.142, bevel=0.008, segs=2, scale_back=0.86), "dark"))

    # --- C. Blindagem Traseira Branca Esculpida (REAR VIEW hero!) ---
    # Coluna central blindada branca (espinha central com topo chanfrado)
    spine_poly = [
        (-0.048,  0.242),
        ( 0.048,  0.242),
        ( 0.068,  0.178),
        ( 0.054,  0.005),
        ( 0.044, -0.045),
        (-0.044, -0.045),
        (-0.054,  0.005),
        (-0.068,  0.178),
    ]
    parts.append((bm_prism_y(spine_poly, 0.055, 0.176, bevel=0.008, segs=2, scale_back=0.84, offset_back=(0.0, -0.008)), "white"))

    # Recorte retangular escuro no topo do capuz central
    parts.append((bm_box(0.046, 0.036, 0.024, loc=(0.0, 0.146, 0.198), rot=(0.24, 0, 0), bevel=0.003, segs=1), "dark"))

    # Nucleo Emissivo Ciano Trapezoidal Central Superior (REAR VIEW)
    cyan_top_poly = [
        (-0.022,  0.142),
        ( 0.022,  0.142),
        ( 0.017,  0.120),
        (-0.017,  0.120),
    ]
    parts.append((bm_prism_y(cyan_top_poly, 0.158, 0.176, bevel=0.002, segs=1, scale_back=0.92), "cyan"))
    # Moldura escura fina ao redor do nucleo ciano superior
    cyan_top_frame = [
        (-0.028,  0.147),
        ( 0.028,  0.147),
        ( 0.022,  0.115),
        (-0.022,  0.115),
    ]
    parts.append((bm_prism_y(cyan_top_frame, 0.152, 0.170, bevel=0.002, segs=1), "dark"))

    # Flancos blindados brancos (esquerdo e direito da blindagem central)
    for sx in (-1.0, 1.0):
        # Ombro superior branco
        shoulder_poly = [
            (sx * 0.058,  0.222),
            (sx * 0.098,  0.214),
            (sx * 0.130,  0.142),
            (sx * 0.124, -0.020),
            (sx * 0.096, -0.085),
            (sx * 0.064, -0.035),
            (sx * 0.072,  0.145),
        ]
        if sx < 0:
            shoulder_poly.reverse()
        parts.append((bm_prism_y(shoulder_poly, 0.048, 0.148, bevel=0.007, segs=2, scale_back=0.90), "white"))

        # Fenda/Ranhura Emissiva Ciano Vertical (ladeando a espinha central)
        slit_bezel = [
            (sx * 0.044,  0.112),
            (sx * 0.064,  0.104),
            (sx * 0.061,  0.008),
            (sx * 0.043,  0.002),
        ]
        if sx < 0:
            slit_bezel.reverse()
        parts.append((bm_prism_y(slit_bezel, 0.134, 0.157, bevel=0.002, segs=1), "dark"))

        slit_cyan = [
            (sx * 0.048,  0.105),
            (sx * 0.060,  0.099),
            (sx * 0.057,  0.015),
            (sx * 0.047,  0.010),
        ]
        if sx < 0:
            slit_cyan.reverse()
        parts.append((bm_prism_y(slit_cyan, 0.142, 0.163, bevel=0.002, segs=1, scale_back=0.92), "cyan"))

        # Pequeno detalhe ciano no ombro superior (como na REAR VIEW)
        parts.append((bm_box(0.010, 0.018, 0.034, loc=(sx * 0.062, 0.152, 0.194), rot=(0.18, sx * -0.25, 0), bevel=0.002, segs=1), "cyan"))

        # Alojamento escuro das aletas/grelhas laterais (outboard das fendas ciano)
        vent_box = bm_box(0.032, 0.030, 0.102, loc=(sx * 0.088, 0.138, 0.068), rot=(0.0, sx * -0.10, sx * 0.24), bevel=0.003, segs=1)
        parts.append((vent_box, "dark"))
        # 5 Aletas/grelhas inclinadas dentro do alojamento
        for k in range(5):
            zk = 0.032 + k * 0.018
            slat = bm_box(0.028, 0.016, 0.007, loc=(sx * 0.091, 0.150, zk), rot=(0.35, sx * -0.10, sx * 0.24), bevel=0.001, segs=1)
            parts.append((slat, "dark"))

        # "Joelho" blindado branco inferior de onde sai o bocal auxiliar
        knee = bm_tapered_box(0.066, 0.072, 0.056, 0.062, 0.076,
                              loc=(sx * 0.092, 0.112, -0.095),
                              rot=(0.24, sx * 0.56, 0.0), bevel=0.009, segs=2)
        parts.append((knee, "white"))
        # Anel de encaixe escuro do joelho
        knee_ring = bm_cylinder(0.034, 0.036, 0.026, segs=18,
                                loc=(sx * 0.106, 0.122, -0.116),
                                rot=(0.26, sx * 0.62, 0.0))
        parts.append((knee_ring, "dark"))

    # --- D. Grade Central Inferior Nervurada (Louvered Vent Grille) ---
    parts.append((bm_tapered_box(0.072, 0.044, 0.082, 0.050, 0.112,
                                 loc=(0.0, 0.136, -0.098), rot=(-0.12, 0, 0), bevel=0.005, segs=1), "dark"))
    for k in range(5):
        zk = -0.136 + k * 0.019
        parts.append((bm_box(0.060, 0.018, 0.009, loc=(0.0, 0.158, zk), rot=(0.22, 0, 0), bevel=0.0015, segs=1), "dark"))

    # Bloco pelvico inferior blindado cinza-ardosia
    parts.append((bm_tapered_box(0.110, 0.078, 0.146, 0.098, 0.084,
                                 loc=(0.0, 0.086, -0.196), rot=(-0.14, 0, 0), bevel=0.010, segs=2), "dark"))

    # --- E. 2 Bocais Auxiliares Inferiores (Geometria + Coordenadas Exatas dos Nos) ---
    aux_nodes = {}
    for side, sx in (("L", 1.0), ("R", -1.0)):
        # Origem na saida do joelho blindado, apontando para fora (~36 deg) e levemente para tras (~14 deg)
        mount_pos = Vector((sx * 0.108, 0.124, -0.120))
        # Direcao do jato (exaustao): para baixo (-Z), para fora (sx * +X) e ligeiramente para tras (+Y)
        exhaust_dir = Vector((sx * 0.58, 0.24, -0.78)).normalized()
        # Alinhar eixo local -Z do bocal com exhaust_dir
        rot_q = Vector((0.0, 0.0, -1.0)).rotation_difference(exhaust_dir)
        rot_mat = rot_q.to_matrix().to_4x4()

        nozzle_len = 0.092
        bm_n = bm_nozzle(r_mount=0.032, r_throat=0.029, r_exit=0.041, length=nozzle_len, segs=22)
        bmesh.ops.transform(bm_n, matrix=Matrix.Translation(mount_pos) @ rot_mat, verts=bm_n.verts[:])
        parts.append((bm_n, "dark"))

        exit_pos = mount_pos + exhaust_dir * nozzle_len
        aux_nodes[f"Thruster_Aux_{side}"] = (exit_pos, rot_q.to_euler('XYZ'))

    body_obj = combine_parts_to_object("CentralBody", parts, mats, parent=mount_root)
    return body_obj, aux_nodes


# ==============================================================================
# 2. PODS LATERAIS ARTICULADOS + BRACOS DE DOBRADICA + BOCAIS PRINCIPAIS
# ==============================================================================

def build_side_pods(mount_root, mats):
    pod_objs = []
    main_thruster_nodes = {}
    wing_mount_info = {}

    for side, sx in (("L", 1.0), ("R", -1.0)):
        parts_world = []

        # --- A. Braco Mecanico / Dobradica de Ombro conectando Corpo Central ao Pod ---
        # Pivô do ombro no pod: (sx * 0.195, 0.102, 0.145)
        p_body = Vector((sx * 0.110, 0.096, 0.132))
        p_pod = Vector((sx * 0.196, 0.104, 0.152))
        arm_vec = p_pod - p_body
        arm_len = arm_vec.length
        arm_mid = (p_body + p_pod) * 0.5
        arm_rot = Vector((0, 0, 1)).rotation_difference(arm_vec.normalized()).to_euler('XYZ')

        # Tambor cilindrico do pivo no lado interno do pod (eixo Y)
        parts_world.append((bm_cylinder(0.034, 0.034, 0.052, segs=20,
                                        loc=(p_pod.x, p_pod.y, p_pod.z),
                                        rot=(math.pi * 0.5, 0.0, 0.0)), "dark"))
        # Anel de detalhe externo do pivo
        parts_world.append((bm_cylinder(0.022, 0.022, 0.060, segs=16,
                                        loc=(p_pod.x, p_pod.y, p_pod.z),
                                        rot=(math.pi * 0.5, 0.0, 0.0)), "dark"))
        # Tampa branca/metalica sutil no tambor
        parts_world.append((bm_cylinder(0.015, 0.015, 0.064, segs=16,
                                        loc=(p_pod.x, p_pod.y, p_pod.z),
                                        rot=(math.pi * 0.5, 0.0, 0.0)), "white"))

        # Barra superior + barra inferior da articulacao
        parts_world.append((bm_box(0.024, 0.034, arm_len + 0.015,
                                   loc=(arm_mid.x, arm_mid.y, arm_mid.z + 0.012),
                                   rot=arm_rot, bevel=0.004, segs=1), "dark"))
        parts_world.append((bm_box(0.020, 0.028, arm_len + 0.010,
                                   loc=(arm_mid.x, arm_mid.y, arm_mid.z - 0.018),
                                   rot=arm_rot, bevel=0.003, segs=1), "dark"))
        # Estabilizador mecanico inferior (entre flanco central e meio do pod)
        p_low_body = Vector((sx * 0.114, 0.090, 0.020))
        p_low_pod = Vector((sx * 0.210, 0.100, 0.035))
        low_vec = p_low_pod - p_low_body
        low_rot = Vector((0, 0, 1)).rotation_difference(low_vec.normalized()).to_euler('XYZ')
        parts_world.append((bm_cylinder(0.012, 0.012, low_vec.length + 0.01, segs=12,
                                        loc=(p_low_body + p_low_pod) * 0.5,
                                        rot=low_rot), "dark"))

        # --- B. Geometria do Pod Lateral em espaco local do Pod ---
        # Centro do pod: inclinado ~16 deg para fora na base (fiel a ficha oficial!) e ~5 deg para tras
        pod_center = Vector((sx * 0.240, 0.106, 0.054))
        pod_rot = Euler((math.radians(5.0), -sx * math.radians(16.0), 0.0), 'XYZ')
        pod_mat = Matrix.Translation(pod_center) @ pod_rot.to_matrix().to_4x4()

        local_parts = []

        # Nucleo mecanico escuro interno do pod
        local_parts.append((bm_tapered_box(0.090, 0.096, 0.096, 0.104, 0.285,
                                           loc=(0.0, 0.0, 0.015), bevel=0.008, segs=2), "dark"))

        # Carcaca blindada branca principal do pod (chanfrada, limpa, estilo ficha oficial)
        # Metade externa e frontal/traseira em blindagem branca
        local_parts.append((bm_tapered_box(0.102, 0.114, 0.114, 0.122, 0.240,
                                           loc=(sx * 0.006, 0.002, 0.038), bevel=0.014, segs=2), "white"))

        # Painel branco superior chanfrado (encostando na tampa laranja)
        local_parts.append((bm_tapered_box(0.110, 0.116, 0.096, 0.102, 0.068,
                                           loc=(sx * 0.004, 0.000, 0.168), bevel=0.010, segs=2), "white"))

        # Tampa Superior Laranja inclinada + entrada de ar escura no topo (REAR & 3D PERSPECTIVE)
        local_parts.append((bm_tapered_box(0.096, 0.102, 0.072, 0.078, 0.048,
                                           loc=(sx * 0.002, -0.002, 0.214),
                                           rot=(0.0, sx * -0.18, 0.0), bevel=0.008, segs=2), "orange"))
        # Entrada de ar escura no topo da tampa laranja
        local_parts.append((bm_box(0.046, 0.056, 0.022,
                                   loc=(sx * -0.004, -0.002, 0.232),
                                   rot=(0.0, sx * -0.18, 0.0), bevel=0.003, segs=1), "dark"))

        # Detalhe sutil ciano na linha de painel superior do pod (como na REAR VIEW)
        local_parts.append((bm_box(0.036, 0.016, 0.012,
                                   loc=(sx * 0.026, 0.054, 0.092),
                                   rot=(0.0, sx * -0.35, 0.0), bevel=0.002, segs=1), "cyan"))

        # Canaleta metalica escura + Tubo Emissivo Ciano Vertical + 3 aneis de retencao (face traseira/interna)
        tube_x = sx * -0.022
        tube_y = 0.052
        tube_z = 0.025
        # Canal escuro embutido
        local_parts.append((bm_box(0.038, 0.028, 0.156,
                                   loc=(tube_x, tube_y - 0.006, tube_z), bevel=0.004, segs=1), "dark"))
        # Tubo emissivo ciano brilhante
        local_parts.append((bm_cylinder(0.0125, 0.0125, 0.132, segs=16,
                                        loc=(tube_x, tube_y + 0.006, tube_z)), "cyan"))
        # 3 Aneis/abracadeiras de retencao em metal escuro
        for rz in (-0.056, 0.018, 0.088):
            local_parts.append((bm_box(0.040, 0.026, 0.012,
                                       loc=(tube_x, tube_y + 0.004, rz), bevel=0.002, segs=1), "dark"))

        # Colar Inferior Laranja logo acima do bocal principal (muito marcante na ficha!)
        local_parts.append((bm_tapered_box(0.096, 0.106, 0.108, 0.116, 0.052,
                                           loc=(sx * 0.004, 0.004, -0.086), bevel=0.008, segs=2), "orange"))
        # Faixa metalica escura de transicao abaixo do colar laranja
        local_parts.append((bm_cylinder(0.044, 0.048, 0.024, segs=22,
                                        loc=(0.0, 0.0, -0.118)), "dark"))

        # Bocal Principal do Pod (z = -0.122 -> -0.228 no espaco local do pod)
        main_nozzle_start_z = -0.122
        main_nozzle_len = 0.106
        bm_mn = bm_nozzle(r_mount=0.045, r_throat=0.041, r_exit=0.056, length=main_nozzle_len, segs=24)
        bmesh.ops.transform(bm_mn, matrix=Matrix.Translation((0.0, 0.0, main_nozzle_start_z)), verts=bm_mn.verts[:])
        local_parts.append((bm_mn, "dark"))

        # Transformar todas as pecas locais do pod para espaco do MountRoot
        for bm_lp, mk in local_parts:
            bmesh.ops.transform(bm_lp, matrix=pod_mat, verts=bm_lp.verts[:])
            parts_world.append((bm_lp, mk))

        # Posicao e orientacao exata da boca de saida de Thruster_Main_L / R
        exit_local = Vector((0.0, 0.0, main_nozzle_start_z - main_nozzle_len))
        exit_world = pod_mat @ exit_local
        # Eixo local -Z do empty aponta exatamente na direcao de exaustao do pod!
        main_thruster_nodes[f"Thruster_Main_{side}"] = (exit_world, pod_rot)

        # Ponto de encaixe da Mini-Asa no flanco externo do pod
        wing_root_local = Vector((sx * 0.055, 0.004, 0.044))
        wing_root_world = pod_mat @ wing_root_local
        wing_mount_info[side] = (wing_root_world, pod_rot)

        pod_obj = combine_parts_to_object(f"SidePod_{side}", parts_world, mats, parent=mount_root)
        pod_objs.append(pod_obj)

    return pod_objs, main_thruster_nodes, wing_mount_info


# ==============================================================================
# 3. MINI-ASAS SEPARADAS (Wing_L, Wing_R) COM PIVO NO PONTO DE ENCAIXE
# ==============================================================================

def build_mini_wings(mount_root, wing_mount_info, mats):
    wing_objs = []

    for side, sx in (("L", 1.0), ("R", -1.0)):
        root_pos, _pod_rot = wing_mount_info[side]
        parts = []

        # Construido relativo ao pivo (0, 0, 0) na raiz da asa no pod!
        # Envergadura ~0.148 m para cada lado -> envergadura total do jetpack ~0.86 m
        span = 0.148
        droop_z = -0.056   # inclinacao suave para baixo (~20 deg)
        sweep_y = 0.022    # leve enflechamento para tras

        # Base / fairings de encaixe metalico escuro na raiz
        parts.append((bm_box(0.028, 0.066, 0.096, loc=(sx * 0.004, 0.0, 0.0), bevel=0.005, segs=1), "dark"))

        # Corpo principal da mini-asa em blindagem branca (perfil aerodinamico chanfrado)
        bm_w = bmesh.new()
        # Secao na raiz (x = 0)
        r_pts = [
            (0.0,  -0.028,  0.044),
            (0.0,   0.026,  0.036),
            (0.0,   0.028, -0.042),
            (0.0,  -0.024, -0.034),
        ]
        # Secao intermediaria (60% da envergadura)
        m_pts = [
            (sx * span * 0.62, sweep_y * 0.55 - 0.018, droop_z * 0.55 + 0.024),
            (sx * span * 0.62, sweep_y * 0.55 + 0.018, droop_z * 0.55 + 0.018),
            (sx * span * 0.62, sweep_y * 0.55 + 0.016, droop_z * 0.55 - 0.026),
            (sx * span * 0.62, sweep_y * 0.55 - 0.016, droop_z * 0.55 - 0.020),
        ]
        # Secao na ponta (100% da envergadura - ponta afilada estilizada)
        t_pts = [
            (sx * span, sweep_y - 0.008, droop_z + 0.008),
            (sx * span, sweep_y + 0.009, droop_z + 0.005),
            (sx * span, sweep_y + 0.008, droop_z - 0.014),
            (sx * span, sweep_y - 0.007, droop_z - 0.010),
        ]
        vr = [bm_w.verts.new(p) for p in r_pts]
        vm = [bm_w.verts.new(p) for p in m_pts]
        vt = [bm_w.verts.new(p) for p in t_pts]

        bm_w.faces.new(list(reversed(vr)))
        bm_w.faces.new(vt)
        for i in range(4):
            j = (i + 1) % 4
            bm_w.faces.new((vr[i], vr[j], vm[j], vm[i]))
            bm_w.faces.new((vm[i], vm[j], vt[j], vt[i]))
        bmesh.ops.recalc_face_normals(bm_w, faces=bm_w.faces[:])
        bmesh.ops.bevel(bm_w, geom=bm_w.edges[:], offset=0.004, segments=1, affect='EDGES', clamp_overlap=True)
        bmesh.ops.recalc_face_normals(bm_w, faces=bm_w.faces[:])
        parts.append((bm_w, "white"))

        # Borda de ataque / faixa superior Laranja (fiel as 4 vistas!)
        bm_o = bmesh.new()
        or_pts = [
            (sx * 0.002, -0.024, 0.056),
            (sx * 0.002,  0.022, 0.050),
            (sx * 0.002,  0.024, 0.028),
            (sx * 0.002, -0.024, 0.032),
        ]
        ot_pts = [
            (sx * (span + 0.008), sweep_y - 0.007, droop_z + 0.014),
            (sx * (span + 0.008), sweep_y + 0.008, droop_z + 0.011),
            (sx * (span + 0.008), sweep_y + 0.008, droop_z - 0.004),
            (sx * (span + 0.008), sweep_y - 0.007, droop_z - 0.002),
        ]
        vor = [bm_o.verts.new(p) for p in or_pts]
        vot = [bm_o.verts.new(p) for p in ot_pts]
        bm_o.faces.new(list(reversed(vor)))
        bm_o.faces.new(vot)
        for i in range(4):
            j = (i + 1) % 4
            bm_o.faces.new((vor[i], vor[j], vot[j], vot[i]))
        bmesh.ops.recalc_face_normals(bm_o, faces=bm_o.faces[:])
        bmesh.ops.bevel(bm_o, geom=bm_o.edges[:], offset=0.003, segments=1, affect='EDGES', clamp_overlap=True)
        bmesh.ops.recalc_face_normals(bm_o, faces=bm_o.faces[:])
        parts.append((bm_o, "orange"))

        # Linha de painel escura na face superior da asa
        parts.append((bm_box(span * 0.62, 0.006, 0.008,
                             loc=(sx * span * 0.38, sweep_y * 0.38 + 0.018, droop_z * 0.38 + 0.004),
                             rot=(0.0, sx * 0.38, sx * 0.12), bevel=0.001, segs=1), "dark"))

        wing_obj = combine_parts_to_object(
            f"Wing_{side}", parts, mats,
            parent=mount_root, location=root_pos, rotation=(0.0, 0.0, 0.0)
        )
        wing_objs.append(wing_obj)

    return wing_objs


# ==============================================================================
# 4. ALCAS TATICAS MARROM-CAQUI + FAIXA PEITORAL + CINTO ABDOMINAL + FIVELAS
# ==============================================================================

def build_tactical_harness(mount_root, mats):
    parts = []
    strap_w = 0.036
    strap_t = 0.011

    for sx in (-1.0, 1.0):
        # Curva organica da alca de ombro (ancora no topo da placa dorsal -> curva para frente -Y -> desce -> volta a base)
        shoulder_pts = [
            (sx * 0.072,  0.008,  0.170),
            (sx * 0.076, -0.022,  0.194),
            (sx * 0.084, -0.078,  0.204),
            (sx * 0.092, -0.136,  0.184),
            (sx * 0.098, -0.178,  0.132),
            (sx * 0.100, -0.194,  0.068),
            (sx * 0.098, -0.190,  0.004),
            (sx * 0.094, -0.168, -0.056),
            (sx * 0.090, -0.126, -0.102),
            (sx * 0.086, -0.064, -0.128),
            (sx * 0.082,  0.008, -0.134),
        ]
        # side_hint = +X -> largura da alca fica sempre paralela ao eixo X (plana contra ombro/peito!)
        side_h = Vector((1.0, 0.0, 0.0))
        parts.append((bm_sweep_strap(shoulder_pts, strap_w, strap_t, side_hint=side_h), "straps"))

        # Ancoragem metalica superior e inferior na placa dorsal
        parts.append((bm_box(0.044, 0.020, 0.018, loc=(sx * 0.072, 0.008, 0.172), bevel=0.003, segs=1), "dark"))
        parts.append((bm_box(0.044, 0.020, 0.018, loc=(sx * 0.082, 0.008, -0.134), bevel=0.003, segs=1), "dark"))

        # Fivelas/passadores retangulares metalicos ao longo da alca (como na SIDE VIEW & 3D PERSPECTIVE)
        for idx in (2, 5, 7, 9):
            parts.append((bm_buckle_at(shoulder_pts[idx - 1], shoulder_pts[idx],
                                       strap_w, strap_t, side_hint=side_h, length=0.020), "dark"))

        # Cinto abdominal inferior (metade esquerda e direita, aberto na frente com fivelas nas pontas)
        waist_pts = [
            (sx * 0.078,  0.012, -0.168),
            (sx * 0.098, -0.036, -0.190),
            (sx * 0.114, -0.096, -0.218),
            (sx * 0.106, -0.152, -0.244),
            (sx * 0.080, -0.190, -0.260),
            (sx * 0.034, -0.204, -0.268),
        ]
        # Para o cinto horizontal, a largura fica ao longo de Z!
        side_w = Vector((0.0, 0.0, 1.0))
        parts.append((bm_sweep_strap(waist_pts, 0.030, 0.010, side_hint=side_w), "straps"))

        # Ancora do cinto na placa traseira
        parts.append((bm_box(0.024, 0.024, 0.036, loc=(sx * 0.078, 0.010, -0.168), bevel=0.003, segs=1), "dark"))

        # 2 Fivelas retangulares em cada lado do cinto abdominal
        parts.append((bm_buckle_at(waist_pts[2], waist_pts[3], 0.030, 0.010, side_hint=side_w, length=0.022), "dark"))
        parts.append((bm_buckle_at(waist_pts[4], waist_pts[5], 0.030, 0.010, side_hint=side_w, length=0.022), "dark"))

    # Faixa Peitoral Horizontal conectando as duas alcas de ombro + Fivela Central Quick-Release
    chest_pts = [
        (-0.098, -0.193, 0.038),
        (-0.052, -0.200, 0.038),
        ( 0.000, -0.202, 0.038),
        ( 0.052, -0.200, 0.038),
        ( 0.098, -0.193, 0.038),
    ]
    parts.append((bm_sweep_strap(chest_pts, 0.028, 0.010, side_hint=Vector((0, 0, 1))), "straps"))

    # Fivela central peitoral de engate rapido (FRONT VIEW & 3D PERSPECTIVE)
    parts.append((bm_box(0.044, 0.016, 0.030, loc=(0.0, -0.203, 0.038), bevel=0.003, segs=1), "dark"))
    parts.append((bm_box(0.016, 0.020, 0.020, loc=(0.0, -0.204, 0.038), bevel=0.002, segs=1), "dark"))

    harness_obj = combine_parts_to_object("TacticalHarness", parts, mats, parent=mount_root)
    return harness_obj


# ==============================================================================
# 5. UV UNWRAP (SMART UV PROJECT EM 100% DOS MESHES) + APPLY MODIFIERS
# ==============================================================================

def finalize_meshes_and_uvs(mesh_objs):
    bpy.ops.object.select_all(action='DESELECT')
    for obj in mesh_objs:
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        # Aplica WeightedNormal preservando normais suaves
        for mod in list(obj.modifiers):
            bpy.ops.object.modifier_apply(modifier=mod.name)
        # Abre UVs limpas via Smart UV Project
        bpy.ops.object.mode_set(mode='EDIT')
        bpy.ops.mesh.select_all(action='SELECT')
        bpy.ops.uv.smart_project(angle_limit=math.radians(66.0), island_margin=0.02)
        bpy.ops.object.mode_set(mode='OBJECT')
        obj.select_set(False)


# ==============================================================================
# 6. EXPORTACAO .BLEND E .GLB
# ==============================================================================

def export_assets():
    os.makedirs(os.path.dirname(BLEND_OUT), exist_ok=True)
    os.makedirs(os.path.dirname(GLB_OUT), exist_ok=True)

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


# ==============================================================================
# 7. RENDER DE ESTUDIO MULTI-ANGULO (1920x1080, 4 ANGULOS)
# ==============================================================================

def render_studio_preview():
    os.makedirs(TMP_DIR, exist_ok=True)
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.cycles.device = 'CPU'
    scene.cycles.samples = 48
    scene.cycles.use_denoising = True
    scene.render.resolution_x = 960
    scene.render.resolution_y = 540
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = 'PNG'
    scene.view_settings.view_transform = 'AgX'
    scene.view_settings.look = 'AgX - Punchy'
    scene.view_settings.exposure = 0.20

    # Fundo estudio neutro-slate elegante para destacar branco, laranja, ciano e caqui
    world = bpy.data.worlds.new("JetpackStudioWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = srgb_to_linear("#262D36")
    bg.inputs["Strength"].default_value = 0.72

    # Iluminacao 3 pontos + rim ciano suave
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

    center = Vector((0.0, 0.02, -0.02))
    add_area_light("KeyLight",   ( 1.20,  1.35,  1.15), center, 95.0, 1.2, "#FFF5E8")
    add_area_light("FillLight",  (-1.35, -1.10,  0.65), center, 58.0, 1.5, "#DCEAFF")
    add_area_light("RimLight",   ( 0.00, -1.45,  1.05), center, 65.0, 1.3, "#E6F4FF")
    add_area_light("FrontFill",  ( 0.90, -1.30,  0.30), center, 42.0, 1.2, "#FFF4E5")

    cam_data = bpy.data.cameras.new("PreviewCam")
    cam_data.lens = 42.0
    cam_obj = bpy.data.objects.new("PreviewCam", cam_data)
    bpy.context.collection.objects.link(cam_obj)
    scene.camera = cam_obj

    # 4 angulos: Traseira Hero, 3/4 Traseiro-Lateral, Frontal/Alcas, 3/4 Perspectiva Frontal-Lateral
    views = [
        ("rear",        ( 0.00,  1.62,  0.02), (0.0, 0.02, -0.02)),
        ("rear_34",     ( 1.28,  1.20,  0.34), (0.0, 0.02, -0.02)),
        ("front",       ( 0.00, -1.65, -0.02), (0.0, 0.00, -0.03)),
        ("persp_34",    (-1.25, -1.18,  0.46), (0.0, 0.00, -0.03)),
    ]

    rendered_paths = []
    for tag, loc, tgt in views:
        cam_obj.location = loc
        direction = Vector(tgt) - Vector(loc)
        cam_obj.rotation_euler = direction.to_track_quat('-Z', 'Y').to_euler()
        out_p = os.path.join(TMP_DIR, f"view_{tag}.png")
        scene.render.filepath = out_p
        bpy.ops.render.render(write_still=True)
        rendered_paths.append(out_p)
        print(f"[OK] Rendered {tag} -> {out_p}")

    # Compor grade 2x2 (1920x1080) usando bpy.data.images (sem dependencias externas)
    import numpy as np
    grid = np.zeros((1080, 1920, 4), dtype=np.float32)
    coords = [(0, 540), (960, 540), (0, 0), (960, 0)]  # top-left, top-right, bot-left, bot-right (Blender image Y=0 is bottom)
    for path, (ox, oy) in zip(rendered_paths, coords):
        img = bpy.data.images.load(path)
        px = np.array(img.pixels[:], dtype=np.float32).reshape((540, 960, 4))
        grid[oy:oy + 540, ox:ox + 960, :] = px
        bpy.data.images.remove(img)

    # Linhas divisorias sutis
    grid[538:542, :, :3] = 0.08
    grid[:, 958:962, :3] = 0.08

    out_img = bpy.data.images.new("JetpackPreviewGrid", width=1920, height=1080, alpha=False)
    out_img.pixels = grid.ravel().tolist()
    out_img.filepath_raw = PREVIEW_OUT
    out_img.file_format = 'PNG'
    out_img.save()
    bpy.data.images.remove(out_img)
    print(f"[OK] Saved 4-angle studio preview -> {PREVIEW_OUT}")


# ==============================================================================
# MAIN
# ==============================================================================

def main():
    clear_scene()
    mats = create_materials()

    # No raiz exato: MountRoot em (0, 0, 0)
    mount_root = bpy.data.objects.new("MountRoot", None)
    mount_root.empty_display_type = 'PLAIN_AXES'
    mount_root.empty_display_size = 0.12
    bpy.context.collection.objects.link(mount_root)

    body_obj, aux_nodes = build_central_body(mount_root, mats)
    pod_objs, main_nodes, wing_mount_info = build_side_pods(mount_root, mats)
    wing_objs = build_mini_wings(mount_root, wing_mount_info, mats)
    harness_obj = build_tactical_harness(mount_root, mats)

    # Criar Empties exatos dos 4 bocais de propulsao
    all_thrusters = {}
    all_thrusters.update(main_nodes)
    all_thrusters.update(aux_nodes)
    for t_name, (pos, rot_eul) in all_thrusters.items():
        emp = bpy.data.objects.new(t_name, None)
        emp.empty_display_type = 'SINGLE_ARROW'
        emp.empty_display_size = 0.08
        emp.location = pos
        emp.rotation_euler = rot_eul
        emp.parent = mount_root
        bpy.context.collection.objects.link(emp)

    mesh_objs = [body_obj, *pod_objs, *wing_objs, harness_obj]
    finalize_meshes_and_uvs(mesh_objs)

    # Exportar .blend e .glb ANTES de adicionar luzes/cameras de estudio!
    export_assets()

    # Renderizar preview de estudio 1920x1080
    render_studio_preview()


if __name__ == "__main__":
    main()
