#!/usr/bin/env python3
"""
build_dropship_v2.py
Modela a Nave de Transporte (Drop Ship) oficial do Neo Royale no Blender 4.2
a partir da referencia em 4 vistas (/workspace/neo-royale-godot/references/dropship-oficial-ref.jpg).

Convencao de eixos:
  Blender: +Y = Frente (bico), -Y = Traseira (propulsores), +Z = Cima, +X = Direita
  glTF/Godot (export_yup=True): -Z = Frente, +Z = Traseira, +Y = Cima, +X = Direita

Dimensoes alvo: ~18 m de comprimento (Z) x ~16 m de envergadura (X), centrada na origem.
"""

import math
import os
import bpy
import bmesh
import numpy as np
from mathutils import Vector, Matrix, Euler

ROOT_DIR = "/workspace/neo-royale-godot"
BLEND_OUT = os.path.join(ROOT_DIR, "design", "dropship_v2.blend")
GLB_OUT = os.path.join(ROOT_DIR, "assets", "vehicles", "dropship.glb")
PREVIEW_OUT = os.path.join(ROOT_DIR, "design", "dropship_v2_preview.png")
TMP_DIR = os.path.join(ROOT_DIR, "design", "_tmp_dropship_v2")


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


def make_pbr_material(name, hex_color, roughness=0.45, metallic=0.2,
                      emission_hex=None, emission_strength=0.0,
                      coat_weight=0.0, coat_roughness=0.1):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputMaterial")
    out.location = (300, 0)

    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.location = (0, 0)
    bsdf.inputs["Base Color"].default_value = srgb_to_linear(hex_color)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if "Coat Weight" in bsdf.inputs and coat_weight > 0.0:
        bsdf.inputs["Coat Weight"].default_value = coat_weight
        bsdf.inputs["Coat Roughness"].default_value = coat_roughness

    if emission_hex and emission_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = srgb_to_linear(emission_hex)
        bsdf.inputs["Emission Strength"].default_value = emission_strength

    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return mat


def create_materials():
    return {
        "hull_main": make_pbr_material("Mat_Hull_Main", "#496580", roughness=0.42, metallic=0.26),
        "hull_dark": make_pbr_material("Mat_Hull_Dark", "#354B60", roughness=0.48, metallic=0.30),
        "hull_light": make_pbr_material("Mat_Hull_Light", "#607B94", roughness=0.38, metallic=0.24),
        "graphite": make_pbr_material("Mat_Graphite", "#2C333B", roughness=0.38, metallic=0.68),
        "graphite_dark": make_pbr_material("Mat_Graphite_Dark", "#1A1F25", roughness=0.45, metallic=0.72),
        "orange": make_pbr_material("Mat_Stripe_Orange", "#EC8222", roughness=0.36, metallic=0.10),
        "white": make_pbr_material("Mat_Stripe_White", "#E4E8EC", roughness=0.35, metallic=0.08),
        "glass": make_pbr_material("Mat_Canopy_Glass", "#193140", roughness=0.07, metallic=0.20,
                                   coat_weight=1.0, coat_roughness=0.04),
        "cyan": make_pbr_material("Mat_Emissive_Cyan", "#22E6FF", roughness=0.15, metallic=0.0,
                                  emission_hex="#22E6FF", emission_strength=8.5),
        "bay": make_pbr_material("Mat_Bay_Interior", "#243847", roughness=0.52, metallic=0.38),
    }


def create_mesh_object(name, bm, mat=None, collection=None):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()

    for poly in mesh.polygons:
        poly.use_smooth = True

    obj = bpy.data.objects.new(name, mesh)
    if collection is None:
        bpy.context.scene.collection.objects.link(obj)
    else:
        collection.objects.link(obj)

    if mat is not None:
        obj.data.materials.append(mat)
    return obj


def add_bevel_and_weighted_normal(obj, width=0.03, segments=2, angle_deg=30.0):
    bev = obj.modifiers.new(name="Bevel", type="BEVEL")
    bev.width = width
    bev.segments = segments
    bev.limit_method = "ANGLE"
    bev.angle_limit = math.radians(angle_deg)
    bev.use_clamp_overlap = True
    bev.harden_normals = False

    wn = obj.modifiers.new(name="WeightedNormal", type="WEIGHTED_NORMAL")
    wn.keep_sharp = False
    return obj


def build_loft_bm(stations, close_start=True, close_end=True):
    bm = bmesh.new()
    rings = []
    for st in stations:
        ring = [bm.verts.new(Vector(p)) for p in st]
        rings.append(ring)

    n = len(rings[0])
    for i in range(len(rings) - 1):
        r0 = rings[i]
        r1 = rings[i + 1]
        for j in range(n):
            jn = (j + 1) % n
            try:
                bm.faces.new((r0[j], r0[jn], r1[jn], r1[j]))
            except ValueError:
                pass

    if close_start and len(rings) > 0:
        try:
            bm.faces.new(list(reversed(rings[0])))
        except ValueError:
            pass
    if close_end and len(rings) > 0:
        try:
            bm.faces.new(rings[-1])
        except ValueError:
            pass

    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.001)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def make_box_bm(sx, sy, sz, center=(0, 0, 0), rot=(0, 0, 0)):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    mat_s = Matrix.Diagonal((sx, sy, sz, 1.0))
    mat_r = Euler(rot, "XYZ").to_matrix().to_4x4()
    mat_t = Matrix.Translation(Vector(center))
    bmesh.ops.transform(bm, matrix=mat_t @ mat_r @ mat_s, verts=bm.verts)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def mirror_object_x(obj, name):
    mesh_copy = obj.data.copy()
    new_obj = bpy.data.objects.new(name, mesh_copy)
    bpy.context.scene.collection.objects.link(new_obj)
    new_obj.location = (-obj.location.x, obj.location.y, obj.location.z)
    new_obj.rotation_euler = (obj.rotation_euler.x, -obj.rotation_euler.y, -obj.rotation_euler.z)
    new_obj.scale = (-obj.scale.x, obj.scale.y, obj.scale.z)

    for m in obj.modifiers:
        nm = new_obj.modifiers.new(name=m.name, type=m.type)
        for prop in m.bl_rna.properties:
            if not prop.is_readonly and prop.identifier not in ("name", "type"):
                try:
                    setattr(nm, prop.identifier, getattr(m, prop.identifier))
                except Exception:
                    pass

    bpy.context.view_layer.objects.active = new_obj
    bpy.ops.object.select_all(action="DESELECT")
    new_obj.select_set(True)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    bm = bmesh.new()
    bm.from_mesh(new_obj.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(new_obj.data)
    bm.free()
    for poly in new_obj.data.polygons:
        poly.use_smooth = True
    return new_obj


def hull_section(y, w_top, w_mid, w_bot, z_top, z_shoulder, z_mid, z_bot):
    return [
        (-w_top, y, z_top),
        (w_top, y, z_top),
        (w_mid, y, z_shoulder),
        (w_mid * 0.96, y, z_mid),
        (w_bot, y, z_bot),
        (-w_bot, y, z_bot),
        (-w_mid * 0.96, y, z_mid),
        (-w_mid, y, z_shoulder),
    ]


def build_fuselage_and_nose(mats):
    objs = []

    # 1. Nose Cap (dark graphite, Y = +9.00 down to +7.50)
    nose_stations = [
        hull_section(9.00, 0.34, 0.52, 0.38, 2.24, 2.14, 1.96, 1.86),
        hull_section(8.55, 0.52, 0.78, 0.58, 2.38, 2.22, 1.94, 1.76),
        hull_section(7.50, 0.80, 1.24, 0.92, 2.66, 2.42, 1.94, 1.66),
    ]
    bm_nose = build_loft_bm(nose_stations)
    nose_obj = create_mesh_object("Nose_Cap", bm_nose, mats["graphite"])
    add_bevel_and_weighted_normal(nose_obj, width=0.035, segments=2)
    objs.append(nose_obj)

    # 2. Forward Fuselage (Y = +7.55 down to +0.55) with smooth chamfered taper into spine/nacelles
    fwd_stations = [
        hull_section(7.55, 0.80, 1.24, 0.92, 2.66, 2.42, 1.94, 1.66),
        hull_section(5.80, 1.02, 1.92, 1.48, 3.04, 2.64, 1.92, 1.62),
        hull_section(3.80, 1.15, 2.58, 2.02, 3.45, 2.86, 1.94, 1.62),
        hull_section(2.60, 1.18, 2.96, 2.18, 3.60, 2.94, 1.92, 1.32),
        hull_section(1.40, 1.16, 3.16, 2.22, 3.62, 2.92, 1.88, 1.26),
        hull_section(0.55, 1.14, 3.18, 2.22, 3.62, 2.84, 1.86, 1.26),
    ]
    bm_fwd = build_loft_bm(fwd_stations)
    fwd_obj = create_mesh_object("Fuselage_Forward", bm_fwd, mats["hull_main"])
    add_bevel_and_weighted_normal(fwd_obj, width=0.04, segments=2)
    objs.append(fwd_obj)

    # Smooth sloped transition deck on shoulders leading cleanly into nacelle intakes (no harsh step!)
    def deck_sec(y, x_in, x_out, z_in, z_out):
        return [
            (x_in, y, z_in),
            (x_out, y, z_out),
            (x_out, y, z_out - 0.30),
            (x_in, y, z_in - 0.30),
        ]
    deck_st = [
        deck_sec(2.40, 1.12, 2.92, 3.56, 2.94),
        deck_sec(1.10, 1.10, 3.10, 3.50, 2.82),
        deck_sec(-0.45, 1.10, 3.05, 3.18, 2.66),
    ]
    bm_deck = build_loft_bm(deck_st)
    deck_r = create_mesh_object("Shoulder_Deck_R", bm_deck, mats["hull_main"])
    add_bevel_and_weighted_normal(deck_r, width=0.03, segments=2)
    deck_l = mirror_object_x(deck_r, "Shoulder_Deck_L")
    objs.extend([deck_r, deck_l])

    # 3. Central Dorsal Spine (above bay, Y = +0.80 to -7.65)
    spine_stations = [
        hull_section(0.80, 1.12, 1.26, 1.32, 3.62, 3.30, 2.82, 2.58),
        hull_section(-2.50, 1.04, 1.20, 1.32, 3.60, 3.28, 2.82, 2.58),
        hull_section(-5.60, 0.96, 1.16, 1.26, 3.55, 3.22, 2.75, 2.45),
        hull_section(-7.65, 0.72, 0.96, 0.88, 3.38, 3.08, 2.52, 2.12),
    ]
    bm_spine = build_loft_bm(spine_stations)
    spine_obj = create_mesh_object("Fuselage_Spine", bm_spine, mats["hull_main"])
    add_bevel_and_weighted_normal(spine_obj, width=0.035, segments=2)
    objs.append(spine_obj)

    # Dorsal spine panel details
    for idx, (yc, sy, sx) in enumerate([(-0.4, 1.55, 1.25), (-2.8, 1.75, 1.15), (-5.2, 1.65, 1.05)]):
        bm_p = make_box_bm(sx, sy, 0.08, center=(0.0, yc, 3.61))
        p_obj = create_mesh_object(f"Spine_Panel_{idx}", bm_p, mats["hull_dark"])
        add_bevel_and_weighted_normal(p_obj, width=0.015, segments=1)
        objs.append(p_obj)

    for sx_pos in (-0.32, 0.32):
        bm_l = make_box_bm(0.18, 0.42, 0.09, center=(sx_pos, -2.8, 3.64))
        l_obj = create_mesh_object(f"Spine_Latch_{sx_pos:.2f}", bm_l, mats["graphite"])
        add_bevel_and_weighted_normal(l_obj, width=0.012, segments=1)
        objs.append(l_obj)

    # 4. Side Belly Sponsons framing the open Ventral Bay (Y = +0.65 to -7.35)
    def sponson_section(y, x_in, x_out_top, x_out_bot, z_top, z_mid, z_bot):
        return [
            (x_in, y, z_top),
            (x_out_top, y, z_top - 0.12),
            (x_out_top + 0.12, y, z_mid),
            (x_out_bot, y, z_bot),
            (x_in, y, z_bot),
        ]

    sponson_r_st = [
        sponson_section(0.65, 1.32, 3.15, 2.25, 2.86, 1.92, 1.26),
        sponson_section(-2.40, 1.32, 3.25, 2.35, 2.82, 1.92, 1.26),
        sponson_section(-4.70, 1.32, 3.10, 2.25, 2.74, 1.98, 1.48),
        sponson_section(-7.35, 1.15, 2.75, 2.05, 2.66, 2.18, 1.92),
    ]
    bm_sp_r = build_loft_bm(sponson_r_st)
    sp_r = create_mesh_object("Belly_Sponson_R", bm_sp_r, mats["hull_dark"])
    add_bevel_and_weighted_normal(sp_r, width=0.035, segments=2)
    sp_l = mirror_object_x(sp_r, "Belly_Sponson_L")
    objs.extend([sp_r, sp_l])

    # Rear tail under-cap closing behind the bay (Y = -4.65 to -7.65)
    rear_cap_st = [
        hull_section(-4.65, 1.36, 1.40, 1.32, 2.58, 2.35, 1.92, 1.48),
        hull_section(-6.25, 1.24, 1.28, 1.12, 2.54, 2.32, 2.02, 1.76),
        hull_section(-7.65, 0.90, 0.96, 0.80, 2.48, 2.28, 2.12, 1.98),
    ]
    bm_rc = build_loft_bm(rear_cap_st)
    rc_obj = create_mesh_object("Rear_Belly_Cap", bm_rc, mats["hull_dark"])
    add_bevel_and_weighted_normal(rc_obj, width=0.03, segments=2)
    objs.append(rc_obj)

    # Nose skid recess bay
    bm_nw = make_box_bm(1.15, 2.35, 0.34, center=(0.0, 4.95, 1.62))
    nw_obj = create_mesh_object("Nose_Skid_Well", bm_nw, mats["graphite_dark"])
    add_bevel_and_weighted_normal(nw_obj, width=0.02, segments=1)
    objs.append(nw_obj)

    # Forward shoulder accent stripes (white + orange on fuselage sides near cockpit)
    def build_shoulder_stripe(name, y0, y1, mat):
        def shoulder_pts(y):
            t = (7.55 - y) / (7.55 - 3.80)
            w_t = 0.80 + (1.15 - 0.80) * t
            w_m = 1.24 + (2.58 - 1.24) * t
            z_t = 2.66 + (3.45 - 2.66) * t
            z_s = 2.42 + (2.86 - 2.42) * t
            z_m = 1.94 + (1.94 - 1.94) * t
            pad = 0.025
            return [
                (w_t + pad, y, z_t + pad),
                (w_m + pad, y, z_s + pad),
                (w_m * 0.96 + pad, y, z_m + 0.06),
                (w_m * 0.96 - 0.05, y, z_m + 0.06),
                (w_m - 0.04, y, z_s - 0.02),
                (w_t - 0.04, y, z_t - 0.03),
            ]
        bm_s = build_loft_bm([shoulder_pts(y0), shoulder_pts(y1)])
        o = create_mesh_object(name, bm_s, mat)
        add_bevel_and_weighted_normal(o, width=0.008, segments=1)
        return o

    sh_w_r = build_shoulder_stripe("Shoulder_Stripe_White_R", 5.85, 5.38, mats["white"])
    sh_w_l = mirror_object_x(sh_w_r, "Shoulder_Stripe_White_L")
    sh_o_r = build_shoulder_stripe("Shoulder_Stripe_Orange_R", 5.38, 4.92, mats["orange"])
    sh_o_l = mirror_object_x(sh_o_r, "Shoulder_Stripe_Orange_L")
    objs.extend([sh_w_r, sh_w_l, sh_o_r, sh_o_l])

    # Cyan Emissive Shoulder Slits (prominently visible on top & 3/4 views, just ahead of intakes!)
    # Dark bezel + bright cyan core sitting proud on the sloped shoulder deck
    bm_bezel = make_box_bm(1.22, 0.26, 0.09, center=(2.02, 1.48, 3.34), rot=(0.04, 0.33, -0.06))
    bez_r = create_mesh_object("Cyan_Shoulder_Bezel_R", bm_bezel, mats["graphite_dark"])
    add_bevel_and_weighted_normal(bez_r, width=0.015, segments=1)
    bez_l = mirror_object_x(bez_r, "Cyan_Shoulder_Bezel_L")

    bm_cs = make_box_bm(1.10, 0.14, 0.08, center=(2.02, 1.48, 3.38), rot=(0.04, 0.33, -0.06))
    cs_r = create_mesh_object("Cyan_Shoulder_Light_R", bm_cs, mats["cyan"])
    add_bevel_and_weighted_normal(cs_r, width=0.01, segments=1)
    cs_l = mirror_object_x(cs_r, "Cyan_Shoulder_Light_L")
    objs.extend([bez_r, bez_l, cs_r, cs_l])

    # Side flank cyan accent light (visible in side view just below wing leading edge)
    bm_fl = make_box_bm(0.12, 0.72, 0.10, center=(3.14, -1.65, 2.04), rot=(0.0, 0.0, 0.0))
    fl_r = create_mesh_object("Cyan_Flank_Light_R", bm_fl, mats["cyan"])
    add_bevel_and_weighted_normal(fl_r, width=0.012, segments=1)
    fl_l = mirror_object_x(fl_r, "Cyan_Flank_Light_L")
    objs.extend([fl_r, fl_l])

    return objs


def build_cockpit(mats):
    objs = []

    def canopy_sec(y, w_top, w_bot, z_top, z_bot):
        return [
            (-w_top, y, z_top),
            (w_top, y, z_top),
            (w_bot, y, z_bot),
            (-w_bot, y, z_bot),
        ]

    # Raised, sleek canopy glass matching reference silhouette
    glass_st = [
        canopy_sec(7.20, 0.32, 0.58, 2.94, 2.66),
        canopy_sec(5.65, 0.52, 0.84, 3.52, 3.04),
        canopy_sec(4.05, 0.60, 0.92, 3.92, 3.38),
        canopy_sec(2.65, 0.52, 0.82, 3.88, 3.48),
        canopy_sec(2.20, 0.38, 0.64, 3.72, 3.48),
    ]
    bm_glass = build_loft_bm(glass_st)
    glass_obj = create_mesh_object("Cockpit_Glass", bm_glass, mats["glass"])
    add_bevel_and_weighted_normal(glass_obj, width=0.025, segments=2)
    objs.append(glass_obj)

    # Outer structural canopy coaming/frame
    frame_st = [
        canopy_sec(7.42, 0.44, 0.74, 2.86, 2.54),
        canopy_sec(5.65, 0.66, 1.00, 3.42, 2.90),
        canopy_sec(4.05, 0.76, 1.10, 3.82, 3.24),
        canopy_sec(2.35, 0.66, 1.00, 3.78, 3.36),
        canopy_sec(1.90, 0.50, 0.80, 3.64, 3.36),
    ]
    bm_frame = build_loft_bm(frame_st)
    frame_obj = create_mesh_object("Cockpit_Coaming", bm_frame, mats["hull_dark"])
    add_bevel_and_weighted_normal(frame_obj, width=0.03, segments=2)
    objs.append(frame_obj)

    # Center longitudinal mullion
    mullion_st = [
        canopy_sec(7.24, 0.055, 0.065, 2.99, 2.82),
        canopy_sec(5.65, 0.06, 0.07, 3.58, 3.38),
        canopy_sec(4.05, 0.065, 0.075, 3.98, 3.76),
        canopy_sec(2.60, 0.06, 0.07, 3.94, 3.72),
    ]
    bm_mul = build_loft_bm(mullion_st)
    mul_obj = create_mesh_object("Cockpit_Center_Strut", bm_mul, mats["graphite"])
    add_bevel_and_weighted_normal(mul_obj, width=0.012, segments=1)
    objs.append(mul_obj)

    # Transverse canopy ribs
    for idx, (yr, wt, wb, zt, zb) in enumerate([
        (5.60, 0.56, 0.89, 3.58, 3.04),
        (4.05, 0.65, 0.97, 3.98, 3.38),
        (2.70, 0.57, 0.87, 3.93, 3.44),
    ]):
        rib_st = [
            canopy_sec(yr + 0.09, wt, wb, zt, zb),
            canopy_sec(yr - 0.09, wt, wb, zt, zb),
        ]
        bm_rib = build_loft_bm(rib_st)
        rib_obj = create_mesh_object(f"Cockpit_Rib_{idx}", bm_rib, mats["graphite"])
        add_bevel_and_weighted_normal(rib_obj, width=0.012, segments=1)
        objs.append(rib_obj)

    return objs


def wing_leading_y(x):
    t = (x - 2.40) / (7.75 - 2.40)
    return 3.80 + (-5.80 - 3.80) * t


def wing_trailing_y(x):
    t = (x - 2.40) / (7.75 - 2.40)
    return -5.55 + (-7.15 - (-5.55)) * t


def build_wings(mats):
    objs = []

    def airfoil_station(x):
        y_le = wing_leading_y(x)
        y_te = wing_trailing_y(x)
        chord = y_le - y_te
        t = (x - 2.40) / (7.75 - 2.40)
        z_mid = 2.34 - 0.06 * t
        th = 0.62 * (1.0 - 0.62 * t)
        return [
            (x, y_le, z_mid - 0.04 * th),
            (x, y_le - 0.22 * chord, z_mid + 0.52 * th),
            (x, y_le - 0.72 * chord, z_mid + 0.36 * th),
            (x, y_te, z_mid + 0.04 * th),
            (x, y_te + 0.25 * chord, z_mid - 0.40 * th),
            (x, y_le - 0.22 * chord, z_mid - 0.44 * th),
        ]

    wing_st = [airfoil_station(x) for x in (2.35, 3.60, 5.10, 6.60, 7.75)]
    bm_wing_r = build_loft_bm(wing_st)
    wing_r = create_mesh_object("Wing_R", bm_wing_r, mats["hull_main"])
    add_bevel_and_weighted_normal(wing_r, width=0.03, segments=2)
    wing_l = mirror_object_x(wing_r, "Wing_L")
    objs.extend([wing_r, wing_l])

    # Wing Tactical Stripes (White inner + Orange outer)
    def build_wing_stripe(name, x0, x1, mat):
        def stripe_loop(x):
            y_le = wing_leading_y(x) - 0.05
            y_te = wing_trailing_y(x) + 0.05
            chord = y_le - y_te
            t = (x - 2.40) / (7.75 - 2.40)
            z_mid = 2.34 - 0.06 * t
            th = 0.62 * (1.0 - 0.62 * t)
            pad = 0.018
            return [
                (x, y_le + 0.02, z_mid - 0.04 * th),
                (x, y_le - 0.22 * chord, z_mid + 0.52 * th + pad),
                (x, y_le - 0.72 * chord, z_mid + 0.36 * th + pad),
                (x, y_te - 0.02, z_mid + 0.04 * th),
                (x, y_te + 0.25 * chord, z_mid - 0.40 * th - pad),
                (x, y_le - 0.22 * chord, z_mid - 0.44 * th - pad),
            ]
        bm_s = build_loft_bm([stripe_loop(x0), stripe_loop(x1)])
        o = create_mesh_object(name, bm_s, mat)
        add_bevel_and_weighted_normal(o, width=0.008, segments=1)
        return o

    ws_w_r = build_wing_stripe("Wing_Stripe_White_R", 4.78, 5.38, mats["white"])
    ws_w_l = mirror_object_x(ws_w_r, "Wing_Stripe_White_L")
    ws_o_r = build_wing_stripe("Wing_Stripe_Orange_R", 5.38, 5.82, mats["orange"])
    ws_o_l = mirror_object_x(ws_o_r, "Wing_Stripe_Orange_L")
    objs.extend([ws_w_r, ws_w_l, ws_o_r, ws_o_l])

    # Trailing edge dark flap trim
    def flap_sec(x):
        y_te = wing_trailing_y(x)
        t = (x - 2.40) / (7.75 - 2.40)
        z_mid = 2.34 - 0.06 * t
        return [
            (x, y_te + 0.65, z_mid + 0.14),
            (x, y_te - 0.04, z_mid + 0.04),
            (x, y_te - 0.04, z_mid - 0.05),
            (x, y_te + 0.65, z_mid - 0.13),
        ]
    bm_flap = build_loft_bm([flap_sec(3.35), flap_sec(7.25)])
    flap_r = create_mesh_object("Wing_Flap_R", bm_flap, mats["hull_dark"])
    add_bevel_and_weighted_normal(flap_r, width=0.015, segments=1)
    flap_l = mirror_object_x(flap_r, "Wing_Flap_L")
    objs.extend([flap_r, flap_l])

    # Wingtip Pods + Cyan navigation lights
    pod_st = [
        [(7.66, -5.40, 2.40), (7.94, -5.40, 2.36), (7.96, -5.40, 2.22), (7.66, -5.40, 2.18)],
        [(7.62, -6.20, 2.48), (8.00, -6.20, 2.40), (8.00, -6.20, 2.18), (7.62, -6.20, 2.12)],
        [(7.64, -7.25, 2.44), (7.98, -7.25, 2.36), (7.98, -7.25, 2.18), (7.64, -7.25, 2.14)],
        [(7.74, -7.68, 2.36), (7.92, -7.68, 2.32), (7.92, -7.68, 2.22), (7.74, -7.68, 2.20)],
    ]
    bm_pod = build_loft_bm(pod_st)
    pod_r = create_mesh_object("Wingtip_Pod_R", bm_pod, mats["hull_dark"])
    add_bevel_and_weighted_normal(pod_r, width=0.025, segments=2)
    pod_l = mirror_object_x(pod_r, "Wingtip_Pod_L")
    objs.extend([pod_r, pod_l])

    bm_wl = make_box_bm(0.16, 0.78, 0.13, center=(7.89, -5.92, 2.41), rot=(0.06, 0.16, 0.0))
    wl_r = create_mesh_object("Wingtip_Light_R", bm_wl, mats["cyan"])
    add_bevel_and_weighted_normal(wl_r, width=0.015, segments=1)
    wl_l = mirror_object_x(wl_r, "Wingtip_Light_L")
    objs.extend([wl_r, wl_l])

    return objs


def build_nacelles_and_thrusters(mats):
    objs = []
    nx = 2.15

    def nac_sec(y, hw_top, hw_bot, z_top, z_bot):
        return [
            (nx - hw_top, y, z_top),
            (nx + hw_top, y, z_top),
            (nx + hw_bot, y, (z_top + z_bot) * 0.5 + 0.06),
            (nx + hw_bot * 0.92, y, z_bot),
            (nx - hw_bot * 0.92, y, z_bot),
            (nx - hw_bot, y, (z_top + z_bot) * 0.5 + 0.06),
        ]

    nac_st = [
        nac_sec(-0.35, 0.62, 0.78, 3.22, 2.42),
        nac_sec(-1.45, 0.76, 0.94, 3.68, 2.38),
        nac_sec(-4.60, 0.78, 0.96, 3.66, 2.36),
        nac_sec(-7.20, 0.70, 0.88, 3.50, 2.34),
        nac_sec(-7.68, 0.62, 0.78, 3.40, 2.36),
    ]
    bm_nac = build_loft_bm(nac_st)
    nac_r = create_mesh_object("Nacelle_R", bm_nac, mats["hull_main"])
    add_bevel_and_weighted_normal(nac_r, width=0.04, segments=2)
    nac_l = mirror_object_x(nac_r, "Nacelle_L")
    objs.extend([nac_r, nac_l])

    # Intake Dark Cavity + Crisp Proud Louver Slats (clearly visible in top & 3/4 views)
    bm_icav = make_box_bm(1.16, 1.05, 0.42, center=(nx, -0.88, 3.18), rot=(0.42, 0.0, 0.0))
    icav_r = create_mesh_object("Intake_Cavity_R", bm_icav, mats["graphite_dark"])
    add_bevel_and_weighted_normal(icav_r, width=0.018, segments=1)
    icav_l = mirror_object_x(icav_r, "Intake_Cavity_L")
    objs.extend([icav_r, icav_l])

    for i in range(3):
        yy = -0.52 - i * 0.28
        zz = 3.26 + i * 0.13
        bm_sl = make_box_bm(1.12, 0.12, 0.07, center=(nx, yy, zz), rot=(0.35, 0.0, 0.0))
        sl_r = create_mesh_object(f"Intake_Slat_{i}_R", bm_sl, mats["hull_light"])
        add_bevel_and_weighted_normal(sl_r, width=0.01, segments=1)
        sl_l = mirror_object_x(sl_r, f"Intake_Slat_{i}_L")
        objs.extend([sl_r, sl_l])

    # Orange Transverse Band on Nacelle
    band_st = [
        nac_sec(-2.05, 0.785, 0.965, 3.70, 2.52),
        nac_sec(-2.65, 0.785, 0.965, 3.70, 2.52),
    ]
    bm_band = build_loft_bm(band_st)
    band_r = create_mesh_object("Nacelle_Orange_Band_R", bm_band, mats["orange"])
    add_bevel_and_weighted_normal(band_r, width=0.015, segments=1)
    band_l = mirror_object_x(band_r, "Nacelle_Orange_Band_L")
    objs.extend([band_r, band_l])

    # Nacelle top dark accent hatch
    bm_nh = make_box_bm(0.62, 1.55, 0.07, center=(nx, -5.65, 3.59), rot=(-0.05, 0.0, 0.0))
    nh_r = create_mesh_object("Nacelle_Hatch_R", bm_nh, mats["hull_dark"])
    add_bevel_and_weighted_normal(nh_r, width=0.012, segments=1)
    nh_l = mirror_object_x(nh_r, "Nacelle_Hatch_L")
    objs.extend([nh_r, nh_l])

    # Rear Thruster Nozzle (X = +/-2.15, Y = -7.65 to -9.00, Z = 2.84)
    tz = 2.84
    n_seg = 20

    def cyl_ring(y, radius):
        pts = []
        for k in range(n_seg):
            ang = 2.0 * math.pi * k / n_seg
            pts.append((nx + radius * math.cos(ang), y, tz + radius * math.sin(ang)))
        return pts

    nozzle_st = [
        cyl_ring(-7.58, 0.74),
        cyl_ring(-7.88, 0.76),
        cyl_ring(-8.02, 0.68),
        cyl_ring(-8.96, 0.58),
        cyl_ring(-9.00, 0.52),
        cyl_ring(-8.92, 0.48),
        cyl_ring(-8.00, 0.42),
    ]
    bm_noz = build_loft_bm(nozzle_st, close_start=True, close_end=True)
    noz_r = create_mesh_object("Thruster_Nozzle_R", bm_noz, mats["graphite"])
    add_bevel_and_weighted_normal(noz_r, width=0.015, segments=1)
    noz_l = mirror_object_x(noz_r, "Thruster_Nozzle_L")
    objs.extend([noz_r, noz_l])

    # Nozzle radial exterior ribs
    bm_ribs = bmesh.new()
    for k in range(10):
        ang = 2.0 * math.pi * k / 10
        rx = nx + 0.64 * math.cos(ang)
        rz = tz + 0.64 * math.sin(ang)
        bm_r = make_box_bm(0.06, 0.88, 0.08, center=(0, 0, 0))
        mat_rot = Euler((0.0, ang, 0.0), "XYZ").to_matrix().to_4x4()
        mat_tr = Matrix.Translation(Vector((rx, -8.48, rz)))
        bmesh.ops.transform(bm_r, matrix=mat_tr @ mat_rot, verts=bm_r.verts)
        me_tmp = bpy.data.meshes.new("_tmp_rib")
        bm_r.to_mesh(me_tmp)
        bm_r.free()
        bm_ribs.from_mesh(me_tmp)
        bpy.data.meshes.remove(me_tmp)
    ribs_r = create_mesh_object("Thruster_Ribs_R", bm_ribs, mats["graphite_dark"])
    add_bevel_and_weighted_normal(ribs_r, width=0.008, segments=1)
    ribs_l = mirror_object_x(ribs_r, "Thruster_Ribs_L")
    objs.extend([ribs_r, ribs_l])

    # Subtle glowing inner thruster core ring
    core_st = [
        cyl_ring(-8.08, 0.40),
        cyl_ring(-8.16, 0.36),
    ]
    bm_core = build_loft_bm(core_st, close_start=True, close_end=True)
    core_r = create_mesh_object("Thruster_Core_R", bm_core, mats["cyan"])
    core_l = mirror_object_x(core_r, "Thruster_Core_L")
    objs.extend([core_r, core_l])

    return objs


def build_tail_fins(mats):
    objs = []

    def fin_sec(z_h, y_le, y_te, half_th):
        return [
            (-half_th * 0.4, y_le, z_h),
            (half_th * 0.4, y_le, z_h),
            (half_th, y_le - 0.25 * (y_le - y_te), z_h),
            (half_th * 0.5, y_te, z_h),
            (-half_th * 0.5, y_te, z_h),
            (-half_th, y_le - 0.25 * (y_le - y_te), z_h),
        ]

    fin_st = [
        fin_sec(0.00, -3.70, -7.50, 0.14),
        fin_sec(1.15, -5.00, -7.85, 0.11),
        fin_sec(2.35, -6.55, -8.25, 0.08),
    ]
    bm_fin = build_loft_bm(fin_st)
    tilt = math.radians(-22.0)
    mat_fin = Matrix.Translation(Vector((2.76, 0.0, 3.12))) @ Euler((0.0, tilt, 0.0), "XYZ").to_matrix().to_4x4()
    bmesh.ops.transform(bm_fin, matrix=mat_fin, verts=bm_fin.verts)
    fin_r = create_mesh_object("Tail_Fin_R", bm_fin, mats["hull_main"])
    add_bevel_and_weighted_normal(fin_r, width=0.02, segments=2)
    fin_l = mirror_object_x(fin_r, "Tail_Fin_L")
    objs.extend([fin_r, fin_l])

    # Orange Tip Panel on rear upper edge of Tail Fin
    tip_st = [
        fin_sec(1.42, -6.45, -7.96, 0.115),
        fin_sec(2.28, -7.25, -8.24, 0.095),
    ]
    bm_tip = build_loft_bm(tip_st)
    bmesh.ops.transform(bm_tip, matrix=mat_fin, verts=bm_tip.verts)
    tip_r = create_mesh_object("Tail_Fin_Orange_R", bm_tip, mats["orange"])
    add_bevel_and_weighted_normal(tip_r, width=0.012, segments=1)
    tip_l = mirror_object_x(tip_r, "Tail_Fin_Orange_L")
    objs.extend([tip_r, tip_l])

    return objs


def build_bay_interior(mats):
    """
    Hollow ventral drop bay interior named EXACTLY 'BayInterior'.
    Bay bounds: X in [-1.32, +1.32], Y in [-4.65, +0.60], Z in [1.28, 2.58].
    """
    parts = []

    parts.append((make_box_bm(2.68, 5.30, 0.12, center=(0.0, -2.02, 2.56)), 0))
    parts.append((make_box_bm(2.68, 0.14, 1.32, center=(0.0, 0.58, 1.92)), 0))
    parts.append((make_box_bm(2.68, 0.14, 1.12, center=(0.0, -4.64, 2.02)), 0))
    parts.append((make_box_bm(0.14, 5.30, 1.30, center=(-1.31, -2.02, 1.92)), 0))
    parts.append((make_box_bm(0.14, 5.30, 1.30, center=(1.31, -2.02, 1.92)), 0))

    for yr in (-0.15, -1.35, -2.55, -3.75):
        parts.append((make_box_bm(2.48, 0.16, 0.10, center=(0.0, yr, 2.46)), 1))
        parts.append((make_box_bm(0.10, 0.16, 1.10, center=(-1.21, yr, 1.90)), 1))
        parts.append((make_box_bm(0.10, 0.16, 1.10, center=(1.21, yr, 1.90)), 1))

    # Bright Cyan Emissive Lights inside Bay (ceiling front/rear + both side walls)
    parts.append((make_box_bm(0.58, 0.24, 0.10, center=(-0.52, 0.22, 2.45)), 2))
    parts.append((make_box_bm(0.58, 0.24, 0.10, center=(0.52, 0.22, 2.45)), 2))
    parts.append((make_box_bm(0.58, 0.24, 0.10, center=(-0.52, -4.20, 2.45)), 2))
    parts.append((make_box_bm(0.58, 0.24, 0.10, center=(0.52, -4.20, 2.45)), 2))
    parts.append((make_box_bm(0.12, 1.45, 0.18, center=(-1.20, -0.75, 2.16)), 2))
    parts.append((make_box_bm(0.12, 1.45, 0.18, center=(1.20, -0.75, 2.16)), 2))
    parts.append((make_box_bm(0.12, 1.45, 0.18, center=(-1.20, -3.15, 2.16)), 2))
    parts.append((make_box_bm(0.12, 1.45, 0.18, center=(1.20, -3.15, 2.16)), 2))

    # Hydraulic ramp piston housings
    for sx in (-1.15, 1.15):
        parts.append((make_box_bm(0.12, 1.25, 0.12, center=(sx, -1.70, 1.66), rot=(-0.22, 0.0, 0.0)), 1))

    bm_all = bmesh.new()
    for bm_p, mat_idx in parts:
        bmesh.ops.recalc_face_normals(bm_p, faces=bm_p.faces)
        for f in bm_p.faces:
            f.material_index = mat_idx
        me_tmp = bpy.data.meshes.new("_tmp_bay")
        bm_p.to_mesh(me_tmp)
        bm_p.free()
        bm_all.from_mesh(me_tmp)
        bpy.data.meshes.remove(me_tmp)

    bay_obj = create_mesh_object("BayInterior", bm_all, None)
    bay_obj.data.materials.append(mats["bay"])
    bay_obj.data.materials.append(mats["graphite"])
    bay_obj.data.materials.append(mats["cyan"])
    add_bevel_and_weighted_normal(bay_obj, width=0.015, segments=1)
    return bay_obj


def build_drop_ramp(mats):
    """
    Separate mesh named EXACTLY 'DropRamp' with pivot at front hinge (0.0, +0.35, 1.32)
    in Blender space -> (0.0, 1.32, -0.35) in glTF space.
    Length ~3.95 m so opening ~19 deg reaches ground level cleanly without clipping!
    """
    hinge = Vector((0.0, 0.35, 1.32))
    parts = []

    parts.append((make_box_bm(2.30, 3.95, 0.16, center=(0.0, -1.975, -0.02)), 0))
    parts.append((make_box_bm(0.18, 3.85, 0.24, center=(-1.10, -1.93, 0.04)), 1))
    parts.append((make_box_bm(0.18, 3.85, 0.24, center=(1.10, -1.93, 0.04)), 1))
    parts.append((make_box_bm(2.18, 0.40, 0.11, center=(0.0, -4.08, -0.04), rot=(-0.12, 0.0, 0.0)), 2))
    parts.append((make_box_bm(2.38, 0.22, 0.22, center=(0.0, 0.0, 0.02)), 2))

    for k in range(9):
        yk = -0.38 - k * 0.39
        parts.append((make_box_bm(1.88, 0.10, 0.045, center=(0.0, yk, 0.075)), 2))
        parts.append((make_box_bm(1.88, 0.14, 0.04, center=(0.0, yk, -0.105)), 1))

    bm_all = bmesh.new()
    for bm_p, mat_idx in parts:
        bmesh.ops.recalc_face_normals(bm_p, faces=bm_p.faces)
        for f in bm_p.faces:
            f.material_index = mat_idx
        me_tmp = bpy.data.meshes.new("_tmp_ramp")
        bm_p.to_mesh(me_tmp)
        bm_p.free()
        bm_all.from_mesh(me_tmp)
        bpy.data.meshes.remove(me_tmp)

    ramp_obj = create_mesh_object("DropRamp", bm_all, None)
    ramp_obj.data.materials.append(mats["hull_light"])
    ramp_obj.data.materials.append(mats["hull_dark"])
    ramp_obj.data.materials.append(mats["graphite"])
    ramp_obj.location = hinge
    ramp_obj.rotation_euler = (0.0, 0.0, 0.0)
    add_bevel_and_weighted_normal(ramp_obj, width=0.014, segments=1)
    return ramp_obj


def build_landing_skids(mats):
    objs = []

    def make_skid_assembly(name, cx, cy, z_top, skid_len=2.45, skid_w=0.62):
        parts = []
        parts.append(make_box_bm(skid_w, skid_len * 0.78, 0.14, center=(cx, cy, 0.07)))
        parts.append(make_box_bm(skid_w * 0.92, 0.42, 0.12, center=(cx, cy + skid_len * 0.44, 0.16), rot=(0.45, 0.0, 0.0)))
        parts.append(make_box_bm(skid_w * 0.92, 0.36, 0.12, center=(cx, cy - skid_len * 0.43, 0.15), rot=(-0.42, 0.0, 0.0)))

        strut_h = z_top - 0.10
        strut_len = math.hypot(strut_h, 0.52)
        ang_x = math.atan2(0.52, strut_h)
        for dy_s in (0.34, -0.34):
            parts.append(make_box_bm(0.16, 0.22, strut_len,
                                     center=(cx, cy + dy_s + 0.20, 0.10 + strut_h * 0.5),
                                     rot=(-ang_x, 0.0, 0.0)))
        parts.append(make_box_bm(skid_w * 0.65, 0.95, 0.14, center=(cx, cy + 0.04, 0.22)))

        bm_all = bmesh.new()
        for bm_p in parts:
            bmesh.ops.recalc_face_normals(bm_p, faces=bm_p.faces)
            me_tmp = bpy.data.meshes.new("_tmp_skid")
            bm_p.to_mesh(me_tmp)
            bm_p.free()
            bm_all.from_mesh(me_tmp)
            bpy.data.meshes.remove(me_tmp)
        o = create_mesh_object(name, bm_all, mats["graphite"])
        add_bevel_and_weighted_normal(o, width=0.015, segments=1)
        return o

    objs.append(make_skid_assembly("Skid_Front", 0.0, 4.55, 1.62, skid_len=2.35, skid_w=0.68))
    skid_r = make_skid_assembly("Skid_Rear_R", 2.45, -3.55, 1.48, skid_len=2.55, skid_w=0.64)
    skid_l = mirror_object_x(skid_r, "Skid_Rear_L")
    objs.extend([skid_r, skid_l])

    return objs


def create_required_empties():
    empties = []
    specs = [
        ("Thruster_L", (-2.15, -9.00, 2.84), (0.0, 0.0, 0.0), 0.6),
        ("Thruster_R", (2.15, -9.00, 2.84), (0.0, 0.0, 0.0), 0.6),
        ("Wingtip_L", (-8.00, -6.15, 2.30), (0.0, 0.0, 0.0), 0.5),
        ("Wingtip_R", (8.00, -6.15, 2.30), (0.0, 0.0, 0.0), 0.5),
    ]
    for name, loc, rot, disp_size in specs:
        e = bpy.data.objects.new(name, None)
        e.empty_display_type = "ARROWS"
        e.empty_display_size = disp_size
        e.location = Vector(loc)
        e.rotation_euler = Euler(rot, "XYZ")
        bpy.context.scene.collection.objects.link(e)
        empties.append(e)
    return empties


def apply_modifiers_and_join_hull(hull_objs):
    all_meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    for o in all_meshes:
        bpy.ops.object.select_all(action="DESELECT")
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        for mod in list(o.modifiers):
            try:
                bpy.ops.object.modifier_apply(modifier=mod.name)
            except Exception as exc:
                print(f"[warn] modifier_apply {o.name}.{mod.name}: {exc}")

    bpy.ops.object.select_all(action="DESELECT")
    valid_hull = [o for o in hull_objs if o.name in bpy.data.objects]
    for o in valid_hull:
        o.select_set(True)
    bpy.context.view_layer.objects.active = valid_hull[0]
    bpy.ops.object.join()
    hull = bpy.context.view_layer.objects.active
    hull.name = "Dropship_Hull"
    hull.data.name = "Dropship_Hull_Mesh"
    return hull


def generate_clean_uvs():
    for o in bpy.data.objects:
        if o.type != "MESH":
            continue
        bpy.ops.object.select_all(action="DESELECT")
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        if not o.data.uv_layers:
            o.data.uv_layers.new(name="UVMap")
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.smart_project(
            angle_limit=math.radians(66.0),
            island_margin=0.015,
            area_weight=0.0,
            correct_aspect=True,
            scale_to_bounds=False,
        )
        bpy.ops.object.mode_set(mode="OBJECT")


def export_glb(filepath):
    os.makedirs(os.path.dirname(filepath), exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=filepath,
        export_format="GLB",
        export_yup=True,
        export_apply=True,
        export_normals=True,
        export_texcoords=True,
        export_materials="EXPORT",
        export_extras=False,
        export_cameras=False,
        export_lights=False,
    )


def render_studio_preview(preview_path):
    os.makedirs(TMP_DIR, exist_ok=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 40
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 4
    scene.cycles.diffuse_bounces = 2
    scene.cycles.glossy_bounces = 2
    scene.render.resolution_x = 960
    scene.render.resolution_y = 540
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"

    world = bpy.data.worlds.new("StudioWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.07, 0.09, 0.12, 1.0)
        bg.inputs["Strength"].default_value = 0.70

    studio_objs = []

    def add_area_light(name, loc, target, energy, size, color):
        ld = bpy.data.lights.new(name=name, type="AREA")
        ld.energy = energy
        ld.size = size
        ld.color = color
        lo = bpy.data.objects.new(name, ld)
        scene.collection.objects.link(lo)
        lo.location = Vector(loc)
        direction = Vector(target) - lo.location
        lo.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
        studio_objs.append(lo)
        return lo

    # Balanced studio lighting so steel-blue & orange stripes look rich and never washed out
    add_area_light("KeyLight", (15.0, 14.0, 15.0), (0.0, 0.0, 2.2), 14500.0, 9.0, (1.0, 0.96, 0.91))
    add_area_light("FillLight", (-16.0, 10.0, 9.0), (0.0, 0.0, 2.0), 6500.0, 11.0, (0.76, 0.88, 1.0))
    add_area_light("RimLight", (0.0, -19.0, 10.0), (0.0, -1.0, 2.5), 11000.0, 9.0, (0.85, 0.95, 1.0))
    add_area_light("UnderFill", (0.0, -6.0, -6.0), (0.0, -2.0, 1.8), 4500.0, 8.0, (0.70, 0.92, 1.0))

    bm_floor = make_box_bm(90.0, 90.0, 0.1, center=(0.0, 0.0, -0.06))
    floor_mat = make_pbr_material("Mat_Studio_Floor", "#1D242D", roughness=0.72, metallic=0.05)
    floor_obj = create_mesh_object("Studio_Floor", bm_floor, floor_mat)
    studio_objs.append(floor_obj)

    cam_data = bpy.data.cameras.new("StudioCam")
    cam_obj = bpy.data.objects.new("StudioCam", cam_data)
    scene.collection.objects.link(cam_obj)
    scene.camera = cam_obj
    studio_objs.append(cam_obj)

    ramp_obj = bpy.data.objects.get("DropRamp")

    shots = [
        # (filename, cam_loc, target, lens, ramp_open_deg, show_floor)
        ("shot_hero.png", (18.0, 16.5, 11.2), (0.0, -0.4, 2.2), 40.0, 18.0, True),
        ("shot_top.png", (0.0, 0.0, 41.0), (0.0, 0.0, 2.5), 40.0, 0.0, True),
        ("shot_rear_bay.png", (-13.5, -16.2, 3.0), (0.0, -1.8, 2.2), 38.0, 28.0, False),
        ("shot_side.png", (28.5, 0.0, 3.0), (0.0, 0.0, 2.3), 45.0, 18.0, True),
    ]

    rendered_paths = []
    for fname, loc, target, lens, ramp_deg, show_floor in shots:
        floor_obj.hide_render = not show_floor
        if ramp_obj:
            ramp_obj.rotation_euler = (math.radians(ramp_deg), 0.0, 0.0)
        cam_data.lens = lens
        cam_obj.location = Vector(loc)
        direction = Vector(target) - cam_obj.location
        cam_obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
        out_p = os.path.join(TMP_DIR, fname)
        scene.render.filepath = out_p
        bpy.ops.render.render(write_still=True)
        rendered_paths.append(out_p)

    if ramp_obj:
        ramp_obj.rotation_euler = (0.0, 0.0, 0.0)
    for o in studio_objs:
        bpy.data.objects.remove(o, do_unlink=True)

    w, h = 960, 540
    W, H = w * 2, h * 2
    comp = bpy.data.images.new("PreviewGrid", width=W, height=H, alpha=False)
    placements = [
        (rendered_paths[0], 0, h),
        (rendered_paths[1], w, h),
        (rendered_paths[2], 0, 0),
        (rendered_paths[3], w, 0),
    ]
    canvas = np.zeros((H, W, 4), dtype=np.float32)
    canvas[:, :, 3] = 1.0
    for path, ox, oy in placements:
        im = bpy.data.images.load(path)
        px = np.array(im.pixels[:], dtype=np.float32).reshape((h, w, 4))
        canvas[oy:oy + h, ox:ox + w, :] = px
        bpy.data.images.remove(im)

    canvas[h - 1:h + 1, :, :3] = 0.16
    canvas[:, w - 1:w + 1, :3] = 0.16

    comp.pixels.foreach_set(canvas.ravel())
    comp.filepath_raw = preview_path
    comp.file_format = "PNG"
    comp.save()
    bpy.data.images.remove(comp)
    print(f"[OK] Saved studio preview: {preview_path}")


def main():
    clear_scene()
    mats = create_materials()

    hull_objs = []
    hull_objs.extend(build_fuselage_and_nose(mats))
    hull_objs.extend(build_cockpit(mats))
    hull_objs.extend(build_wings(mats))
    hull_objs.extend(build_nacelles_and_thrusters(mats))
    hull_objs.extend(build_tail_fins(mats))
    hull_objs.extend(build_landing_skids(mats))

    bay_obj = build_bay_interior(mats)
    ramp_obj = build_drop_ramp(mats)
    empties = create_required_empties()

    hull = apply_modifiers_and_join_hull(hull_objs)
    generate_clean_uvs()

    os.makedirs(os.path.dirname(BLEND_OUT), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=BLEND_OUT)
    print(f"[OK] Saved .blend: {BLEND_OUT}")

    export_glb(GLB_OUT)
    print(f"[OK] Exported .glb: {GLB_OUT} ({os.path.getsize(GLB_OUT) / 1024.0:.1f} KB)")

    render_studio_preview(PREVIEW_OUT)

    total_verts = sum(len(o.data.vertices) for o in bpy.data.objects if o.type == "MESH")
    total_tris = sum(sum(max(1, len(p.vertices) - 2) for p in o.data.polygons)
                     for o in bpy.data.objects if o.type == "MESH")
    print(f"[STATS] Meshes={len([o for o in bpy.data.objects if o.type == 'MESH'])}, "
          f"Verts={total_verts}, Tris={total_tris}")


if __name__ == "__main__":
    main()
