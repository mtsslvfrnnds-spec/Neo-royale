#!/usr/bin/env python3
"""
Neo Royale - MD-2: armas estilizadas + caixa de loot (glTF 2.0 / .glb)

Uso:
  /home/box/tools/blender/blender -b --factory-startup --python tools/build_weapons_glb.py
  (adicione "-- --no-preview" para pular o render da vitrine)

Saidas:
  assets/weapons/ar_neo.glb, smg_viper.glb, shotgun_titan.glb, sniper_nova.glb, loot_crate.glb
  design/weapons_preview.png (1600x900)

Convencao de eixos
------------------
Blender e Z-up. O exportador glTF (export_yup=True) mapeia:
    Blender +Y -> glTF -Z      Blender +Z -> glTF +Y      Blender +X -> glTF +X
Por isso TODOS os modelos sao construidos com a frente/cano apontando para +Y no
Blender e o topo em +Z; no .glb final ficam voltados para -Z com topo em +Y.

Armas: centradas na origem (centro da bounding box em (0,0,0)).
loot_crate: centrado em X/Z (glTF), base em Y=0 (glTF), trava frontal em -Z (glTF).

Acabamento: perfis chanfrados (octogonais / cortes diagonais), bevel real aplicado
(bpy.ops / modifier BEVEL), smooth shading por angulo (~38 graus) + Weighted Normal
com arestas vivas preservadas. Materiais PBR estilizados + emissivos, sem texturas.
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
PREVIEW = os.path.join(ROOT, "design", "weapons_preview.png")

SMOOTH_ANGLE = math.radians(38.0)


# ----------------------------------------------------------------------------
# Cena / materiais
# ----------------------------------------------------------------------------
def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for coll in (bpy.data.meshes, bpy.data.materials, bpy.data.objects):
        for item in list(coll):
            coll.remove(item)


def srgb(hex_color):
    hex_color = hex_color.lstrip("#")
    out = []
    for i in (0, 2, 4):
        c = int(hex_color[i:i + 2], 16) / 255.0
        out.append(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4)
    return tuple(out)


MATS = {}


def mat(name, color, metallic=0.0, roughness=0.5, emission=None, strength=0.0):
    if name in MATS and MATS[name].name in bpy.data.materials:
        return MATS[name]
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
    MATS[name] = m
    return m


def palette():
    MATS.clear()
    return {
        # AR Neo
        "graphite": mat("Grafite", "#2b2f36", 0.75, 0.38),
        "graphite_dark": mat("GrafiteEscuro", "#1a1d22", 0.6, 0.45),
        "white": mat("Branco", "#e9edf1", 0.15, 0.32),
        "white_soft": mat("BrancoFosco", "#c9d0d7", 0.2, 0.4),
        "cyan": mat("CianoGlow", "#0a3a44", 0.0, 0.3, "#19e6ff", 6.0),
        "cyan_soft": mat("CianoGlowSuave", "#0a3a44", 0.0, 0.3, "#19e6ff", 3.0),
        "holo": mat("HoloCiano", "#06202a", 0.0, 0.1, "#3ff0ff", 2.2),
        # SMG Viper
        "black": mat("PretoFosco", "#17191d", 0.25, 0.62),
        "black_soft": mat("PretoBorracha", "#0e0f12", 0.0, 0.8),
        "gunmetal": mat("Gunmetal", "#343a42", 0.8, 0.35),
        "teal": mat("VerdeAguaNeon", "#06332c", 0.0, 0.3, "#1dffc8", 6.0),
        "teal_paint": mat("VerdeAgua", "#1fc9a6", 0.3, 0.35),
        # Shotgun Titan
        "steel": mat("AcoEscuro", "#3a3f46", 0.9, 0.34),
        "steel_dark": mat("AcoEscuroFosco", "#23262b", 0.7, 0.5),
        "orange": mat("LaranjaGlow", "#3d1c05", 0.0, 0.3, "#ff7a14", 6.0),
        "amber": mat("AmbarGlow", "#3d2a05", 0.0, 0.3, "#ffb52e", 5.0),
        "orange_paint": mat("Laranja", "#e8641b", 0.3, 0.4),
        "shell_red": mat("CartuchoVermelho", "#b3261e", 0.1, 0.45),
        "brass": mat("Latao", "#c9a04a", 0.9, 0.3),
        # Sniper Nova
        "silver": mat("Prata", "#b9c0c8", 0.95, 0.26),
        "nova_white": mat("BrancoNova", "#eef1f4", 0.1, 0.3),
        "lens": mat("LenteCiano", "#041c26", 0.2, 0.05, "#2fe9ff", 4.5),
        # Loot crate
        "crate": mat("CaixaGrafite", "#2f3a45", 0.55, 0.42),
        "crate_panel": mat("CaixaPainel", "#222a33", 0.5, 0.5),
        "crate_corner": mat("Cantoneira", "#171a1f", 0.8, 0.36),
        "crate_trim": mat("CaixaBranco", "#dfe5ea", 0.2, 0.35),
        "gold": mat("DouradoGlow", "#3d2f05", 0.2, 0.3, "#ffc233", 5.5),
        "screen": mat("TelaTrava", "#041c26", 0.0, 0.2, "#22e8ff", 3.5),
    }


# ----------------------------------------------------------------------------
# Geometria base (bmesh)
# ----------------------------------------------------------------------------
def _link(name, bm, material):
    me = bpy.data.meshes.new(name)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    if material is not None:
        me.materials.append(material)
    return ob


def _apply_transform(ob):
    ob.data.transform(ob.matrix_basis)
    ob.matrix_basis = Matrix.Identity(4)


def bevel(ob, width, segments=2, angle=25.0):
    if width <= 0:
        return ob
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    geom = list(bm.verts) + list(bm.edges)
    bmesh.ops.bevel(
        bm,
        geom=geom,
        offset=width,
        offset_type="OFFSET",
        segments=segments,
        profile=0.5,
        affect="EDGES",
        clamp_overlap=True,
        loop_slide=True,
    )
    bm.to_mesh(ob.data)
    bm.free()
    return ob


def chamfer_rect(w, h, c):
    """Retangulo chanfrado (octogono) no plano (u=horizontal, v=vertical)."""
    hw, hh = w / 2.0, h / 2.0
    c = min(c, hw * 0.9, hh * 0.9)
    return [
        (-hw + c, -hh), (hw - c, -hh), (hw, -hh + c), (hw, hh - c),
        (hw - c, hh), (-hw + c, hh), (-hw, hh - c), (-hw, -hh + c),
    ]


def ngon(n, r, phase=0.0, sx=1.0, sy=1.0):
    return [
        (math.cos(phase + 2 * math.pi * i / n) * r * sx,
         math.sin(phase + 2 * math.pi * i / n) * r * sy)
        for i in range(n)
    ]


def _loft(name, rings, material, close=True, caps=True):
    bm = bmesh.new()
    vrings = [[bm.verts.new(p) for p in ring] for ring in rings]
    n = len(rings[0])
    for a, b in zip(vrings[:-1], vrings[1:]):
        rng = range(n) if close else range(n - 1)
        for i in rng:
            j = (i + 1) % n
            if (Vector(rings[0][i]) - Vector(rings[0][j])).length < 1e-7:
                continue
            try:
                bm.faces.new((a[i], a[j], b[j], b[i]))
            except ValueError:
                pass
    if caps and close:
        bm.faces.new(list(reversed(vrings[0])))
        bm.faces.new(vrings[-1])
    return _link(name, bm, material)


def loft_y(name, sections, material, bevel_w=0.0, bevel_seg=2):
    """sections: lista de (y, perfil[(x,z)...], (cx, cz)). Perfil fechado."""
    rings = []
    for y, prof, (cx, cz) in sections:
        rings.append([(cx + x, y, cz + z) for x, z in prof])
    ob = _loft(name, rings, material)
    return bevel(ob, bevel_w, bevel_seg)


def loft_z(name, sections, material, bevel_w=0.0, bevel_seg=2):
    """sections: lista de (z, perfil[(x,y)...], (cx, cy))."""
    rings = []
    for z, prof, (cx, cy) in sections:
        rings.append([(cx + x, cy + y, z) for x, y in prof])
    ob = _loft(name, rings, material)
    return bevel(ob, bevel_w, bevel_seg)


def prism_x(name, poly_yz, x0, x1, material, bevel_w=0.0, bevel_seg=2):
    """Extruda um poligono do plano lateral (y,z) ao longo de X."""
    rings = [[(x0, y, z) for y, z in poly_yz], [(x1, y, z) for y, z in poly_yz]]
    ob = _loft(name, rings, material)
    return bevel(ob, bevel_w, bevel_seg)


def tube_y(name, y0, y1, r_out, r_in, material, n=16, cx=0.0, cz=0.0, bevel_w=0.0):
    bm = bmesh.new()
    def ring(r, y):
        return [bm.verts.new((cx + math.cos(2 * math.pi * i / n) * r, y,
                              cz + math.sin(2 * math.pi * i / n) * r)) for i in range(n)]
    o0, o1, i0, i1 = ring(r_out, y0), ring(r_out, y1), ring(r_in, y0), ring(r_in, y1)
    for k in range(n):
        j = (k + 1) % n
        bm.faces.new((o0[k], o0[j], o1[j], o1[k]))
        bm.faces.new((i1[k], i1[j], i0[j], i0[k]))
        bm.faces.new((o1[k], o1[j], i1[j], i1[k]))
        bm.faces.new((i0[k], i0[j], o0[j], o0[k]))
    ob = _link(name, bm, material)
    return bevel(ob, bevel_w, 1)


def box(name, size, loc, material, rot=(0, 0, 0), bevel_w=0.0, bevel_seg=2):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    ob = _link(name, bm, material)
    ob.scale = size
    ob.rotation_euler = rot
    ob.location = loc
    _apply_transform(ob)
    return bevel(ob, bevel_w, bevel_seg)


def cyl(name, r, depth, loc, material, axis="Y", n=16, r2=None, rot_extra=(0, 0, 0), bevel_w=0.0):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=n,
                          radius1=r, radius2=r if r2 is None else r2, depth=depth)
    ob = _link(name, bm, material)
    if axis == "Y":
        ob.rotation_euler = (math.radians(90), 0, 0)
    elif axis == "X":
        ob.rotation_euler = (0, math.radians(90), 0)
    ob.rotation_euler = tuple(a + b for a, b in zip(ob.rotation_euler, rot_extra))
    ob.location = loc
    _apply_transform(ob)
    return bevel(ob, bevel_w, 1)


def mirror_x(ob, name=None):
    new = ob.copy()
    new.data = ob.data.copy()
    new.name = name or (ob.name + "_R")
    bpy.context.scene.collection.objects.link(new)
    new.data.transform(Matrix.Diagonal((-1, 1, 1, 1)))
    bm = bmesh.new()
    bm.from_mesh(new.data)
    bmesh.ops.reverse_faces(bm, faces=bm.faces)
    bm.to_mesh(new.data)
    bm.free()
    return new


def both_sides(ob):
    return [ob, mirror_x(ob)]


def move(ob, delta):
    ob.data.transform(Matrix.Translation(Vector(delta)))
    return ob


# ----------------------------------------------------------------------------
# Finalizacao: juntar, sombrear, centralizar, exportar
# ----------------------------------------------------------------------------
def join_and_finish(objs, name):
    bpy.ops.object.select_all(action="DESELECT")
    for ob in objs:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    ob.name = name
    ob.data.name = name

    # remove materiais duplicados nao usados e garante normais coerentes
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(ob.data)
    bm.free()

    bpy.ops.object.shade_smooth_by_angle(angle=SMOOTH_ANGLE)
    wn = ob.modifiers.new("WeightedNormal", "WEIGHTED_NORMAL")
    wn.keep_sharp = True
    wn.weight = 50
    bpy.ops.object.modifier_apply(modifier=wn.name)
    tri = ob.modifiers.new("Triangulate", "TRIANGULATE")
    tri.quad_method = "BEAUTY"
    tri.ngon_method = "BEAUTY"
    bpy.ops.object.modifier_apply(modifier=tri.name)
    return ob


def bounds(ob):
    xs = [v.co.x for v in ob.data.vertices]
    ys = [v.co.y for v in ob.data.vertices]
    zs = [v.co.z for v in ob.data.vertices]
    return (min(xs), max(xs)), (min(ys), max(ys)), (min(zs), max(zs))


def center_origin(ob):
    (x0, x1), (y0, y1), (z0, z1) = bounds(ob)
    move(ob, (-(x0 + x1) / 2, -(y0 + y1) / 2, -(z0 + z1) / 2))


def scale_uniform(ob, f):
    ob.data.transform(Matrix.Scale(f, 4))


def base_origin(ob):
    (x0, x1), (y0, y1), (z0, z1) = bounds(ob)
    move(ob, (-(x0 + x1) / 2, -(y0 + y1) / 2, -z0))


def export_glb(ob, filename):
    path = os.path.join(OUT_DIR, filename)
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_cameras=False,
        export_lights=False,
        export_normals=True,
        export_materials="EXPORT",
        export_animations=False,
        export_skins=False,
        export_morph=False,
    )
    return path


# ----------------------------------------------------------------------------
# 1. AR NEO - rifle de assalto tatico futurista (~0,85 m)
# ----------------------------------------------------------------------------
def build_ar_neo():
    P = palette()
    G, GD, W, WS, C = P["graphite"], P["graphite_dark"], P["white"], P["white_soft"], P["cyan"]
    o = []
    # receptor inferior chanfrado
    o.append(loft_y("ar_lower", [
        (-0.19, chamfer_rect(0.058, 0.070, 0.014), (0, 0.000)),
        (0.17, chamfer_rect(0.058, 0.070, 0.014), (0, 0.000)),
        (0.20, chamfer_rect(0.050, 0.056, 0.012), (0, -0.004)),
    ], G, 0.003))
    # receptor superior branco com nariz diagonal
    o.append(loft_y("ar_upper", [
        (-0.20, chamfer_rect(0.062, 0.050, 0.016), (0, 0.056)),
        (0.15, chamfer_rect(0.062, 0.050, 0.016), (0, 0.056)),
        (0.20, chamfer_rect(0.054, 0.040, 0.013), (0, 0.052)),
    ], W, 0.003))
    # paineis laterais brancos com corte diagonal
    side = [(-0.15, 0.040), (0.10, 0.040), (0.145, 0.012), (0.12, -0.022), (-0.17, -0.022), (-0.185, 0.010)]
    o += both_sides(prism_x("ar_sidepanel", side, 0.028, 0.0345, WS, 0.002))
    # linha ciano diagonal no painel
    stripe = [(-0.12, 0.030), (-0.104, 0.030), (-0.040, -0.014), (-0.056, -0.014)]
    o += both_sides(prism_x("ar_sidestripe", stripe, 0.0345, 0.0375, C, 0.0008, 1))
    # trilho picatinny superior
    o.append(box("ar_rail", (0.026, 0.36, 0.010), (0, -0.02, 0.086), GD, bevel_w=0.0015, bevel_seg=1))
    for i in range(9):
        o.append(box("ar_railtooth", (0.030, 0.012, 0.006), (0, -0.18 + i * 0.04, 0.092), G, bevel_w=0.001, bevel_seg=1))
    # guarda-mao chanfrado
    o.append(loft_y("ar_handguard", [
        (0.19, chamfer_rect(0.060, 0.066, 0.016), (0, 0.022)),
        (0.40, chamfer_rect(0.056, 0.060, 0.015), (0, 0.022)),
        (0.425, chamfer_rect(0.046, 0.050, 0.012), (0, 0.022)),
    ], G, 0.003))
    hg_panel = [(0.215, 0.040), (0.385, 0.040), (0.400, 0.022), (0.385, 0.004), (0.215, 0.004)]
    o += both_sides(prism_x("ar_hgpanel", hg_panel, 0.027, 0.0315, W, 0.0015, 1))
    hg_glow = [(0.235, 0.026), (0.370, 0.026), (0.370, 0.019), (0.235, 0.019)]
    o += both_sides(prism_x("ar_hgglow", hg_glow, 0.0315, 0.0335, C, 0.0006, 1))
    # nucleo de energia ciano sob o guarda-mao
    o.append(box("ar_core", (0.020, 0.16, 0.006), (0, 0.30, -0.012), C, bevel_w=0.001, bevel_seg=1))
    # cano + bloco de gas
    o.append(cyl("ar_barrel", 0.0125, 0.10, (0, 0.455, 0.022), GD, n=14, bevel_w=0.0015))
    o.append(box("ar_gasblock", (0.026, 0.030, 0.034), (0, 0.432, 0.034), G, bevel_w=0.003))
    # freio de boca angular
    o.append(loft_y("ar_muzzle", [
        (0.495, chamfer_rect(0.030, 0.030, 0.008), (0, 0.022)),
        (0.545, chamfer_rect(0.036, 0.034, 0.009), (0, 0.022)),
        (0.552, chamfer_rect(0.030, 0.028, 0.008), (0, 0.022)),
    ], GD, 0.0015, 1))
    o.append(cyl("ar_bore", 0.007, 0.004, (0, 0.551, 0.022), P["black"], n=12))
    for s in (-1, 1):
        o.append(box("ar_muzzleport", (0.004, 0.012, 0.012), (s * 0.0175, 0.520, 0.022), C, bevel_w=0.0008, bevel_seg=1))
    # carregador curvo/angulado
    # carregador curvo: secoes empilhadas em Z (para baixo), avancando em Y (curva)
    o.append(loft_z("ar_mag", [
        (-0.205, chamfer_rect(0.036, 0.062, 0.009), (0, 0.052)),
        (-0.150, chamfer_rect(0.034, 0.058, 0.008), (0, 0.034)),
        (-0.090, chamfer_rect(0.034, 0.056, 0.008), (0, 0.020)),
        (-0.025, chamfer_rect(0.036, 0.058, 0.008), (0, 0.014)),
    ], GD, 0.002))
    o.append(loft_z("ar_magband", [
        (-0.150, chamfer_rect(0.038, 0.062, 0.008), (0, 0.034)),
        (-0.138, chamfer_rect(0.038, 0.062, 0.008), (0, 0.031)),
    ], C, 0.0008, 1))
    # nervuras laterais do carregador
    for zz in (-0.115, -0.080):
        o += both_sides(box("ar_magrib", (0.003, 0.040, 0.006), (0.0175, 0.024, zz), G, bevel_w=0.0006, bevel_seg=1))
    # empunhadura ergonomica inclinada
    grip = [(-0.150, -0.030), (-0.100, -0.030), (-0.128, -0.150), (-0.150, -0.160), (-0.178, -0.150), (-0.172, -0.080)]
    o.append(prism_x("ar_grip", grip, -0.019, 0.019, P["black_soft"], 0.004, 2))
    o.append(box("ar_gripglow", (0.040, 0.008, 0.030), (0, -0.158, -0.100), C, rot=(math.radians(-12), 0, 0), bevel_w=0.001, bevel_seg=1))
    # guarda-mato
    tg = [(-0.098, -0.034), (-0.040, -0.034), (-0.036, -0.070), (-0.046, -0.076), (-0.092, -0.074), (-0.100, -0.066)]
    tg_in = [(-0.090, -0.034), (-0.048, -0.034), (-0.046, -0.064), (-0.052, -0.067), (-0.086, -0.066), (-0.091, -0.060)]
    o.append(prism_x("ar_triggerguard", tg, -0.008, 0.008, G, 0.0015, 1))
    # coronha futurista vazada
    stock_top = [(-0.19, 0.070), (-0.36, 0.062), (-0.40, 0.050), (-0.40, 0.022), (-0.33, 0.026), (-0.19, 0.034)]
    o.append(prism_x("ar_stocktop", stock_top, -0.020, 0.020, W, 0.003))
    stock_bot = [(-0.19, -0.030), (-0.30, -0.034), (-0.345, -0.020), (-0.30, -0.008), (-0.19, -0.004)]
    o.append(prism_x("ar_stockbot", stock_bot, -0.018, 0.018, G, 0.003))
    butt = [(-0.392, 0.058), (-0.420, 0.050), (-0.426, -0.040), (-0.418, -0.070), (-0.396, -0.066), (-0.388, 0.020)]
    o.append(prism_x("ar_butt", butt, -0.024, 0.024, GD, 0.004))
    o.append(box("ar_buttpad", (0.040, 0.008, 0.050), (0, -0.424, -0.012), P["black_soft"], rot=(math.radians(-6), 0, 0), bevel_w=0.002))
    o += both_sides(box("ar_stockglow", (0.003, 0.10, 0.006), (0.0205, -0.29, 0.046), C, rot=(0, 0, 0), bevel_w=0.0006, bevel_seg=1))
    # mira holografica estilizada
    o.append(box("ar_sightbase", (0.040, 0.080, 0.014), (0, -0.03, 0.101), GD, bevel_w=0.002))
    hood = [(-0.065, 0.108), (0.010, 0.108), (0.000, 0.160), (-0.012, 0.168), (-0.058, 0.168), (-0.070, 0.156)]
    hood_obj_l = prism_x("ar_hoodL", hood, -0.024, -0.018, G, 0.0015, 1)
    hood_obj_r = prism_x("ar_hoodR", hood, 0.018, 0.024, G, 0.0015, 1)
    o += [hood_obj_l, hood_obj_r]
    o.append(prism_x("ar_hoodtop", [(-0.058, 0.168), (-0.012, 0.168), (-0.014, 0.176), (-0.056, 0.176)], -0.024, 0.024, W, 0.0015, 1))
    o.append(box("ar_holo", (0.034, 0.003, 0.046), (0, -0.030, 0.138), P["holo"]))
    o.append(box("ar_sightglow", (0.030, 0.004, 0.004), (0, 0.004, 0.160), C, bevel_w=0.0006, bevel_seg=1))
    return o


# ----------------------------------------------------------------------------
# 2. SMG VIPER - submetralhadora compacta (~0,52 m)
# ----------------------------------------------------------------------------
def build_smg_viper():
    P = palette()
    B, BS, GM, T, TP = P["black"], P["black_soft"], P["gunmetal"], P["teal"], P["teal_paint"]
    o = []
    # corpo principal com chanfros fortes e nariz inclinado para frente
    body = [(-0.17, -0.030), (0.10, -0.034), (0.135, -0.010), (0.135, 0.030),
            (0.11, 0.052), (-0.15, 0.056), (-0.18, 0.034), (-0.18, -0.010)]
    o.append(prism_x("smg_body", body, -0.030, 0.030, B, 0.006, 2))
    # carenagem superior
    top = [(-0.15, 0.054), (0.09, 0.050), (0.07, 0.070), (-0.13, 0.074)]
    o.append(prism_x("smg_top", top, -0.022, 0.022, GM, 0.003))
    # paineis laterais com fenda neon
    panel = [(-0.14, 0.036), (0.06, 0.030), (0.085, 0.012), (0.06, -0.014), (-0.15, -0.012), (-0.16, 0.014)]
    o += both_sides(prism_x("smg_panel", panel, 0.029, 0.0335, GM, 0.0015, 1))
    slit = [(-0.12, 0.020), (0.04, 0.014), (0.045, 0.006), (-0.115, 0.012)]
    o += both_sides(prism_x("smg_slit", slit, 0.0335, 0.0355, T, 0.0006, 1))
    o.append(box("smg_topslit", (0.010, 0.14, 0.003), (0, -0.03, 0.0745), T, bevel_w=0.0005, bevel_seg=1))
    # shroud do cano chanfrado com "perfurações" (fendas escuras + aneis)
    o.append(loft_y("smg_shroud", [
        (0.125, chamfer_rect(0.052, 0.052, 0.015), (0, 0.012)),
        (0.235, chamfer_rect(0.046, 0.046, 0.013), (0, 0.012)),
        (0.245, chamfer_rect(0.040, 0.040, 0.011), (0, 0.012)),
    ], B, 0.002))
    for i in range(3):
        yy = 0.150 + i * 0.028
        o += both_sides(box("smg_vent", (0.003, 0.014, 0.020), (0.0235, yy, 0.012), BS))
        o.append(box("smg_venttop", (0.018, 0.012, 0.003), (0, yy, 0.0355), BS))
    o.append(loft_y("smg_shroudring", [
        (0.236, chamfer_rect(0.050, 0.050, 0.014), (0, 0.012)),
        (0.246, chamfer_rect(0.050, 0.050, 0.014), (0, 0.012)),
    ], TP, 0.001, 1))
    o.append(cyl("smg_barrel", 0.011, 0.035, (0, 0.258, 0.012), GM, n=12, bevel_w=0.001))
    o.append(tube_y("smg_muzzle", 0.262, 0.282, 0.017, 0.010, B, n=12, cz=0.012, bevel_w=0.001))
    o.append(cyl("smg_muzzlebore", 0.0095, 0.002, (0, 0.270, 0.012), T, n=12))
    # carregador alongado inclinado para frente
    # carregador alongado inclinado para frente (empilhado em Z)
    o.append(loft_z("smg_mag", [
        (-0.215, chamfer_rect(0.030, 0.044, 0.007), (0, 0.080)),
        (-0.120, chamfer_rect(0.030, 0.046, 0.007), (0, 0.062)),
        (-0.030, chamfer_rect(0.032, 0.050, 0.007), (0, 0.046)),
    ], BS, 0.002))
    o.append(loft_z("smg_magglow", [
        (-0.196, chamfer_rect(0.033, 0.047, 0.007), (0, 0.0765)),
        (-0.186, chamfer_rect(0.033, 0.047, 0.007), (0, 0.0747)),
    ], T, 0.0006, 1))
    for zz in (-0.150, -0.110, -0.070):
        yy = 0.062 + (zz + 0.120) * (-0.18)
        o += both_sides(box("smg_magrib", (0.003, 0.032, 0.005), (0.0155, yy, zz), GM, bevel_w=0.0006, bevel_seg=1))
    # foregrip compacto
    fg = [(0.150, -0.012), (0.185, -0.012), (0.172, -0.100), (0.150, -0.108), (0.136, -0.096)]
    o.append(prism_x("smg_foregrip", fg, -0.016, 0.016, BS, 0.003))
    o.append(box("smg_fgglow", (0.034, 0.006, 0.010), (0, 0.156, -0.070), T, rot=(math.radians(10), 0, 0), bevel_w=0.0006, bevel_seg=1))
    # empunhadura
    grip = [(-0.085, -0.030), (-0.040, -0.030), (-0.062, -0.135), (-0.084, -0.142), (-0.108, -0.132), (-0.104, -0.070)]
    o.append(prism_x("smg_grip", grip, -0.018, 0.018, BS, 0.004))
    tg = [(-0.040, -0.034), (0.010, -0.034), (0.012, -0.066), (0.004, -0.072), (-0.036, -0.070)]
    o.append(prism_x("smg_tguard", tg, -0.007, 0.007, GM, 0.0015, 1))
    # coronha retratil estilizada
    for s in (-1, 1):
        o.append(cyl("smg_stockrod", 0.006, 0.10, (s * 0.018, -0.215, 0.022), GM, n=8))
    plate = [(-0.292, 0.050), (-0.262, 0.054), (-0.256, 0.040), (-0.262, -0.030), (-0.272, -0.044), (-0.290, -0.040)]
    o.append(prism_x("smg_stockplate", plate, -0.026, 0.026, B, 0.003))
    o.append(box("smg_stockglow", (0.030, 0.004, 0.008), (0, -0.2935, 0.012), T, bevel_w=0.0006, bevel_seg=1))
    o.append(prism_x("smg_stockbridge", [(-0.262, 0.034), (-0.176, 0.040), (-0.176, 0.012), (-0.262, 0.008)], -0.020, 0.020, GM, 0.002))
    # mira compacta
    o.append(box("smg_sight", (0.026, 0.040, 0.020), (0, -0.09, 0.084), B, bevel_w=0.003))
    o.append(box("smg_sightdot", (0.012, 0.003, 0.006), (0, -0.1105, 0.086), T, bevel_w=0.0005, bevel_seg=1))
    o.append(prism_x("smg_frontsight", [(0.05, 0.070), (0.075, 0.070), (0.066, 0.092), (0.056, 0.092)], -0.004, 0.004, GM, 0.001, 1))
    return o


# ----------------------------------------------------------------------------
# 3. SHOTGUN TITAN - escopeta pesada (~0,82 m)
# ----------------------------------------------------------------------------
def build_shotgun_titan():
    P = palette()
    S, SD, OR, AM, OP = P["steel"], P["steel_dark"], P["orange"], P["amber"], P["orange_paint"]
    o = []
    # receptor robusto facetado
    o.append(loft_y("sg_receiver", [
        (-0.20, chamfer_rect(0.070, 0.086, 0.020), (0, 0.010)),
        (0.10, chamfer_rect(0.074, 0.090, 0.022), (0, 0.010)),
        (0.13, chamfer_rect(0.064, 0.078, 0.018), (0, 0.010)),
    ], S, 0.003))
    # tampa superior com quinas
    o.append(loft_y("sg_topcover", [
        (-0.19, chamfer_rect(0.050, 0.022, 0.007), (0, 0.062)),
        (0.11, chamfer_rect(0.050, 0.022, 0.007), (0, 0.062)),
    ], SD, 0.002))
    # dissipadores laterais laranja
    for i in range(4):
        yy = -0.15 + i * 0.055
        fin = [(yy, 0.040), (yy + 0.030, 0.040), (yy + 0.022, -0.012), (yy - 0.008, -0.012)]
        o += both_sides(prism_x("sg_fin", fin, 0.036, 0.041, SD, 0.0015, 1))
    o += both_sides(box("sg_sideglow", (0.003, 0.24, 0.006), (0.0415, -0.05, -0.022), OR, bevel_w=0.0006, bevel_seg=1))
    # janela de ejecao
    o.append(box("sg_eject", (0.003, 0.060, 0.026), (0.0375, 0.02, 0.022), P["black"], bevel_w=0.001, bevel_seg=1))
    # cano largo
    o.append(cyl("sg_barrel", 0.024, 0.40, (0, 0.32, 0.034), S, n=16, bevel_w=0.002))
    # shroud ventilado (tubo externo) com aneis
    o.append(tube_y("sg_shroud", 0.14, 0.47, 0.036, 0.027, SD, n=16, cz=0.034, bevel_w=0.0015))
    for yy in (0.15, 0.30, 0.46):
        o.append(tube_y("sg_shroudring", yy - 0.008, yy + 0.008, 0.039, 0.035, S, n=16, cz=0.034, bevel_w=0.001))
    for i in range(4):
        yy = 0.20 + i * 0.065
        o += both_sides(box("sg_shroudvent", (0.004, 0.036, 0.012), (0.0355, yy, 0.034), OR, bevel_w=0.0006, bevel_seg=1))
        o.append(box("sg_shroudventtop", (0.012, 0.036, 0.004), (0, yy, 0.0695), AM, bevel_w=0.0006, bevel_seg=1))
    # boca larga
    o.append(loft_y("sg_muzzle", [
        (0.50, chamfer_rect(0.058, 0.058, 0.016), (0, 0.034)),
        (0.555, chamfer_rect(0.066, 0.064, 0.018), (0, 0.034)),
        (0.565, chamfer_rect(0.058, 0.056, 0.016), (0, 0.034)),
    ], SD, 0.002, 1))
    o.append(cyl("sg_bore", 0.019, 0.004, (0, 0.564, 0.034), P["black"], n=16))
    o.append(tube_y("sg_muzzlering", 0.515, 0.523, 0.0345, 0.030, OP, n=16, cz=0.034))
    # tubo inferior de municao
    o.append(cyl("sg_magtube", 0.017, 0.36, (0, 0.30, -0.014), SD, n=14, bevel_w=0.0015))
    o.append(cyl("sg_magtubecap", 0.020, 0.020, (0, 0.485, -0.014), S, n=14, bevel_w=0.0015))
    # guarda-mao pump frisado
    o.append(loft_y("sg_pump", [
        (0.17, chamfer_rect(0.066, 0.074, 0.018), (0, 0.008)),
        (0.31, chamfer_rect(0.070, 0.078, 0.020), (0, 0.008)),
        (0.33, chamfer_rect(0.062, 0.070, 0.018), (0, 0.008)),
    ], SD, 0.0025))
    for i in range(5):
        yy = 0.19 + i * 0.028
        o.append(loft_y("sg_rib", [
            (yy, chamfer_rect(0.076, 0.084, 0.021), (0, 0.008)),
            (yy + 0.010, chamfer_rect(0.076, 0.084, 0.021), (0, 0.008)),
        ], S, 0.0015, 1))
    o.append(box("sg_pumpglow", (0.030, 0.12, 0.004), (0, 0.25, -0.033), OR, bevel_w=0.0006, bevel_seg=1))
    # suporte lateral de cartuchos
    o.append(box("sg_shellholder", (0.010, 0.17, 0.050), (-0.041, -0.06, 0.012), SD, bevel_w=0.002))
    for i in range(4):
        yy = -0.125 + i * 0.043
        o.append(cyl("sg_shell", 0.0115, 0.058, (-0.052, yy, 0.012), P["shell_red"], axis="Z", n=10))
        o.append(cyl("sg_shellbrass", 0.012, 0.014, (-0.052, yy, -0.012), P["brass"], axis="Z", n=10))
    # empunhadura
    grip = [(-0.17, -0.030), (-0.115, -0.030), (-0.140, -0.135), (-0.160, -0.142), (-0.190, -0.132), (-0.190, -0.070)]
    o.append(prism_x("sg_grip", grip, -0.020, 0.020, P["black_soft"], 0.004))
    tg = [(-0.112, -0.034), (-0.060, -0.034), (-0.058, -0.070), (-0.066, -0.076), (-0.108, -0.074)]
    o.append(prism_x("sg_tguard", tg, -0.008, 0.008, S, 0.0015, 1))
    # coronha reforcada
    stock = [(-0.20, 0.052), (-0.36, 0.046), (-0.40, 0.030), (-0.405, -0.070), (-0.385, -0.080),
             (-0.30, -0.050), (-0.20, -0.034)]
    o.append(prism_x("sg_stock", stock, -0.026, 0.026, SD, 0.005))
    cheek = [(-0.22, 0.052), (-0.35, 0.046), (-0.35, 0.066), (-0.24, 0.070)]
    o.append(prism_x("sg_cheek", cheek, -0.022, 0.022, S, 0.003))
    o.append(box("sg_buttpad", (0.056, 0.014, 0.112), (0, -0.408, -0.022), P["black_soft"], rot=(math.radians(-4), 0, 0), bevel_w=0.004))
    o += both_sides(prism_x("sg_stockglow", [(-0.36, 0.010), (-0.25, 0.004), (-0.25, -0.004), (-0.36, 0.002)], 0.026, 0.029, AM, 0.0006, 1))
    # massa de mira frontal
    o.append(prism_x("sg_frontsight", [(0.50, 0.064), (0.53, 0.064), (0.525, 0.082), (0.508, 0.082)], -0.005, 0.005, OP, 0.001, 1))
    return o


# ----------------------------------------------------------------------------
# 4. SNIPER NOVA - rifle de precisao (~1,22 m)
# ----------------------------------------------------------------------------
def build_sniper_nova():
    P = palette()
    W, SV, G, GD, L = P["nova_white"], P["silver"], P["graphite"], P["graphite_dark"], P["lens"]
    C = P["cyan"]
    o = []
    # chassi longo facetado
    o.append(loft_y("sn_chassis", [
        (-0.26, chamfer_rect(0.052, 0.070, 0.016), (0, 0.000)),
        (0.20, chamfer_rect(0.056, 0.074, 0.018), (0, 0.000)),
        (0.24, chamfer_rect(0.046, 0.060, 0.014), (0, 0.000)),
    ], W, 0.0025))
    # guarda-mao longo prata facetado (secao octogonal girada -> facetas)
    o.append(loft_y("sn_forend", [
        (0.22, chamfer_rect(0.050, 0.062, 0.018), (0, 0.012)),
        (0.56, chamfer_rect(0.044, 0.054, 0.016), (0, 0.012)),
        (0.58, chamfer_rect(0.038, 0.046, 0.013), (0, 0.012)),
    ], SV, 0.002))
    fe_panel = [(0.26, 0.030), (0.53, 0.028), (0.545, 0.012), (0.53, -0.004), (0.26, -0.006)]
    o += both_sides(prism_x("sn_fepanel", fe_panel, 0.0225, 0.0255, G, 0.0012, 1))
    o += both_sides(box("sn_feglow", (0.0025, 0.22, 0.004), (0.0258, 0.395, 0.012), C, bevel_w=0.0005, bevel_seg=1))
    for i in range(4):
        yy = 0.29 + i * 0.06
        o.append(box("sn_fevent", (0.016, 0.030, 0.003), (0, yy, 0.0405 - (yy - 0.29) * 0.012), GD))
    # cano longo
    o.append(cyl("sn_barrel", 0.0135, 0.20, (0, 0.67, 0.014), GD, n=14, bevel_w=0.0012))
    o.append(cyl("sn_barrelring", 0.017, 0.020, (0, 0.585, 0.014), SV, n=14, bevel_w=0.001))
    # freio de boca angular
    o.append(loft_y("sn_brake", [
        (0.765, chamfer_rect(0.030, 0.032, 0.008), (0, 0.014)),
        (0.845, chamfer_rect(0.040, 0.038, 0.010), (0, 0.014)),
        (0.852, chamfer_rect(0.034, 0.032, 0.009), (0, 0.014)),
    ], G, 0.0015, 1))
    for yy in (0.790, 0.820):
        o += both_sides(box("sn_brakeport", (0.004, 0.014, 0.018), (0.0185, yy, 0.014), GD))
    o.append(cyl("sn_bore", 0.007, 0.003, (0, 0.8515, 0.014), P["black"], n=12))
    # trilho elevado da luneta
    o.append(box("sn_rail", (0.024, 0.30, 0.010), (0, -0.02, 0.042), GD, bevel_w=0.0015, bevel_seg=1))
    for yy in (-0.11, 0.07):
        o.append(prism_x("sn_mount", [(yy - 0.018, 0.046), (yy + 0.018, 0.046), (yy + 0.014, 0.078), (yy - 0.014, 0.078)], -0.014, 0.014, G, 0.0015, 1))
    # luneta multi-anel
    sz = 0.098
    o.append(cyl("sn_scope_tube", 0.021, 0.24, (0, -0.02, sz), SV, n=18, bevel_w=0.001))
    o.append(loft_y("sn_scope_obj", [
        (0.10, ngon(18, 0.022), (0, sz)),
        (0.15, ngon(18, 0.034), (0, sz)),
        (0.215, ngon(18, 0.037), (0, sz)),
        (0.222, ngon(18, 0.034), (0, sz)),
    ], W, 0.0012, 1))
    o.append(cyl("sn_scope_objlens", 0.030, 0.003, (0, 0.2215, sz), L, n=18))
    o.append(tube_y("sn_scope_objring", 0.150, 0.160, 0.0355, 0.030, G, n=18, cz=sz))
    o.append(loft_y("sn_scope_eye", [
        (-0.215, ngon(18, 0.026), (0, sz)),
        (-0.205, ngon(18, 0.029), (0, sz)),
        (-0.14, ngon(18, 0.024), (0, sz)),
    ], W, 0.0012, 1))
    o.append(cyl("sn_scope_eyelens", 0.022, 0.003, (0, -0.2155, sz), L, n=18))
    o.append(tube_y("sn_scope_ring1", -0.075, -0.063, 0.0255, 0.020, G, n=18, cz=sz, bevel_w=0.0008))
    o.append(tube_y("sn_scope_ring2", 0.030, 0.042, 0.0255, 0.020, G, n=18, cz=sz, bevel_w=0.0008))
    o.append(tube_y("sn_scope_ring3", 0.095, 0.104, 0.0245, 0.020, C, n=18, cz=sz))
    o.append(cyl("sn_turret", 0.013, 0.022, (0, -0.02, sz + 0.026), G, axis="Z", n=12, bevel_w=0.001))
    o.append(cyl("sn_turret_side", 0.011, 0.020, (0.026, -0.02, sz), G, axis="X", n=12, bevel_w=0.001))
    o.append(cyl("sn_turret_top", 0.009, 0.003, (0, -0.02, sz + 0.038), C, axis="Z", n=12))
    # carregador
    mg = [(-0.02, -0.034), (0.05, -0.034), (0.056, -0.110), (0.040, -0.118), (-0.022, -0.112)]
    o.append(prism_x("sn_mag", mg, -0.017, 0.017, G, 0.0025))
    # empunhadura
    grip = [(-0.15, -0.032), (-0.10, -0.032), (-0.122, -0.130), (-0.142, -0.138), (-0.170, -0.128), (-0.168, -0.070)]
    o.append(prism_x("sn_grip", grip, -0.018, 0.018, GD, 0.004))
    tg = [(-0.098, -0.036), (-0.050, -0.036), (-0.048, -0.068), (-0.056, -0.074), (-0.094, -0.072)]
    o.append(prism_x("sn_tguard", tg, -0.007, 0.007, SV, 0.0012, 1))
    # bipe dobrado estilizado sob o guarda-mao
    o.append(box("sn_bipodmount", (0.030, 0.030, 0.016), (0, 0.50, -0.020), G, bevel_w=0.002))
    for s in (-1, 1):
        leg = box("sn_bipodleg", (0.009, 0.20, 0.009), (s * 0.014, 0.405, -0.034), GD, bevel_w=0.0015, bevel_seg=1)
        o.append(leg)
        o.append(box("sn_bipodfoot", (0.012, 0.022, 0.012), (s * 0.014, 0.305, -0.036), SV, bevel_w=0.0015, bevel_seg=1))
    # coronha de precisao vazada
    st_top = [(-0.26, 0.036), (-0.52, 0.040), (-0.56, 0.030), (-0.56, 0.010), (-0.50, 0.012), (-0.26, 0.006)]
    o.append(prism_x("sn_stocktop", st_top, -0.020, 0.020, W, 0.003))
    st_bot = [(-0.26, -0.034), (-0.40, -0.040), (-0.50, -0.030), (-0.46, -0.014), (-0.26, -0.012)]
    o.append(prism_x("sn_stockbot", st_bot, -0.018, 0.018, SV, 0.003))
    butt = [(-0.555, 0.044), (-0.590, 0.040), (-0.596, -0.070), (-0.584, -0.086), (-0.560, -0.080), (-0.552, 0.000)]
    o.append(prism_x("sn_butt", butt, -0.024, 0.024, G, 0.004))
    o.append(box("sn_buttpad", (0.046, 0.010, 0.120), (0, -0.596, -0.020), GD, rot=(math.radians(-3), 0, 0), bevel_w=0.003))
    cheek = [(-0.30, 0.040), (-0.50, 0.044), (-0.50, 0.062), (-0.32, 0.060)]
    o.append(prism_x("sn_cheek", cheek, -0.018, 0.018, SV, 0.003))
    o.append(cyl("sn_cheekpost", 0.006, 0.020, (0, -0.40, 0.050), G, axis="Z", n=8))
    o += both_sides(box("sn_stockglow", (0.0025, 0.16, 0.005), (0.0205, -0.40, 0.024), C, bevel_w=0.0005, bevel_seg=1))
    return o


# ----------------------------------------------------------------------------
# 5. LOOT CRATE - bau tatico (~0,95 x 0,58 x 0,58 m), base em Z=0, frente +Y
# ----------------------------------------------------------------------------
def crate_profile(w, d, c, corner_cut=0.0):
    """Octogono (chanfro nos 4 cantos) no plano XY."""
    hw, hd = w / 2.0, d / 2.0
    c = min(c, hw * 0.8, hd * 0.8)
    return [
        (-hw + c, -hd), (hw - c, -hd), (hw, -hd + c), (hw, hd - c),
        (hw - c, hd), (-hw + c, hd), (-hw, hd - c), (-hw, -hd + c),
    ]


def build_loot_crate():
    P = palette()
    CR, CP, CC, CT, GD, GO, SC, C = (P["crate"], P["crate_panel"], P["crate_corner"], P["crate_trim"],
                                     P["graphite_dark"], P["gold"], P["screen"], P["cyan"])
    o = []
    W, D = 0.95, 0.58
    # pes
    for sx in (-1, 1):
        for sy in (-1, 1):
            o.append(box("lc_foot", (0.12, 0.10, 0.035), (sx * 0.37, sy * 0.20, 0.0175), CC, bevel_w=0.008))
    # corpo chanfrado (base mais estreita, topo com rebordo)
    o.append(loft_z("lc_body", [
        (0.025, crate_profile(W - 0.06, D - 0.06, 0.07), (0, 0)),
        (0.055, crate_profile(W, D, 0.09), (0, 0)),
        (0.36, crate_profile(W, D, 0.09), (0, 0)),
        (0.385, crate_profile(W - 0.02, D - 0.02, 0.085), (0, 0)),
    ], CR, 0.006))
    # paineis laterais rebaixados (moldura saliente + painel interno escuro)
    for sy in (-1, 1):
        yf = sy * (D / 2.0)
        frame = box("lc_frame_fb", (0.62, 0.016, 0.22), (0, yf + sy * 0.004, 0.215), CT, bevel_w=0.005)
        inner = box("lc_panel_fb", (0.56, 0.016, 0.16), (0, yf + sy * 0.008, 0.215), CP, bevel_w=0.004)
        o += [frame, inner]
        for i in range(3):
            o.append(box("lc_rib_fb", (0.018, 0.012, 0.13), (-0.16 + i * 0.16, yf + sy * 0.014, 0.215), CR, bevel_w=0.003))
    for sx in (-1, 1):
        xf = sx * (W / 2.0)
        o.append(box("lc_frame_side", (0.016, 0.32, 0.22), (xf + sx * 0.004, 0, 0.215), CT, bevel_w=0.005))
        o.append(box("lc_panel_side", (0.016, 0.26, 0.16), (xf + sx * 0.008, 0, 0.215), CP, bevel_w=0.004))
        # alcas laterais
        o.append(box("lc_handle_bar", (0.022, 0.16, 0.026), (xf + sx * 0.040, 0, 0.225), CC, bevel_w=0.006))
        for sy in (-1, 1):
            o.append(box("lc_handle_arm", (0.040, 0.026, 0.026), (xf + sx * 0.020, sy * 0.068, 0.225), CC, bevel_w=0.005))
    # faixa luminosa dourada continua na juncao corpo/tampa
    o.append(loft_z("lc_goldband", [
        (0.372, crate_profile(W + 0.012, D + 0.012, 0.094), (0, 0)),
        (0.404, crate_profile(W + 0.012, D + 0.012, 0.094), (0, 0)),
    ], GO, 0.003, 1))
    # tampa chanfrada (levemente abaulada)
    o.append(loft_z("lc_lid", [
        (0.404, crate_profile(W + 0.004, D + 0.004, 0.09), (0, 0)),
        (0.50, crate_profile(W + 0.004, D + 0.004, 0.09), (0, 0)),
        (0.545, crate_profile(W - 0.05, D - 0.05, 0.08), (0, 0)),
        (0.565, crate_profile(W - 0.12, D - 0.12, 0.07), (0, 0)),
    ], CR, 0.006))
    # nervuras da tampa
    for sx in (-1, 1):
        o.append(box("lc_lidrib", (0.05, 0.40, 0.018), (sx * 0.25, 0, 0.566), CT, bevel_w=0.005))
    # cantoneiras reforcadas
    for sx in (-1, 1):
        for sy in (-1, 1):
            cx, cy = sx * (W / 2.0 - 0.045), sy * (D / 2.0 - 0.045)
            o.append(box("lc_corner_bot", (0.15, 0.15, 0.07), (cx, cy, 0.065), CC, rot=(0, 0, math.radians(45)), bevel_w=0.008))
            o.append(box("lc_corner_top", (0.15, 0.15, 0.07), (cx, cy, 0.515), CC, rot=(0, 0, math.radians(45)), bevel_w=0.008))
            o.append(box("lc_corner_post", (0.075, 0.075, 0.34), (sx * (W / 2.0 - 0.035), sy * (D / 2.0 - 0.035), 0.21),
                         CC, rot=(0, 0, math.radians(45)), bevel_w=0.008))
    # trava frontal digital (frente = +Y Blender -> -Z glTF)
    yf = D / 2.0
    o.append(box("lc_latch_base", (0.20, 0.030, 0.17), (0, yf + 0.012, 0.37), CC, bevel_w=0.008))
    o.append(box("lc_latch_screen", (0.13, 0.012, 0.07), (0, yf + 0.030, 0.385), SC, bevel_w=0.003))
    o.append(box("lc_latch_bar", (0.16, 0.020, 0.026), (0, yf + 0.028, 0.315), CT, bevel_w=0.005))
    for sx in (-1, 1):
        o.append(box("lc_latch_led", (0.018, 0.010, 0.018), (sx * 0.078, yf + 0.030, 0.425), C, bevel_w=0.003))
    # nucleo / emblema ciano na tampa
    o.append(cyl("lc_emblem_ring", 0.105, 0.014, (0, 0, 0.570), CC, axis="Z", n=8, rot_extra=(0, 0, math.radians(22.5)), bevel_w=0.003))
    o.append(cyl("lc_emblem_core", 0.078, 0.016, (0, 0, 0.573), C, axis="Z", n=8, rot_extra=(0, 0, math.radians(22.5)), bevel_w=0.003))
    o.append(cyl("lc_emblem_inner", 0.040, 0.018, (0, 0, 0.575), GO, axis="Z", n=8, rot_extra=(0, 0, math.radians(22.5)), bevel_w=0.002))
    # emblema frontal ciano acima da trava
    o.append(box("lc_front_glow", (0.30, 0.008, 0.012), (0, yf + 0.012, 0.215), C, bevel_w=0.002, bevel_seg=1))
    return o


# ----------------------------------------------------------------------------
# Validacao do GLB (leitura do JSON do header)
# ----------------------------------------------------------------------------
def read_glb_json(path):
    with open(path, "rb") as f:
        data = f.read()
    magic, version, length = struct.unpack_from("<III", data, 0)
    assert magic == 0x46546C67, "nao e GLB"
    clen, ctype = struct.unpack_from("<II", data, 12)
    return json.loads(data[20:20 + clen].decode("utf-8")), len(data)


def validate(path):
    js, size = read_glb_json(path)
    mn = [float("inf")] * 3
    mx = [float("-inf")] * 3
    verts = 0
    tris = 0
    for mesh in js.get("meshes", []):
        for prim in mesh["primitives"]:
            acc = js["accessors"][prim["attributes"]["POSITION"]]
            verts += acc["count"]
            for i in range(3):
                mn[i] = min(mn[i], acc["min"][i])
                mx[i] = max(mx[i], acc["max"][i])
            if "indices" in prim:
                tris += js["accessors"][prim["indices"]]["count"] // 3
            else:
                tris += acc["count"] // 3
    dims = [mx[i] - mn[i] for i in range(3)]
    nodes = [n.get("name", "") for n in js.get("nodes", [])]
    return {
        "file": os.path.basename(path),
        "kb": round(size / 1024.0, 1),
        "verts": verts,
        "tris": tris,
        "min": [round(v, 4) for v in mn],
        "max": [round(v, 4) for v in mx],
        "dims": [round(v, 4) for v in dims],
        "meshes": len(js.get("meshes", [])),
        "materials": [m.get("name") for m in js.get("materials", [])],
        "emissive_materials": sum(1 for m in js.get("materials", []) if "emissiveFactor" in m),
        "cameras": len(js.get("cameras", [])),
        "lights": len(js.get("extensions", {}).get("KHR_lights_punctual", {}).get("lights", [])),
        "nodes": nodes,
        "images": len(js.get("images", [])),
    }


# ----------------------------------------------------------------------------
# Preview
# ----------------------------------------------------------------------------
def render_preview(paths):
    reset_scene()
    scene = bpy.context.scene
    imported = []
    for p in paths:
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=p)
        new = [o for o in bpy.data.objects if o not in before and o.type == "MESH"]
        imported.append(new)

    # Vitrine: caixa a esquerda (de frente), armas empilhadas a direita em vista 3/4 lateral.
    # As armas sao ampliadas 2x apenas na vitrine (os .glb exportados nao mudam).
    from mathutils import Matrix as _M

    def wbounds(group):
        pts = [ob.matrix_world @ Vector(c) for ob in group for c in ob.bound_box]
        return (Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts))),
                Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts))))

    for idx, group in enumerate(imported):
        if idx == 4:
            continue
        for ob in group:
            ob.data.transform(Matrix.Scale(2.0, 4))
        mn, mx = wbounds(group)
        c0 = Vector(((mn.x + mx.x) / 2, (mn.y + mx.y) / 2, 0))
        R = _M.Translation(c0) @ _M.Rotation(math.radians(-70), 4, "Z") @ _M.Translation(-c0)
        for ob in group:
            ob.matrix_world = R @ ob.matrix_world
    bpy.context.view_layer.update()

    all_objs = []
    # caixa
    crate = imported[4]
    mn, mx = wbounds(crate)
    for ob in crate:
        ob.location.x += -1.55 - (mn.x + mx.x) / 2
        ob.location.y += 0.0 - (mn.y + mx.y) / 2
        all_objs.append(ob)
    # armas: sniper, shotgun, AR, SMG de cima para baixo (em Y, que aparece vertical na tela)
    rows = [3, 2, 0, 1]
    y_cursor = 1.75
    for idx in rows:
        group = imported[idx]
        mn, mx = wbounds(group)
        depth = mx.y - mn.y
        cy = y_cursor - depth / 2
        for ob in group:
            ob.location.x += 0.75 - (mn.x + mx.x) / 2
            ob.location.y += cy - (mn.y + mx.y) / 2
            all_objs.append(ob)
        y_cursor -= depth + 0.34
    bpy.context.view_layer.update()

    # piso
    bpy.ops.mesh.primitive_plane_add(size=30, location=(0, 0, -0.33))
    floor = bpy.context.active_object
    fm = bpy.data.materials.new("Piso")
    fm.use_nodes = True
    fb = fm.node_tree.nodes["Principled BSDF"]
    fb.inputs["Base Color"].default_value = (*srgb("#0b0c0f"), 1)
    fb.inputs["Roughness"].default_value = 0.55
    fb.inputs["Metallic"].default_value = 0.1
    floor.data.materials.append(fm)

    world = bpy.data.worlds.new("World")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (*srgb("#0e1014"), 1)
    bg.inputs[1].default_value = 0.5

    def area(name, loc, energy, size, color=(1, 1, 1)):
        ld = bpy.data.lights.new(name, "AREA")
        ld.energy = energy
        ld.size = size
        ld.color = color
        lo = bpy.data.objects.new(name, ld)
        scene.collection.objects.link(lo)
        lo.location = loc
        direction = Vector((0, 0, 0.0)) - Vector(loc)
        lo.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
        return lo

    area("Key", (-3.0, 3.2, 3.5), 1000, 3.0)
    area("Fill", (3.5, 2.8, 1.5), 400, 3.0, (0.85, 0.92, 1.0))
    area("Rim", (0.5, -3.0, 2.5), 700, 2.5, (0.8, 0.9, 1.0))

    pts = [ob.matrix_world @ Vector(c) for ob in all_objs for c in ob.bound_box]
    bmin = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    bmax = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    center = (bmin + bmax) / 2.0
    cam_data = bpy.data.cameras.new("Cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = (bmax.x - bmin.x) * 1.10
    cam = bpy.data.objects.new("Cam", cam_data)
    scene.collection.objects.link(cam)
    cam.location = center + Vector((-1.1, 4.2, 2.0))
    target = center
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.camera = cam

    scene.render.engine = "BLENDER_EEVEE_NEXT"
    scene.eevee.taa_render_samples = 64
    try:
        scene.eevee.use_raytracing = True
    except Exception:
        pass
    scene.render.resolution_x = 1600
    scene.render.resolution_y = 900
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = False
    scene.view_settings.exposure = -0.6
    scene.view_settings.view_transform = "AgX" if "AgX" in [v.identifier for v in scene.view_settings.bl_rna.properties["view_transform"].enum_items] else "Filmic"
    scene.render.image_settings.file_format = "PNG"
    scene.render.filepath = PREVIEW
    bpy.ops.render.render(write_still=True)


# ----------------------------------------------------------------------------
def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    os.makedirs(os.path.dirname(PREVIEW), exist_ok=True)
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []

    builds = [
        ("ar_neo", "AR_Neo", build_ar_neo, center_origin, 0.85),
        ("smg_viper", "SMG_Viper", build_smg_viper, center_origin, 0.52),
        ("shotgun_titan", "Shotgun_Titan", build_shotgun_titan, center_origin, 0.82),
        ("sniper_nova", "Sniper_Nova", build_sniper_nova, center_origin, 1.22),
        ("loot_crate", "Loot_Crate", build_loot_crate, base_origin, None),
    ]
    paths = []
    report = []
    for fname, oname, builder, origin_fn, target_len in builds:
        reset_scene()
        parts = builder()
        ob = join_and_finish(parts, oname)
        if target_len:
            (_, _), (y0, y1), (_, _) = bounds(ob)
            scale_uniform(ob, target_len / (y1 - y0))
        origin_fn(ob)
        paths.append(export_glb(ob, fname + ".glb"))

    for p in paths:
        report.append(validate(p))
    print("=== RELATORIO GLB ===")
    for r in report:
        print(json.dumps(r, ensure_ascii=False))

    if "--no-preview" not in argv:
        render_preview(paths)
        print("Preview:", PREVIEW)


if __name__ == "__main__":
    main()
