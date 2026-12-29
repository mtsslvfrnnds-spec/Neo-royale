#!/usr/bin/env python3
"""
Neo Royale — Ilha Verde v2 (1600x1600 m) Painterly Stylized Battle Royale Map
Aligned with @fernandodevx *Fire on Water* (Genshin Impact / BOTW / vibrant Fortnite stylized):
- Smooth 256x256 organic terrain + 2048x2048 continuous painterly splatmap PNG (mobile-ready, ZERO sawtooth)
- Bright clear cyan/turquoise water with soft white shore foam along Lago Azul, rivers, and Praia
- Fluffy multi-sphere anime-fantasy trees (lush green + pink blossom accents + tiered NE pines)
- Dense colorful 3D wildflower beds (purple, pink, teal-blue, golden) & stylized grass tufts
- 52 Quaternius CC0 3D models instanced across all 12 official POIs + smooth custom hero landmarks
"""

import bpy
import bmesh
import math
import os
import json
import random
import numpy as np
from mathutils import Vector, Matrix, Euler

ROOT = "/workspace/neo-royale-godot"
MODELS_DIR = os.path.join(ROOT, "assets/models_cc0")
OUT_GLB = os.path.join(ROOT, "assets/maps/ilha_verde_1600m.glb")
OUT_TEX = os.path.join(ROOT, "assets/maps/ilha_verde_terrain_2k.png")
OUT_BLEND = os.path.join(ROOT, "design/ilha_verde_1600m.blend")
PREVIEWS_DIR = os.path.join(ROOT, "previews")
SPAWNS_JSON = "/tmp/ilha_verde_spawns.json"

os.makedirs(os.path.dirname(OUT_GLB), exist_ok=True)
os.makedirs(os.path.dirname(OUT_BLEND), exist_ok=True)
os.makedirs(PREVIEWS_DIR, exist_ok=True)

HALF = 800.0  # 1600x1600 m world: X, Z in [-800, +800]

# ============================================================================
# 1. DETERMINISTIC VECTORIZED TERRAIN & SDF FUNCTIONS
# ============================================================================

def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0 + 1e-9), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)

def _hash2(ix, iz, seed=0):
    n = ix * 374761393 + iz * 668265263 + seed * 1442695041
    n = (n ^ (n >> 13)) * 1274126177
    n = n ^ (n >> 16)
    return (n & 0x7FFFFFFF) / 2147483647.0

def value_noise_2d(x, z, freq, seed=0):
    xf = x * freq
    zf = z * freq
    ix = np.floor(xf).astype(np.int64)
    iz = np.floor(zf).astype(np.int64)
    fx = xf - ix
    fz = zf - iz
    ux = fx * fx * (3.0 - 2.0 * fx)
    uz = fz * fz * (3.0 - 2.0 * fz)
    a = _hash2(ix, iz, seed)
    b = _hash2(ix + 1, iz, seed)
    c = _hash2(ix, iz + 1, seed)
    d = _hash2(ix + 1, iz + 1, seed)
    return (a * (1.0 - ux) + b * ux) * (1.0 - uz) + (c * (1.0 - ux) + d * ux) * uz

def fbm2d(x, z, base_freq=0.0025, octaves=4, seed=11):
    val = np.zeros_like(x, dtype=np.float64)
    amp = 0.5
    freq = base_freq
    norm = 0.0
    for o in range(octaves):
        val += amp * value_noise_2d(x, z, freq, seed + o * 37)
        norm += amp
        amp *= 0.5
        freq *= 2.03
    return val / norm

def seg_dist(x, z, x0, z0, x1, z1):
    dx = x1 - x0
    dz = z1 - z0
    l2 = dx * dx + dz * dz + 1e-9
    t = np.clip(((x - x0) * dx + (z - z0) * dz) / l2, 0.0, 1.0)
    px = x0 + t * dx
    pz = z0 + t * dz
    return np.hypot(x - px, z - pz)

def polyline_dist(x, z, pts):
    d = np.full_like(x, 1e9, dtype=np.float64)
    for i in range(len(pts) - 1):
        d = np.minimum(d, seg_dist(x, z, pts[i][0], pts[i][1], pts[i + 1][0], pts[i + 1][1]))
    return d

# Organic S-curved river centerlines matching mapa-ilha-verde-oficial.webp
RIVER_NW = [(-82, -78), (-135, -135), (-195, -172), (-268, -225), (-355, -242), (-450, -278), (-575, -295)]
RIVER_NE = [(22, -108), (58, -168), (74, -222), (105, -285), (92, -355), (120, -445), (112, -550)]
RIVER_SW = [(-74, 48), (-105, 118), (-148, 185), (-178, 258), (-248, 335), (-318, 415), (-430, 525)]

# Smooth curved dirt roads connecting all 12 POIs
ROADS = [
    [(-175, -165), (-95, -212), (0, -218), (68, -208), (152, -162), (198, -58),
     (188, 52), (132, 165), (22, 215), (-108, 210), (-148, 192), (-198, 105),
     (-208, -20), (-195, -115), (-175, -165)],
    [(-175, -165), (-278, -142), (-375, -120), (-475, -195), (-545, -275)],
    [(-375, -120), (-368, 22), (-342, 148), (-405, 255), (-460, 310)],
    [(-95, -212), (-108, -295), (-105, -365)],
    [(68, -208), (145, -305), (195, -395)],
    [(195, -395), (340, -355), (475, -305)],
    [(198, -58), (315, -110), (430, -180), (475, -305)],
    [(188, 52), (305, 72), (410, 170), (485, 220)],
    [(315, -110), (390, 42), (410, 170)],
    [(-148, 192), (-165, 340), (-185, 485)],
    [(22, 215), (95, 255), (255, 235), (410, 170)],
    [(-148, 192), (-40, 340), (55, 470), (140, 560)],
]

# Wildflower meadow zones (gx, gz, radius, color_id: 0=purple, 1=pink, 2=gold, 3=teal)
FLOWER_ZONES = [
    (65, 220, 46, 0),    # Campo Aberto purple meadow
    (145, 285, 42, 2),   # Campo Aberto golden wildflowers
    (15, 315, 38, 1),    # Campo Aberto pink blooms
    (-45, 130, 34, 3),   # Lago Azul south shore teal-blue flowers
    (140, -10, 36, 0),   # Lago Azul east bank purple blooms
    (-245, -35, 35, 1),  # Vila-Lago meadow pink blooms
    (-255, 185, 38, 3),  # Floresta clearing teal-blue flowers
    (245, 155, 36, 2),   # Fazenda west approach golden flowers
    (-115, 425, 34, 0),  # Avião north meadow purple
]

def evaluate_terrain(gx, gz):
    gx = np.asarray(gx, dtype=np.float64)
    gz = np.asarray(gz, dtype=np.float64)

    ang = np.arctan2(gz, gx)
    rad = np.hypot(gx, gz)

    n_coast = fbm2d(gx, gz, base_freq=0.0022, octaves=4, seed=7) - 0.5
    base_r = (
        600.0
        + 55.0 * np.cos(2.0 * ang + 0.35)
        + 48.0 * np.sin(3.0 * ang - 0.55)
        + 36.0 * np.cos(5.0 * ang + 0.90)
        + 26.0 * np.sin(4.0 * ang + 1.40)
        + 130.0 * n_coast
    )
    lobe_aviao = 92.0 * np.exp(-((gx + 190.0) ** 2 + (gz - 540.0) ** 2) / (215.0 ** 2))
    lobe_fazenda = 82.0 * np.exp(-((gx - 500.0) ** 2 + (gz - 220.0) ** 2) / (235.0 ** 2))
    lobe_torre = 72.0 * np.exp(-((gx - 530.0) ** 2 + (gz + 310.0) ** 2) / (195.0 ** 2))
    lobe_mina = 62.0 * np.exp(-((gx - 180.0) ** 2 + (gz + 510.0) ** 2) / (215.0 ** 2))
    cove_praia = -85.0 * np.exp(-((gx + 520.0) ** 2 + (gz - 380.0) ** 2) / (165.0 ** 2))
    cove_porto = -72.0 * np.exp(-((gx + 610.0) ** 2 + (gz + 310.0) ** 2) / (155.0 ** 2))

    coast_r = base_r + lobe_aviao + lobe_fazenda + lobe_torre + lobe_mina + cove_praia + cove_porto
    coast_dist = coast_r - rad

    # Organic Lago Azul + east pond + central island
    n_lake = (fbm2d(gx, gz, base_freq=0.008, octaves=3, seed=29) - 0.5) * 34.0
    d_l1 = np.hypot((gx + 25.0) * 0.92, (gz + 35.0) * 1.05) - 106.0 + n_lake
    d_l2 = np.hypot((gx - 42.0) * 1.05, (gz + 68.0) * 1.10) - 66.0 + n_lake * 0.6
    d_l3 = np.hypot((gx + 62.0) * 1.00, (gz - 12.0) * 1.05) - 64.0 + n_lake * 0.6
    lake_sdf = np.minimum(np.minimum(d_l1, d_l2), d_l3)
    d_pond = np.hypot((gx - 120.0) * 0.85, (gz - 28.0) * 1.35) - 40.0 + n_lake * 0.4
    lake_sdf = np.minimum(lake_sdf, d_pond)

    d_center_isl = np.hypot((gx + 22.0) * 0.95, (gz + 16.0) * 1.12) - 34.0 + n_lake * 0.25
    center_isl_mask = smoothstep(10.0, -8.0, d_center_isl)

    # Organic S-curved rivers
    d_rnw = polyline_dist(gx, gz, RIVER_NW)
    d_rne = polyline_dist(gx, gz, RIVER_NE)
    d_rsw = polyline_dist(gx, gz, RIVER_SW)
    r_wobble = (fbm2d(gx, gz, base_freq=0.011, octaves=3, seed=41) - 0.5) * 11.0
    d_riv = np.minimum(np.minimum(d_rnw, d_rne), d_rsw) + r_wobble
    river_sdf = d_riv - 16.0

    inland_water_sdf = np.minimum(lake_sdf, river_sdf)
    inland_water_mask = smoothstep(14.0, -10.0, inland_water_sdf) * (1.0 - center_isl_mask)

    # Rolling hills + NE mountains
    hills = (
        9.5
        + 12.5 * fbm2d(gx, gz, base_freq=0.0018, octaves=4, seed=101)
        + 4.5 * fbm2d(gx, gz, base_freq=0.0055, octaves=3, seed=202)
    )
    d_mina_ridge = np.hypot((gx - 225.0) * 0.72, (gz + 460.0) * 1.15)
    mina_mtn = 36.0 * smoothstep(235.0, 48.0, d_mina_ridge) * (0.65 + 0.55 * fbm2d(gx, gz, 0.006, 3, 303))
    d_mina_yard = np.hypot(gx - 195.0, gz + 395.0)
    mina_bowl = smoothstep(88.0, 28.0, d_mina_yard)

    d_torre_hill = np.hypot(gx - 475.0, gz + 305.0)
    torre_hill = 14.5 * smoothstep(160.0, 35.0, d_torre_hill)

    d_floresta_hill = np.hypot(gx + 345.0, gz - 130.0)
    floresta_hill = 7.5 * smoothstep(210.0, 45.0, d_floresta_hill)

    land_h = hills + mina_mtn + torre_hill + floresta_hill
    land_h = land_h * (1.0 - 0.65 * mina_bowl) + 21.5 * (0.65 * mina_bowl)

    poi_pads = [
        (-545.0, -275.0, 82.0, 5.5),
        (-375.0, -120.0, 115.0, 12.0),
        (-105.0, -365.0, 95.0, 13.5),
        (475.0, -305.0, 62.0, 24.5),
        (315.0, -110.0, 98.0, 15.0),
        (-460.0, 310.0, 75.0, 2.8),
        (-185.0, 485.0, 88.0, 11.5),
        (410.0, 170.0, 125.0, 12.5),
    ]
    for px, pz, pr, ph in poi_pads:
        dp = np.hypot(gx - px, gz - pz)
        w = smoothstep(pr * 1.45, pr * 0.55, dp)
        land_h = land_h * (1.0 - 0.72 * w) + ph * (0.72 * w)

    island_mask = smoothstep(-28.0, 42.0, coast_dist)
    ocean_depth = -6.5 + 2.5 * smoothstep(-160.0, 0.0, coast_dist)
    h = ocean_depth * (1.0 - island_mask) + land_h * island_mask

    d_praia = np.hypot((gx + 475.0) * 0.9, (gz - 335.0) * 1.0)
    praia_slope = smoothstep(140.0, 30.0, d_praia) * island_mask
    h = h * (1.0 - 0.45 * praia_slope) + (h * 0.42 + 0.8) * (0.45 * praia_slope)

    lake_depth = -4.2 * smoothstep(16.0, -16.0, lake_sdf) * (1.0 - center_isl_mask)
    river_depth = -2.6 * smoothstep(14.0, -8.0, river_sdf) * island_mask
    carve = np.minimum(lake_depth, river_depth)
    water_blend = np.maximum(
        smoothstep(22.0, -8.0, lake_sdf) * (1.0 - center_isl_mask),
        smoothstep(18.0, -6.0, river_sdf) * island_mask,
    )
    h = h * (1.0 - water_blend) + carve * water_blend
    h = h * (1.0 - center_isl_mask) + (4.8 + 1.5 * fbm2d(gx, gz, 0.02, 2, 77)) * center_isl_mask

    # Masks
    road_dist = np.full_like(gx, 1e9, dtype=np.float64)
    for rpts in ROADS:
        road_dist = np.minimum(road_dist, polyline_dist(gx, gz, rpts))
    road_wob = (fbm2d(gx, gz, 0.015, 2, 55) - 0.5) * 3.2
    road_mask = smoothstep(9.5, 4.2, road_dist + road_wob) * smoothstep(0.6, 2.2, h)

    beach_coast = smoothstep(4.2, 0.2, h) * smoothstep(-2.2, 0.2, h)
    beach_praia = smoothstep(130.0, 35.0, d_praia) * smoothstep(6.5, 0.5, h) * smoothstep(-1.5, 0.0, h)
    beach_mask = np.clip(np.maximum(beach_coast, beach_praia), 0.0, 1.0)

    # Subtle white shore foam right along the water edge (h in [-0.45..+0.45])
    foam_noise = fbm2d(gx, gz, 0.045, 2, 888)
    foam_mask = np.exp(-((h - 0.02) / 0.36) ** 2) * smoothstep(0.32, 0.72, foam_noise)

    mtn_mina = smoothstep(185.0, 70.0, np.hypot((gx - 215.0) * 0.72, (gz + 425.0) * 1.05))
    mtn_torre = smoothstep(105.0, 38.0, d_torre_hill) * 0.72
    mtn_ruins = smoothstep(95.0, 42.0, np.hypot(gx - 315.0, gz + 110.0)) * 0.35
    mountain_mask = np.clip(np.maximum(np.maximum(mtn_mina, mtn_torre), mtn_ruins), 0.0, 1.0) * smoothstep(1.5, 5.0, h)

    forest_mask = smoothstep(215.0, 85.0, d_floresta_hill) * smoothstep(2.0, 5.5, h)

    f1 = (smoothstep(275.0, 285.0, gx) * smoothstep(392.0, 382.0, gx) *
          smoothstep(108.0, 118.0, gz) * smoothstep(232.0, 222.0, gz))
    f2 = (smoothstep(425.0, 435.0, gx) * smoothstep(552.0, 542.0, gx) *
          smoothstep(218.0, 228.0, gz) * smoothstep(322.0, 312.0, gz))
    crop_mask = np.clip(np.maximum(f1, f2), 0.0, 1.0) * (1.0 - road_mask)

    d_scorch = seg_dist(gx, gz, -235.0, 440.0, -145.0, 520.0)
    scorch_mask = smoothstep(16.0, 5.0, d_scorch) * smoothstep(2.0, 5.0, h) * 0.65

    return {
        "h": h, "island": island_mask, "inland_water": inland_water_mask,
        "beach": beach_mask, "foam": foam_mask, "road": road_mask,
        "mountain": mountain_mask, "forest": forest_mask, "crop": crop_mask, "scorch": scorch_mask,
    }

def sample_h(gx, gz):
    return float(evaluate_terrain(np.array([gx], dtype=np.float64), np.array([gz], dtype=np.float64))["h"][0])

def to_bl(gx, gy, gz):
    return (float(gx), float(-gz), float(gy))


# ============================================================================
# 2. GENERATE 2048x2048 PAINTERLY SPLATMAP TERRAIN TEXTURE (MOBILE-OPTIMIZED)
# ============================================================================

def generate_terrain_texture_2k(out_path):
    print("[1/6] Generating 2048x2048 painterly terrain texture (Genshin/BOTW palette)...")
    N = 2048
    img_arr = np.zeros((N, N, 3), dtype=np.uint8)
    xs = np.linspace(-HALF, HALF, N, dtype=np.float64)

    flower_palette = [
        np.array([0.48, 0.24, 0.68]),  # purple/lavender
        np.array([0.86, 0.42, 0.62]),  # sakura pink
        np.array([0.94, 0.78, 0.20]),  # golden meadow
        np.array([0.16, 0.56, 0.68]),  # teal-blue blooms
    ]

    for strip in range(4):
        r0 = strip * 512
        r1 = r0 + 512
        zs = np.linspace(-HALF + (r0 / (N - 1)) * (2.0 * HALF),
                         -HALF + ((r1 - 1) / (N - 1)) * (2.0 * HALF),
                         512, dtype=np.float64)
        gx, gz = np.meshgrid(xs, zs)
        t = evaluate_terrain(gx, gz)
        h = t["h"]

        n_med = fbm2d(gx, gz, base_freq=0.012, octaves=3, seed=501)
        n_fine = fbm2d(gx, gz, base_freq=0.048, octaves=2, seed=607)

        # Rich painterly Genshin/BOTW lush grass (saturated emerald -> warm sunny meadow green)
        grass_lo = np.array([0.14, 0.44, 0.14])
        grass_hi = np.array([0.36, 0.68, 0.18])
        g_mix = np.clip(0.30 + 0.58 * n_med + 0.20 * (n_fine - 0.5) + 0.010 * h, 0.0, 1.0)[..., None]
        col = grass_lo * (1.0 - g_mix) + grass_hi * g_mix

        # Forest deep mossy floor
        forest_col = np.array([0.10, 0.34, 0.13]) * (0.86 + 0.28 * n_fine[..., None])
        fm = t["forest"][..., None]
        col = col * (1.0 - 0.80 * fm) + forest_col * (0.80 * fm)

        # Vibrant painterly wildflower meadow undertones
        for fx, fz, fr, cid in FLOWER_ZONES:
            df = np.hypot(gx - fx, gz - fz)
            fw = smoothstep(fr, fr * 0.25, df) * smoothstep(0.35, 0.72, n_fine) * smoothstep(1.5, 4.0, h)
            fw = (fw * (1.0 - t["road"]))[..., None]
            col = col * (1.0 - 0.62 * fw) + flower_palette[cid] * (0.62 * fw)

        # Golden striped crop fields
        stripe = 0.5 + 0.5 * np.sin((gx + gz * 0.25) * 0.85)
        crop_col = np.array([0.78, 0.64, 0.18]) * stripe[..., None] + np.array([0.52, 0.42, 0.14]) * (1.0 - stripe[..., None])
        cm = t["crop"][..., None]
        col = col * (1.0 - cm) + crop_col * cm

        # Warm-grey moss-topped mountain stone
        rock_col = (np.array([0.36, 0.38, 0.38]) * (1.0 - n_med[..., None]) +
                    np.array([0.54, 0.53, 0.49]) * n_med[..., None]) * (0.88 + 0.24 * n_fine[..., None])
        mm = t["mountain"][..., None]
        col = col * (1.0 - mm) + rock_col * mm

        # Hand-painted warm sunlit dirt pathways
        road_col = np.array([0.72, 0.58, 0.36]) * (0.90 + 0.20 * n_fine[..., None])
        rm = t["road"][..., None]
        col = col * (1.0 - 0.88 * rm) + road_col * (0.88 * rm)

        # Scorched crash trail
        scorch_col = np.array([0.20, 0.18, 0.15]) * (0.85 + 0.30 * n_fine[..., None])
        sm = t["scorch"][..., None]
        col = col * (1.0 - 0.78 * sm) + scorch_col * (0.78 * sm)

        # Golden coastal sand
        sand_col = np.array([0.88, 0.78, 0.48]) * (0.92 + 0.16 * n_fine[..., None])
        bm = t["beach"][..., None]
        col = col * (1.0 - bm) + sand_col * bm

        # Bright cyan/turquoise shallow water -> rich sapphire deep ocean
        shallow_col = np.array([0.10, 0.68, 0.76])
        deep_col = np.array([0.04, 0.24, 0.54])
        uw = smoothstep(0.25, -1.0, h)[..., None]
        depth_t = smoothstep(-0.4, -5.2, h)[..., None]
        sea_col = shallow_col * (1.0 - depth_t) + deep_col * depth_t
        col = col * (1.0 - uw) + sea_col * uw

        # Soft white shore foam along water banks
        fom = t["foam"][..., None]
        col = col * (1.0 - 0.72 * fom) + np.array([0.94, 0.98, 1.0]) * (0.72 * fom)

        img_arr[r0:r1] = np.clip(col * 255.0, 0, 255).astype(np.uint8)

    rgba = np.ones((N, N, 4), dtype=np.float32)
    rgba[:, :, :3] = img_arr[::-1].astype(np.float32) / 255.0
    bimg = bpy.data.images.new("Terrain2K_Temp", width=N, height=N, alpha=False)
    bimg.pixels.foreach_set(rgba.ravel())
    bimg.filepath_raw = out_path
    bimg.file_format = 'PNG'
    bimg.save()
    bpy.data.images.remove(bimg)
    print(f"  Saved 2K painterly terrain texture: {out_path} ({os.path.getsize(out_path)/1024/1024:.2f} MB)")


# ============================================================================
# 3. BLENDER SCENE SETUP — PAINTERLY ANIME-FANTASY LIGHTING (EXPOSURE CALIBRATED!)
# ============================================================================

def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.cycles.device = 'CPU'
    scene.cycles.samples = 40
    scene.cycles.use_denoising = True
    scene.render.resolution_x = 1440
    scene.render.resolution_y = 810
    scene.render.image_settings.file_format = 'PNG'
    scene.view_settings.view_transform = 'AgX'
    scene.view_settings.look = 'AgX - Punchy'
    scene.view_settings.exposure = -0.12

    # Vibrant anime-fantasy sky: bright azure zenith + soft sky-blue mist horizon + fluffy clouds!
    world = bpy.data.worlds.new("IlhaVerdeSky")
    scene.world = world
    world.use_nodes = True
    nt = world.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputWorld")
    bg = nt.nodes.new("ShaderNodeBackground")
    bg.inputs["Strength"].default_value = 0.85

    tex_coord = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.0
    ramp.color_ramp.elements[0].color = (0.58, 0.82, 0.98, 1.0)  # soft blue-mist horizon
    ramp.color_ramp.elements[1].position = 0.42
    ramp.color_ramp.elements[1].color = (0.14, 0.46, 0.88, 1.0)  # vibrant anime sky blue

    # Fluffy painted clouds in upper sky
    noise = nt.nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 3.2
    noise.inputs["Detail"].default_value = 5.0
    noise.inputs["Roughness"].default_value = 0.55
    cloud_ramp = nt.nodes.new("ShaderNodeValToRGB")
    cloud_ramp.color_ramp.elements[0].position = 0.52
    cloud_ramp.color_ramp.elements[0].color = (0.0, 0.0, 0.0, 1.0)
    cloud_ramp.color_ramp.elements[1].position = 0.72
    cloud_ramp.color_ramp.elements[1].color = (0.75, 0.75, 0.75, 1.0)

    mix_sky = nt.nodes.new("ShaderNodeMix")
    mix_sky.data_type = 'RGBA'
    mix_sky.inputs["B"].default_value = (0.98, 0.99, 1.0, 1.0)

    nt.links.new(tex_coord.outputs["Generated"], sep.inputs["Vector"])
    nt.links.new(sep.outputs["Z"], ramp.inputs["Fac"])
    nt.links.new(tex_coord.outputs["Generated"], noise.inputs["Vector"])
    nt.links.new(noise.outputs["Fac"], cloud_ramp.inputs["Fac"])
    nt.links.new(cloud_ramp.outputs["Color"], mix_sky.inputs["Factor"])
    nt.links.new(ramp.outputs["Color"], mix_sky.inputs["A"])
    nt.links.new(mix_sky.outputs["Result"], bg.inputs["Color"])
    nt.links.new(bg.outputs["Background"], out.inputs["Surface"])

    # Warm golden sunlight casting soft tinted shadows
    sun_data = bpy.data.lights.new("Sun_Main", type='SUN')
    sun_data.energy = 3.15
    sun_data.color = (1.0, 0.95, 0.84)
    sun_data.angle = math.radians(2.2)
    sun_obj = bpy.data.objects.new("Sun_Main", sun_data)
    scene.collection.objects.link(sun_obj)
    sun_obj.rotation_euler = Euler((math.radians(44), math.radians(16), math.radians(-38)), 'XYZ')

MATS = {}

def get_mat(name, color, roughness=0.72, metallic=0.0, alpha=1.0, emission=None):
    if name in MATS:
        return MATS[name]
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if alpha < 1.0:
        bsdf.inputs["Alpha"].default_value = alpha
        mat.blend_method = 'BLEND'
    if emission:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        bsdf.inputs["Emission Strength"].default_value = 1.6
    MATS[name] = mat
    return mat

def get_or_make_col(name):
    if name in bpy.data.collections:
        return bpy.data.collections[name]
    c = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(c)
    return c

def link_obj(obj, col_name):
    col = get_or_make_col(col_name)
    for c in list(obj.users_collection):
        c.objects.unlink(obj)
    col.objects.link(obj)
    return obj

def set_smooth(obj):
    if obj.type == 'MESH' and obj.data:
        obj.data.polygons.foreach_set("use_smooth", [True] * len(obj.data.polygons))
        obj.data.update()

def add_box(name, loc, size, rot=(0, 0, 0), mat=None, col="Props", smooth=False):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=size, verts=bm.verts)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    obj.location = loc
    obj.rotation_euler = rot
    if mat:
        obj.data.materials.append(mat)
    if smooth:
        set_smooth(obj)
    return link_obj(obj, col)

def add_cyl(name, loc, radius, depth, segs=24, rot=(0, 0, 0), mat=None, col="Props", smooth=True):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs, radius1=radius, radius2=radius, depth=depth)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    obj.location = loc
    obj.rotation_euler = rot
    if mat:
        obj.data.materials.append(mat)
    if smooth:
        set_smooth(obj)
    return link_obj(obj, col)


# ============================================================================
# 4. BUILD SMOOTH 256x256 TERRAIN + CRYSTAL TURQUOISE WATER
# ============================================================================

def build_terrain_and_water():
    print("[2/6] Building 256x256 smooth sculpted terrain + clear turquoise water...")
    RES = 256
    xs = np.linspace(-HALF, HALF, RES + 1, dtype=np.float64)
    zs = np.linspace(-HALF, HALF, RES + 1, dtype=np.float64)
    gx, gz = np.meshgrid(xs, zs)
    hs = evaluate_terrain(gx, gz)["h"]

    me = bpy.data.meshes.new("Terrain_IlhaVerde_Mesh")
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")

    verts = [[bm.verts.new((float(xs[ix]), float(-zs[iz]), float(hs[iz, ix]))) for ix in range(RES + 1)] for iz in range(RES + 1)]
    bm.verts.ensure_lookup_table()
    for iz in range(RES):
        for ix in range(RES):
            f = bm.faces.new((verts[iz][ix], verts[iz + 1][ix], verts[iz + 1][ix + 1], verts[iz][ix + 1]))
            f.smooth = True
            u0, u1 = ix / RES, (ix + 1) / RES
            v0, v1 = 1.0 - iz / RES, 1.0 - (iz + 1) / RES
            for loop, uv in zip(f.loops, [(u0, v0), (u0, v1), (u1, v1), (u1, v0)]):
                loop[uv_layer].uv = uv
    bm.to_mesh(me)
    bm.free()

    mat = bpy.data.materials.new("Mat_Terrain_2K")
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Roughness"].default_value = 0.88
    bsdf.inputs["Specular IOR Level"].default_value = 0.14
    tex = nt.nodes.new("ShaderNodeTexImage")
    img = bpy.data.images.load(OUT_TEX)
    img.pack()
    tex.image = img
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    me.materials.append(mat)

    terr_obj = bpy.data.objects.new("Terrain_IlhaVerde-col", me)
    link_obj(terr_obj, "01_Terrain")

    # Bright clear cyan/turquoise water plane (2800x2800m)
    wbm = bmesh.new()
    bmesh.ops.create_grid(wbm, x_segments=64, y_segments=64, size=3200.0)
    wme = bpy.data.meshes.new("Water_Ocean_Lago_Mesh")
    wbm.to_mesh(wme)
    wbm.free()
    wmat = get_mat("Mat_Water_Stylized", (0.04, 0.54, 0.78), roughness=0.12, metallic=0.04, alpha=0.68)
    wme.materials.append(wmat)
    wobj = bpy.data.objects.new("Water_Ocean_Lago", wme)
    wobj.location = (0.0, 0.0, 0.0)
    set_smooth(wobj)
    link_obj(wobj, "01_Terrain")
    return terr_obj


# ============================================================================
# 5. FLUFFY ANIME-FANTASY TREE & WILDFLOWER TEMPLATES (INSTANCED!)
# ============================================================================

FLUFFY_TEMPLATES = {}

def build_fluffy_templates():
    """Create shared reusable smooth fluffy tree canopies, tiered pines, wildflower beds & grass tufts."""
    m_bark = get_mat("Mat_Fluffy_Bark", (0.36, 0.24, 0.15), roughness=0.84)
    m_leaf_a = get_mat("Mat_Fluffy_LeafA", (0.18, 0.58, 0.20), roughness=0.70)
    m_leaf_b = get_mat("Mat_Fluffy_LeafB", (0.28, 0.68, 0.22), roughness=0.68)
    m_blossom = get_mat("Mat_Fluffy_Blossom", (0.88, 0.44, 0.62), roughness=0.65)
    m_pine = get_mat("Mat_Fluffy_Pine", (0.11, 0.42, 0.24), roughness=0.74)

    def make_fluffy_tree_mesh(name, leaf_mat, blobs, trunk_h=6.2, lean=1.1):
        # Single multi-material mesh (slot 0 = bark, slot 1 = foliage) for ultra-fast instancing!
        bm = bmesh.new()
        # Smooth curved tapered trunk
        segs = 10
        rings = []
        for i in range(6):
            t = i / 5.0
            r = 0.62 * (1.0 - 0.55 * t)
            cx = lean * (t ** 1.6)
            cz = trunk_h * t
            rings.append([bm.verts.new((cx + r * math.cos(2 * math.pi * s / segs), r * math.sin(2 * math.pi * s / segs), cz)) for s in range(segs)])
        for i in range(5):
            for s in range(segs):
                sn = (s + 1) % segs
                f = bm.faces.new((rings[i][s], rings[i + 1][s], rings[i + 1][sn], rings[i][sn]))
                f.smooth = True
                f.material_index = 0
        # Fluffy overlapping icosphere canopy blobs (smooth shaded!)
        for bx, by, bz, br, bsz in blobs:
            ret = bmesh.ops.create_icosphere(bm, subdivisions=2, radius=br)
            for v in ret["verts"]:
                v.co.z *= bsz
                v.co += Vector((bx, by, bz))
            for f in bm.faces:
                if all(v in ret["verts"] for v in f.verts):
                    f.smooth = True
                    f.material_index = 1
        me = bpy.data.meshes.new(name)
        bm.to_mesh(me)
        bm.free()
        me.materials.append(m_bark)
        me.materials.append(leaf_mat)
        return me

    FLUFFY_TEMPLATES["fluffy_oak_a"] = make_fluffy_tree_mesh(
        "Tmpl_FluffyOakA", m_leaf_a,
        [(0.9, 0.0, 8.2, 3.6, 0.72), (-1.4, 1.8, 7.1, 2.7, 0.75), (2.8, -1.2, 7.3, 2.8, 0.72),
         (0.6, -2.2, 6.8, 2.5, 0.74), (-0.8, -0.6, 9.5, 2.5, 0.70), (2.2, 1.8, 7.6, 2.4, 0.74)],
        trunk_h=6.8, lean=1.0
    )
    FLUFFY_TEMPLATES["fluffy_oak_b"] = make_fluffy_tree_mesh(
        "Tmpl_FluffyOakB", m_leaf_b,
        [(0.6, 0.2, 7.4, 3.2, 0.74), (-1.6, -1.2, 6.4, 2.4, 0.76), (2.4, 1.4, 6.6, 2.5, 0.72),
         (0.2, 2.0, 6.8, 2.2, 0.74), (0.8, -0.2, 9.2, 2.2, 0.72)],
        trunk_h=5.8, lean=0.8
    )
    FLUFFY_TEMPLATES["fluffy_blossom"] = make_fluffy_tree_mesh(
        "Tmpl_FluffyBlossom", m_blossom,
        [(1.1, 0.0, 6.8, 3.4, 0.68), (-1.5, 1.6, 5.8, 2.6, 0.70), (2.7, -1.4, 6.0, 2.5, 0.68),
         (0.4, -2.0, 5.6, 2.3, 0.70), (1.0, 0.4, 8.4, 2.2, 0.68)],
        trunk_h=5.4, lean=1.2
    )
    # Tiered mountain pine (soft rounded tiers, no sharp spiky cones!)
    bm_p = bmesh.new()
    bmesh.ops.create_cone(bm_p, cap_ends=True, segments=10, radius1=0.55, radius2=0.22, depth=8.0, matrix=Matrix.Translation((0, 0, 4.0)))
    for f in bm_p.faces:
        f.smooth = True
        f.material_index = 0
    for tz, tr, th in [(4.2, 3.6, 3.6), (6.8, 2.9, 3.2), (9.2, 2.2, 2.8), (11.2, 1.4, 2.2)]:
        ret = bmesh.ops.create_cone(bm_p, cap_ends=True, segments=14, radius1=tr, radius2=tr * 0.25, depth=th, matrix=Matrix.Translation((0, 0, tz)))
        vset = set(ret["verts"])
        for f in bm_p.faces:
            if all(v in vset for v in f.verts):
                f.smooth = True
                f.material_index = 1
    pme = bpy.data.meshes.new("Tmpl_TieredPine")
    bm_p.to_mesh(pme)
    bm_p.free()
    pme.materials.append(m_bark)
    pme.materials.append(m_pine)
    FLUFFY_TEMPLATES["tiered_pine"] = pme

    # Wildflower & grass tuft cluster meshes (low-poly, super vibrant at ground level!)
    def make_flower_bed_mesh(name, petal_color):
        m_stem = get_mat("Mat_Grass_Tuft", (0.20, 0.56, 0.16), roughness=0.75)
        m_pet = get_mat(f"Mat_Flower_{name}", petal_color, roughness=0.55)
        bm = bmesh.new()
        lrng = random.Random(hash(name) & 0xFFFF)
        # 28 slender stylized grass blades + 22 delicate wildflower blooms in a 5.0m cluster
        for _ in range(28):
            bx, by = lrng.uniform(-2.5, 2.5), lrng.uniform(-2.5, 2.5)
            bh = lrng.uniform(0.42, 0.88)
            ang = lrng.uniform(0, math.tau)
            ca, sa = math.cos(ang) * 0.08, math.sin(ang) * 0.08
            v0 = bm.verts.new((bx - ca, by - sa, 0.0))
            v1 = bm.verts.new((bx + ca, by + sa, 0.0))
            v2 = bm.verts.new((bx + sa * 1.6, by - ca * 1.6, bh))
            f = bm.faces.new((v0, v1, v2))
            f.material_index = 0
        for _ in range(22):
            fx, fy = lrng.uniform(-2.4, 2.4), lrng.uniform(-2.4, 2.4)
            fz = lrng.uniform(0.32, 0.62)
            ret = bmesh.ops.create_icosphere(bm, subdivisions=1, radius=lrng.uniform(0.14, 0.24))
            vset = set(ret["verts"])
            for v in ret["verts"]:
                v.co.z *= 0.60
                v.co += Vector((fx, fy, fz))
            for f in bm.faces:
                if all(v in vset for v in f.verts):
                    f.smooth = True
                    f.material_index = 1
        me = bpy.data.meshes.new(name)
        bm.to_mesh(me)
        bm.free()
        me.materials.append(m_stem)
        me.materials.append(m_pet)
        return me

    FLUFFY_TEMPLATES["flowers_purple"] = make_flower_bed_mesh("Tmpl_Flowers_Purple", (0.54, 0.24, 0.78))
    FLUFFY_TEMPLATES["flowers_pink"] = make_flower_bed_mesh("Tmpl_Flowers_Pink", (0.92, 0.42, 0.66))
    FLUFFY_TEMPLATES["flowers_gold"] = make_flower_bed_mesh("Tmpl_Flowers_Gold", (0.98, 0.80, 0.18))
    FLUFFY_TEMPLATES["flowers_teal"] = make_flower_bed_mesh("Tmpl_Flowers_Teal", (0.16, 0.62, 0.74))

INST_COUNTER = 0

def place_fluffy(key, gx, gz, scale=1.0, yaw_deg=0.0, col_name="02_Nature_Scatter", trunk_col=False):
    global INST_COUNTER
    me = FLUFFY_TEMPLATES[key]
    gy = sample_h(gx, gz) - 0.25
    INST_COUNTER += 1
    obj = bpy.data.objects.new(f"{key}_{INST_COUNTER}", me)
    obj.location = to_bl(gx, gy, gz)
    obj.rotation_euler = (0.0, 0.0, math.radians(yaw_deg))
    obj.scale = (scale, scale, scale)
    link_obj(obj, col_name)
    if trunk_col:
        add_cyl(f"{key}_{INST_COUNTER}-colonly", to_bl(gx, gy + 3.2 * scale, gz), 0.52 * scale, 6.4 * scale, segs=8, col="99_Colliders", smooth=False)
    return obj


# ============================================================================
# 6. CC0 MODEL TEMPLATE LOADER & FAST INSTANCER
# ============================================================================

TEMPLATES = {}

def load_cc0_template(filename):
    if filename in TEMPLATES:
        return TEMPLATES[filename]
    path = os.path.join(MODELS_DIR, filename)
    if not os.path.exists(path):
        TEMPLATES[filename] = []
        return []
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    added = [o for o in bpy.data.objects if o not in before]
    bpy.context.view_layer.update()
    parts = []
    for o in added:
        if o.type == 'MESH' and o.data:
            for m in o.data.materials:
                if m and m.use_nodes:
                    bsdf = m.node_tree.nodes.get("Principled BSDF")
                    if bsdf:
                        bsdf.inputs["Roughness"].default_value = max(0.48, bsdf.inputs["Roughness"].default_value)
            parts.append((o.data, o.matrix_world.copy()))
    for o in added:
        bpy.data.objects.remove(o, do_unlink=True)
    TEMPLATES[filename] = parts
    return parts

def place_cc0(filename, gx, gz, scale=1.0, yaw_deg=0.0, y_offset=0.0, col_name="Props",
              add_col_box=None, add_col_cyl=None, sink=0.18):
    global INST_COUNTER
    parts = load_cc0_template(filename)
    if not parts:
        return None
    gy = sample_h(gx, gz) + y_offset - sink
    loc = Vector(to_bl(gx, gy, gz))
    rot_m = Euler((0.0, 0.0, math.radians(yaw_deg)), 'XYZ').to_matrix().to_4x4()
    sc_m = Matrix.Diagonal((scale, scale, scale, 1.0)) if not isinstance(scale, (tuple, list)) else Matrix.Diagonal((*scale, 1.0))
    world_m = Matrix.Translation(loc) @ rot_m @ sc_m

    INST_COUNTER += 1
    stem = os.path.splitext(filename)[0]
    for idx, (me, local_m) in enumerate(parts):
        obj = bpy.data.objects.new(f"{stem}_{INST_COUNTER}_{idx}", me)
        obj.matrix_world = world_m @ local_m
        link_obj(obj, col_name)

    if add_col_box is not None:
        bw, bd, bh = add_col_box
        add_box(f"{stem}_{INST_COUNTER}-colonly", (loc.x, loc.y, loc.z + bh * 0.5), (bw, bd, bh),
                rot=(0.0, 0.0, math.radians(yaw_deg)), col="99_Colliders")
    elif add_col_cyl is not None:
        cr, ch = add_col_cyl
        add_cyl(f"{stem}_{INST_COUNTER}-colonly", (loc.x, loc.y, loc.z + ch * 0.5), cr, ch, segs=10,
                col="99_Colliders", smooth=False)


# ============================================================================
# 7. CUSTOM SMOOTH HERO LANDMARKS
# ============================================================================

def build_aviao_caido():
    col = "POI_12_AviaoCaido"
    cx, cz = -185.0, 485.0
    cy = sample_h(cx, cz)
    yaw = math.radians(-38.0)

    m_white = get_mat("Mat_Plane_White", (0.90, 0.92, 0.95), roughness=0.40, metallic=0.10)
    m_stripe = get_mat("Mat_Plane_Stripe", (0.12, 0.40, 0.78), roughness=0.38, metallic=0.15)
    m_red = get_mat("Mat_Plane_Red", (0.82, 0.18, 0.16), roughness=0.40, metallic=0.10)
    m_dark = get_mat("Mat_Plane_Dark", (0.10, 0.13, 0.18), roughness=0.28, metallic=0.35)
    m_metal = get_mat("Mat_Plane_Metal", (0.56, 0.60, 0.65), roughness=0.38, metallic=0.62)
    m_floor = get_mat("Mat_Plane_Floor", (0.30, 0.32, 0.35), roughness=0.78)

    base_m = Matrix.Translation(Vector(to_bl(cx, cy, cz))) @ Euler((0, 0, yaw), 'XYZ').to_matrix().to_4x4()
    def place_local(obj, lx, ly, lz, lrot=(0, 0, 0)):
        obj.matrix_world = base_m @ Matrix.Translation((lx, ly, lz)) @ Euler(lrot, 'XYZ').to_matrix().to_4x4()
        link_obj(obj, col)
        return obj

    def make_hollow_tube(name, length, r_out, r_in, segs=32, mat=m_white):
        bm = bmesh.new()
        n_rings = 6
        outer_rings, inner_rings = [], []
        for i in range(n_rings + 1):
            x = -length * 0.5 + (i / n_rings) * length
            outer_rings.append([bm.verts.new((x, r_out * math.cos(2 * math.pi * s / segs), r_out * math.sin(2 * math.pi * s / segs))) for s in range(segs)])
            inner_rings.append([bm.verts.new((x, r_in * math.cos(2 * math.pi * s / segs), r_in * math.sin(2 * math.pi * s / segs))) for s in range(segs)])
        for i in range(n_rings):
            for s in range(segs):
                sn = (s + 1) % segs
                f1 = bm.faces.new((outer_rings[i][s], outer_rings[i + 1][s], outer_rings[i + 1][sn], outer_rings[i][sn]))
                f2 = bm.faces.new((inner_rings[i][sn], inner_rings[i + 1][sn], inner_rings[i + 1][s], inner_rings[i][s]))
                f1.smooth = True; f2.smooth = True
        for s in range(segs):
            sn = (s + 1) % segs
            bm.faces.new((outer_rings[0][sn], outer_rings[0][s], inner_rings[0][s], inner_rings[0][sn]))
            bm.faces.new((outer_rings[-1][s], outer_rings[-1][sn], inner_rings[-1][sn], inner_rings[-1][s]))
        me = bpy.data.meshes.new(name)
        bm.to_mesh(me); bm.free()
        me.materials.append(mat)
        return bpy.data.objects.new(name, me)

    fwd = make_hollow_tube("Aviao_Fuselage_Fwd-col", 22.0, 3.6, 3.0, 32, m_white)
    place_local(fwd, 13.0, 0.0, 2.8, (0.0, math.radians(3.0), 0.0))
    fl_f = add_box("Aviao_Floor_Fwd-col", (0, 0, 0), (21.5, 5.2, 0.55), mat=m_floor, col=col)
    place_local(fl_f, 13.0, 0.0, 0.80, (0.0, math.radians(3.0), 0.0))

    bm = bmesh.new()
    rings = []
    for i in range(9):
        t = i / 8.0
        r = 3.6 * math.sqrt(max(0.0, 1.0 - t * t * 0.96))
        rings.append([bm.verts.new((t * 9.2, r * math.cos(2 * math.pi * s / 32), r * math.sin(2 * math.pi * s / 32) - 0.8 * t * t)) for s in range(32)])
    for i in range(8):
        for s in range(32):
            sn = (s + 1) % 32
            f = bm.faces.new((rings[i][s], rings[i + 1][s], rings[i + 1][sn], rings[i][sn])); f.smooth = True
    tip = bm.verts.new((9.6, 0.0, -0.88))
    for s in range(32):
        f = bm.faces.new((rings[-1][s], tip, rings[-1][(s + 1) % 32])); f.smooth = True
    nme = bpy.data.meshes.new("Aviao_Nose-col"); bm.to_mesh(nme); bm.free(); nme.materials.append(m_white)
    place_local(bpy.data.objects.new("Aviao_Nose-col", nme), 23.8, 0.0, 2.2, (0.0, math.radians(3.0), 0.0))

    ws = add_cyl("Aviao_CockpitGlass", (0, 0, 0), 2.75, 2.5, segs=24, mat=m_dark, col=col)
    place_local(ws, 26.5, 0.0, 3.05, (0.0, math.radians(78.0), 0.0))
    st_f = add_cyl("Aviao_Stripe_Fwd", (0, 0, 0), 3.64, 21.4, segs=32, mat=m_stripe, col=col)
    place_local(st_f, 13.0, 0.0, 2.8, (0.0, math.radians(93.0), 0.0))
    st_f.scale = (0.14, 1.0, 1.0)

    rear = make_hollow_tube("Aviao_Fuselage_Rear-col", 22.0, 3.55, 2.95, 32, m_white)
    place_local(rear, -12.5, -2.6, 2.75, (math.radians(-6.0), math.radians(-2.0), math.radians(14.0)))
    fl_r = add_box("Aviao_Floor_Rear-col", (0, 0, 0), (21.0, 5.1, 0.55), mat=m_floor, col=col)
    place_local(fl_r, -12.5, -2.6, 0.78, (math.radians(-6.0), math.radians(-2.0), math.radians(14.0)))

    bm = bmesh.new()
    trings = [[bm.verts.new((-i / 7.0 * 11.2, 3.55 * (1.0 - 0.82 * i / 7.0) * math.cos(2 * math.pi * s / 24),
                             3.55 * (1.0 - 0.82 * i / 7.0) * math.sin(2 * math.pi * s / 24) + 1.2 * i / 7.0)) for s in range(24)] for i in range(8)]
    for i in range(7):
        for s in range(24):
            sn = (s + 1) % 24
            f = bm.faces.new((trings[i][sn], trings[i + 1][sn], trings[i + 1][s], trings[i][s])); f.smooth = True
    tme = bpy.data.meshes.new("Aviao_TailCone-col"); bm.to_mesh(tme); bm.free(); tme.materials.append(m_white)
    place_local(bpy.data.objects.new("Aviao_TailCone-col", tme), -23.0, -5.2, 3.0, (math.radians(-6.0), math.radians(-2.0), math.radians(14.0)))

    def make_airfoil_fin(name, root_c, tip_c, span, sweep, thick, mat):
        bm = bmesh.new()
        profile = [(0.5, 0.0), (0.35, 0.42), (0.05, 0.50), (-0.30, 0.34), (-0.50, 0.0), (-0.30, -0.34), (0.05, -0.50), (0.35, -0.42)]
        rings = [[bm.verts.new((px * (root_c * (1 - i / 4.0) + tip_c * i / 4.0) - sweep * i / 4.0,
                                py * thick * (1 - 0.55 * i / 4.0), span * i / 4.0)) for px, py in profile] for i in range(5)]
        for i in range(4):
            for s in range(len(profile)):
                sn = (s + 1) % len(profile)
                f = bm.faces.new((rings[i][s], rings[i + 1][s], rings[i + 1][sn], rings[i][sn])); f.smooth = True
        bm.faces.new(rings[-1]); bm.faces.new(list(reversed(rings[0])))
        me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free(); me.materials.append(mat)
        return bpy.data.objects.new(name, me)

    place_local(make_airfoil_fin("Aviao_TailFin-col", 9.0, 3.4, 12.2, 5.8, 1.0, m_red), -27.0, -6.2, 4.4, (math.radians(-6.0), 0.0, math.radians(14.0)))
    place_local(make_airfoil_fin("Aviao_HTail_L-col", 4.8, 1.9, 9.8, 3.4, 0.58, m_white), -28.0, -6.4, 4.6, (math.radians(84.0), 0.0, math.radians(14.0)))
    place_local(make_airfoil_fin("Aviao_HTail_R-col", 4.8, 1.9, 9.8, 3.4, 0.58, m_white), -28.0, -6.4, 4.6, (math.radians(-96.0), 0.0, math.radians(14.0)))
    place_local(make_airfoil_fin("Aviao_Wing_L-col", 11.2, 3.6, 26.0, 8.6, 1.22, m_white), 8.2, 3.0, 3.5, (math.radians(-105.0), 0.0, 0.0))
    place_local(make_airfoil_fin("Aviao_Wing_R-col", 11.2, 4.4, 22.0, 7.4, 1.22, m_white), 8.2, -3.0, 3.0, (math.radians(96.0), 0.0, 0.0))

    for idx, (ex, ey, ez, ezr) in enumerate([(10.2, 11.5, 1.45, 0.0), (10.2, -11.0, 1.65, 0.0), (-2.0, 19.0, 1.45, math.radians(35.0))]):
        place_local(make_hollow_tube(f"Aviao_Engine_{idx}-col", 5.6, 1.68, 1.32, 28, m_metal), ex, ey, ez, (0.0, 0.0, ezr))
        place_local(add_cyl(f"Aviao_EngineFan_{idx}", (0, 0, 0), 1.28, 0.5, segs=24, mat=m_dark, col=col), ex, ey, ez, (0.0, math.radians(90.0), ezr))

    for dx, dz, sc, yd in [(-30, 24, 9.5, 25), (28, -20, 9.0, 70), (-16, -28, 9.5, 140), (34, 16, 8.5, 10)]:
        place_cc0("village_crate.glb", cx + dx, cz + dz, scale=sc, yaw_deg=yd, col_name=col, add_col_box=(1.5, 1.5, 1.5))
    for dx, dz, sc, yd in [(26, 26, 1.7, 40), (-36, 14, 2.0, 115), (16, -32, 1.5, 190)]:
        place_cc0("rock_1.glb", cx + dx, cz + dz, scale=sc, yaw_deg=yd, col_name=col, add_col_cyl=(1.5 * sc, 1.4 * sc))


def build_torre_caida():
    col = "POI_05_TorreCaida"
    cx, cz = 475.0, -305.0
    cy = sample_h(cx, cz)
    m_conc = get_mat("Mat_Torre_Concrete", (0.62, 0.61, 0.58), roughness=0.82)
    m_red = get_mat("Mat_Torre_Red", (0.82, 0.22, 0.16), roughness=0.48, metallic=0.32)
    m_white = get_mat("Mat_Torre_White", (0.90, 0.90, 0.88), roughness=0.48, metallic=0.28)
    m_steel = get_mat("Mat_Torre_Steel", (0.30, 0.34, 0.38), roughness=0.44, metallic=0.68)

    add_cyl("Torre_BasePad-col", to_bl(cx, cy + 0.4, cz), 16.0, 1.5, segs=32, mat=m_conc, col=col)
    for sx in (-3.2, 3.2):
        for sy in (-3.2, 3.2):
            add_cyl(f"Torre_StubLeg_{sx}_{sy}-col", to_bl(cx + sx, cy + 3.2, cz + sy), 0.38, 6.2, segs=12, mat=m_red, col=col)

    yaw = math.radians(-35.0)
    def build_truss(tag, sx, sz, length, w_s, w_e, yaw_r, tilt_r):
        by = sample_h(sx, sz) + 1.8
        bm_w = Matrix.Translation(Vector(to_bl(sx, by, sz))) @ Euler((0, tilt_r, yaw_r), 'XYZ').to_matrix().to_4x4()
        for ci, (sy, szs) in enumerate([(-1, -1), (1, -1), (1, 1), (-1, 1)]):
            for b in range(7):
                t0, t1 = b / 7.0, (b + 1) / 7.0
                p0 = Vector((t0 * length, sy * (w_s * (1 - t0) + w_e * t0) * 0.5, szs * (w_s * (1 - t0) + w_e * t0) * 0.5))
                p1 = Vector((t1 * length, sy * (w_s * (1 - t1) + w_e * t1) * 0.5, szs * (w_s * (1 - t1) + w_e * t1) * 0.5))
                dv = p1 - p0
                leg = add_cyl(f"Torre_{tag}_L{ci}_{b}", (0, 0, 0), 0.28, dv.length, segs=10, mat=(m_red if b % 2 == 0 else m_white), col=col)
                leg.matrix_world = bm_w @ Matrix.Translation((p0 + p1) * 0.5) @ Vector((0, 0, 1)).rotation_difference(dv.normalized()).to_matrix().to_4x4()
        deck = add_box(f"Torre_{tag}_Walk-col", (0, 0, 0), (length, w_e * 0.95, 0.55), mat=m_steel, col=col)
        deck.matrix_world = bm_w @ Matrix.Translation((length * 0.5, 0.0, -w_e * 0.35))

    build_truss("S1", cx + 6, cz + 4, 32.0, 5.6, 3.6, yaw, math.radians(6.0))
    build_truss("S2", cx + 34, cz + 24, 24.0, 3.4, 1.4, yaw - math.radians(14.0), math.radians(10.0))

    bx, bz = cx - 26.0, cz + 18.0
    by = sample_h(bx, bz)
    add_box("Torre_Bunker_Fl-col", to_bl(bx, by + 0.3, bz), (14.0, 10.0, 0.6), mat=m_conc, col=col)
    add_box("Torre_Bunker_Rf-col", to_bl(bx, by + 3.65, bz), (14.6, 10.6, 0.55), mat=m_conc, col=col)
    add_box("Torre_Bunker_W1-col", to_bl(bx, by + 1.95, bz - 4.7), (14.0, 0.6, 3.4), mat=m_conc, col=col)
    add_box("Torre_Bunker_W2-col", to_bl(bx - 6.7, by + 1.95, bz), (0.6, 10.0, 3.4), mat=m_conc, col=col)
    add_box("Torre_Bunker_W3-col", to_bl(bx + 6.7, by + 1.95, bz), (0.6, 10.0, 3.4), mat=m_conc, col=col)
    add_box("Torre_Bunker_W4L-col", to_bl(bx - 4.2, by + 1.95, bz + 4.7), (5.5, 0.6, 3.4), mat=m_conc, col=col)
    add_box("Torre_Bunker_W4R-col", to_bl(bx + 4.2, by + 1.95, bz + 4.7), (5.5, 0.6, 3.4), mat=m_conc, col=col)

    for dx, dz, sc in [(-24, -22, 2.5), (18, -28, 3.0), (34, -10, 2.4), (-12, 34, 2.6)]:
        place_cc0("rock_3.glb", cx + dx, cz + dz, scale=sc, yaw_deg=dx * 7, col_name=col, add_col_cyl=(1.4 * sc, 1.8 * sc))
    place_cc0("container.glb", cx - 10, cz - 26, scale=1.85, yaw_deg=28, col_name=col, add_col_box=(7.1, 3.4, 3.0))


def build_galpao_velho():
    col = "POI_03_GalpaoVelho"
    cx, cz = -105.0, -365.0
    cy = sample_h(cx, cz)
    yaw = math.radians(36.0)
    m_roof = get_mat("Mat_Galpao_RoofRed", (0.74, 0.24, 0.16), roughness=0.58, metallic=0.20)
    m_wall = get_mat("Mat_Galpao_Wall", (0.78, 0.74, 0.66), roughness=0.78)
    m_conc = get_mat("Mat_Galpao_Conc", (0.54, 0.55, 0.56), roughness=0.82)
    m_steel = get_mat("Mat_Galpao_Steel", (0.28, 0.32, 0.36), roughness=0.45, metallic=0.62)

    base_m = Matrix.Translation(Vector(to_bl(cx, cy, cz))) @ Euler((0, 0, yaw), 'XYZ').to_matrix().to_4x4()
    def p_loc(obj, lx, ly, lz, lrot=(0, 0, 0)):
        obj.matrix_world = base_m @ Matrix.Translation((lx, ly, lz)) @ Euler(lrot, 'XYZ').to_matrix().to_4x4()
        link_obj(obj, col)

    p_loc(add_box("Galpao_Floor-col", (0, 0, 0), (50.0, 26.0, 0.8), mat=m_conc, col=col), 0, 0, 0.2)
    for sy in (-12.7, 12.7):
        for lx in (-16.0, 16.0):
            p_loc(add_box(f"Galpao_SW_{sy}_{lx}-col", (0, 0, 0), (17.5, 0.62, 6.4), mat=m_wall, col=col), lx, sy, 3.6)
    for sx in (-24.7, 24.7):
        for ly in (-9.0, 9.0):
            p_loc(add_box(f"Galpao_EW_{sx}_{ly}-col", (0, 0, 0), (0.62, 7.6, 6.4), mat=m_wall, col=col), sx, ly, 3.6)

    bm = bmesh.new()
    n_arc, hl, sr, ah, th = 20, 25.8, 13.5, 5.8, 0.58
    fo, bo, fi, bi = [], [], [], []
    for i in range(n_arc + 1):
        a = math.pi * i / n_arc
        fo.append(bm.verts.new((-hl, math.cos(a) * sr, 6.4 + math.sin(a) * ah)))
        bo.append(bm.verts.new((hl, math.cos(a) * sr, 6.4 + math.sin(a) * ah)))
        fi.append(bm.verts.new((-hl, math.cos(a) * (sr - th), 6.4 + math.sin(a) * (ah - th))))
        bi.append(bm.verts.new((hl, math.cos(a) * (sr - th), 6.4 + math.sin(a) * (ah - th))))
    for i in range(n_arc):
        f1 = bm.faces.new((fo[i], bo[i], bo[i + 1], fo[i + 1])); f1.smooth = True
        f2 = bm.faces.new((fi[i + 1], bi[i + 1], bi[i], fi[i])); f2.smooth = True
        bm.faces.new((fo[i + 1], fi[i + 1], fi[i], fo[i]))
        bm.faces.new((bo[i], bi[i], bi[i + 1], bo[i + 1]))
    rme = bpy.data.meshes.new("Galpao_BarrelRoof-col"); bm.to_mesh(rme); bm.free(); rme.materials.append(m_roof)
    p_loc(bpy.data.objects.new("Galpao_BarrelRoof-col", rme), 0, 0, 0.2)

    p_loc(add_box("Galpao_Mezz-col", (0, 0, 0), (22.0, 6.2, 0.52), mat=m_steel, col=col), -10.0, 8.8, 3.4)
    p_loc(add_box("Galpao_Ramp-col", (0, 0, 0), (9.5, 3.2, 0.50), mat=m_steel, col=col), 5.2, 8.8, 1.85, (0.0, math.radians(19.0), 0.0))

    place_cc0("farm_open_barn.glb", cx + 40, cz + 28, scale=2.4, yaw_deg=36, col_name=col, add_col_box=(13.6, 14.6, 11.0))
    place_cc0("farm_water_tower.glb", cx - 38, cz - 26, scale=2.4, yaw_deg=15, col_name=col, add_col_cyl=(3.2, 20.0))
    for dx, dz, yd in [(-32, 28, 36), (-23, 35, 36), (36, -22, 126), (44, -15, 126)]:
        place_cc0("container.glb", cx + dx, cz + dz, scale=1.85, yaw_deg=yd, col_name=col, add_col_box=(7.1, 3.4, 3.0))
    place_cc0("car_suv.glb", cx + 18, cz + 40, scale=1.18, yaw_deg=20, col_name=col, add_col_box=(2.5, 4.9, 1.8))


def build_mina_abandonada():
    col = "POI_04_MinaAbandonada"
    cx, cz = 195.0, -395.0
    m_rock = get_mat("Mat_Mine_Rock", (0.40, 0.40, 0.38), roughness=0.88)
    m_wood = get_mat("Mat_Mine_Timber", (0.42, 0.27, 0.14), roughness=0.80)
    m_lantern = get_mat("Mat_Mine_Lantern", (1.0, 0.72, 0.26), roughness=0.3, emission=(1.0, 0.68, 0.22))

    mx, mz = cx + 4.0, cz - 26.0
    my = sample_h(mx, mz)
    add_box("Mina_Tunnel_Fl-col", to_bl(mx, my + 0.3, mz - 10.0), (9.2, 22.0, 0.70), mat=m_rock, col=col)
    add_box("Mina_Tunnel_WL-col", to_bl(mx - 4.9, my + 3.4, mz - 10.0), (1.4, 22.0, 6.6), mat=m_rock, col=col)
    add_box("Mina_Tunnel_WR-col", to_bl(mx + 4.9, my + 3.4, mz - 10.0), (1.4, 22.0, 6.6), mat=m_rock, col=col)
    add_box("Mina_Tunnel_Bk-col", to_bl(mx, my + 3.4, mz - 21.0), (11.2, 1.4, 6.6), mat=m_rock, col=col)
    add_cyl("Mina_Tunnel_Arch-col", to_bl(mx, my + 5.6, mz - 10.0), 5.8, 22.4, segs=20, rot=(math.radians(90.0), 0, 0), mat=m_rock, col=col)

    for idx, oz in enumerate([0.0, -4.5, -9.0, -13.5, -18.0]):
        add_box(f"Mina_PL_{idx}-col", to_bl(mx - 3.6, my + 2.8, mz + oz), (0.55, 0.55, 5.2), mat=m_wood, col=col)
        add_box(f"Mina_PR_{idx}-col", to_bl(mx + 3.6, my + 2.8, mz + oz), (0.55, 0.55, 5.2), mat=m_wood, col=col)
        add_box(f"Mina_BM_{idx}-col", to_bl(mx, my + 5.3, mz + oz), (8.2, 0.60, 0.60), mat=m_wood, col=col)
        if idx in (0, 2, 4):
            add_cyl(f"Mina_Lant_{idx}", to_bl(mx - 3.1, my + 4.2, mz + oz + 0.3), 0.24, 0.48, segs=12, mat=m_lantern, col=col)

    place_cc0("mine_track_straight.glb", mx, mz + 9.0, scale=1.0, yaw_deg=90.0, col_name=col)
    place_cc0("mine_track_straight.glb", mx, mz + 27.0, scale=1.0, yaw_deg=90.0, col_name=col)
    place_cc0("mine_track_curve.glb", mx + 9.0, mz + 44.0, scale=1.0, yaw_deg=0.0, col_name=col)
    place_cc0("mine_wagon.glb", mx, mz + 14.0, scale=0.68, yaw_deg=90.0, col_name=col, add_col_box=(1.7, 6.2, 1.9))
    place_cc0("mine_wagon.glb", mx + 14.0, mz + 34.0, scale=0.68, yaw_deg=35.0, col_name=col, add_col_box=(1.7, 6.2, 1.9))
    place_cc0("farm_small_barn.glb", cx - 34, cz + 14, scale=2.2, yaw_deg=18, col_name=col, add_col_box=(13.4, 13.6, 10.8))
    place_cc0("farm_open_barn.glb", cx + 36, cz + 18, scale=2.1, yaw_deg=-25, col_name=col, add_col_box=(12.0, 12.8, 9.8))
    place_cc0("prop_tent.glb", cx - 18, cz + 38, scale=0.28, yaw_deg=45, col_name=col, add_col_box=(4.2, 7.0, 2.9))
    for dx, dz, sc in [(-24, -18, 4.0), (26, -20, 4.4), (-48, -10, 4.6), (48, -12, 4.2), (12, -52, 5.5), (-18, -50, 5.0)]:
        place_cc0("rock_3.glb", cx + dx, cz + dz, scale=sc, yaw_deg=dx * 9, col_name=col, add_col_cyl=(1.3 * sc, 1.7 * sc))


def build_bridge(name, gx, gz, yaw_deg, span=48.0, width=10.0):
    col = "POI_07_LagoAzul"
    m_stone = get_mat("Mat_Bridge_Stone", (0.60, 0.58, 0.54), roughness=0.82)
    m_wood = get_mat("Mat_Bridge_Wood", (0.48, 0.32, 0.18), roughness=0.78)
    yaw = math.radians(yaw_deg)
    dx, dz = math.cos(yaw) * (span * 0.5), -math.sin(yaw) * (span * 0.5)
    base_y = max(1.8, sample_h(gx - dx, gz - dz), sample_h(gx + dx, gz + dz)) + 0.4
    bm = bmesh.new()
    n_seg, hw, th = 16, width * 0.5, 0.70
    tl, tr, bl, br = [], [], [], []
    for i in range(n_seg + 1):
        t = i / n_seg
        lx, lz = -span * 0.5 + t * span, math.sin(math.pi * t) * 2.6
        tl.append(bm.verts.new((lx, hw, lz))); tr.append(bm.verts.new((lx, -hw, lz)))
        bl.append(bm.verts.new((lx, hw, lz - th))); br.append(bm.verts.new((lx, -hw, lz - th)))
    for i in range(n_seg):
        f = bm.faces.new((tl[i], tr[i], tr[i + 1], tl[i + 1])); f.smooth = True
        bm.faces.new((br[i], bl[i], bl[i + 1], br[i + 1]))
        bm.faces.new((tl[i], tl[i + 1], bl[i + 1], bl[i]))
        bm.faces.new((tr[i + 1], tr[i], br[i], br[i + 1]))
    me = bpy.data.meshes.new(f"{name}_Deck-col"); bm.to_mesh(me); bm.free(); me.materials.append(m_wood)
    base_m = Matrix.Translation(Vector(to_bl(gx, base_y, gz))) @ Euler((0, 0, yaw), 'XYZ').to_matrix().to_4x4()
    deck = bpy.data.objects.new(f"{name}_Deck-col", me); deck.matrix_world = base_m; link_obj(deck, col)
    for sy in (-hw + 0.32, hw - 0.32):
        for i in range(n_seg):
            t = (i + 0.5) / n_seg
            p = add_box(f"{name}_R_{sy:.1f}_{i}-col", (0, 0, 0), (span / n_seg + 0.15, 0.58, 1.05), mat=m_stone, col=col)
            p.matrix_world = base_m @ Matrix.Translation((-span * 0.5 + t * span, sy, math.sin(math.pi * t) * 2.6 + 0.52))
    for px in (-span * 0.25, span * 0.25):
        pier = add_cyl(f"{name}_P_{px:.0f}-col", (0, 0, 0), 1.4, 8.0, segs=14, mat=m_stone, col=col)
        pier.matrix_world = base_m @ Matrix.Translation((px, 0.0, -3.5))


def build_palm_tree(name, gx, gz, height=14.0, yaw_deg=0.0, col="POI_09_Praia"):
    m_trunk = get_mat("Mat_Palm_Trunk", (0.50, 0.36, 0.22), roughness=0.84)
    m_frond = get_mat("Mat_Palm_Frond", (0.18, 0.62, 0.20), roughness=0.70)
    gy = sample_h(gx, gz) - 0.3
    bm = bmesh.new()
    rings = []
    top_pos = Vector((0, 0, 0))
    for i in range(10):
        t = i / 9.0
        r = 0.46 * (1.0 - 0.55 * t)
        cx, cz = height * 0.22 * (t ** 1.7), height * t
        if i == 9:
            top_pos = Vector((cx, 0.0, cz))
        rings.append([bm.verts.new((cx + r * math.cos(2 * math.pi * s / 10), r * math.sin(2 * math.pi * s / 10), cz)) for s in range(10)])
    for i in range(9):
        for s in range(10):
            sn = (s + 1) % 10
            f = bm.faces.new((rings[i][s], rings[i + 1][s], rings[i + 1][sn], rings[i][sn])); f.smooth = True
    me = bpy.data.meshes.new(name + "_Tr"); bm.to_mesh(me); bm.free(); me.materials.append(m_trunk)
    base_m = Matrix.Translation(Vector(to_bl(gx, gy, gz))) @ Euler((0, 0, math.radians(yaw_deg)), 'XYZ').to_matrix().to_4x4()
    tobj = bpy.data.objects.new(name + "_Tr", me); tobj.matrix_world = base_m; link_obj(tobj, col)

    fbm = bmesh.new()
    for fi in range(7):
        ang = 2.0 * math.pi * fi / 7.0 + 0.2
        ca, sa, fl = math.cos(ang), math.sin(ang), height * 0.38
        prev = None
        for step in range(6):
            st = step / 5.0
            c_pt = top_pos + Vector((ca * fl * st, sa * fl * st, 0.65 * st - 2.4 * (st ** 2.1)))
            w = 1.05 * math.sin(math.pi * st) + 0.08
            side = Vector((-sa * w, ca * w, -0.18 * w))
            vl, vm, vr = fbm.verts.new(c_pt + side), fbm.verts.new(c_pt + Vector((0, 0, 0.14))), fbm.verts.new(c_pt - side)
            if prev is not None:
                f1 = fbm.faces.new((prev[0], prev[1], vm, vl)); f2 = fbm.faces.new((prev[1], prev[2], vr, vm))
                f1.smooth = True; f2.smooth = True
            prev = (vl, vm, vr)
    fme = bpy.data.meshes.new(name + "_Cr"); fbm.to_mesh(fme); fbm.free(); fme.materials.append(m_frond)
    fobj = bpy.data.objects.new(name + "_Cr", fme); fobj.matrix_world = base_m; link_obj(fobj, col)
    add_cyl(f"{name}-colonly", to_bl(gx, gy + height * 0.35, gz), 0.48, height * 0.7, segs=8, col="99_Colliders", smooth=False)


# ============================================================================
# 8. POPULATE ALL 12 OFFICIAL POIs + FLUFFY FORESTS + WILDFLOWER MEADOWS
# ============================================================================

def populate_all_pois():
    print("[3/6] Populating all 12 POIs + fluffy anime-fantasy trees + wildflower beds...")
    rng = random.Random(20261228)
    build_fluffy_templates()

    # --- POI 1: PORTO VELHO (-492, -255) snugly hugging the NW shoreline ---
    col_p = "POI_01_PortoVelho"
    m_pier = get_mat("Mat_Pier_Wood", (0.46, 0.33, 0.20), roughness=0.80)
    m_quay = get_mat("Mat_Quay_Stone", (0.56, 0.55, 0.52), roughness=0.84)
    add_box("Porto_Quay-col", to_bl(-506, 2.2, -255), (34.0, 128.0, 4.6), mat=m_quay, col=col_p)
    for idx, pz in enumerate([-300, -255, -210]):
        add_box(f"Porto_Pier_{idx}-col", to_bl(-552, 2.0, pz), (62.0, 8.6, 0.70), mat=m_pier, col=col_p)
        for px in (-532, -552, -572):
            for oy in (-3.5, 3.5):
                add_cyl(f"Porto_Post_{idx}_{px}_{oy}", to_bl(px, -0.5, pz + oy), 0.38, 6.2, segs=10, mat=m_pier, col=col_p)
    place_cc0("ship_cruise.glb", -576, -278, scale=2.4, yaw_deg=92, y_offset=0.2 - sample_h(-576, -278), col_name=col_p, add_col_box=(9.6, 42.0, 11.0), sink=0.0)
    place_cc0("ship_sail.glb", -568, -230, scale=2.8, yaw_deg=78, y_offset=0.1 - sample_h(-568, -230), col_name=col_p, add_col_box=(4.6, 17.0, 6.5), sink=0.0)
    place_cc0("ship_boat.glb", -542, -194, scale=12.0, yaw_deg=65, y_offset=0.0 - sample_h(-542, -194), col_name=col_p, sink=0.0)
    place_cc0("ship_boat_sail.glb", -580, -318, scale=10.5, yaw_deg=110, y_offset=0.0 - sample_h(-580, -318), col_name=col_p, sink=0.0)
    place_cc0("building_3_small.glb", -474, -228, scale=3.4, yaw_deg=90, col_name=col_p, add_col_box=(10.5, 14.8, 19.0))
    place_cc0("building_4.glb", -472, -276, scale=3.0, yaw_deg=90, col_name=col_p, add_col_box=(13.8, 11.5, 16.2))
    place_cc0("farm_open_barn.glb", -474, -312, scale=2.3, yaw_deg=0, col_name=col_p, add_col_box=(13.0, 14.0, 10.6))
    for cx, cz, yd in [(-500, -232, 0), (-500, -242, 0), (-500, -276, 90), (-492, -290, 90), (-508, -218, 12)]:
        place_cc0("container.glb", cx, cz, scale=1.85, yaw_deg=yd, y_offset=max(0.0, 4.5 - sample_h(cx, cz)), col_name=col_p, add_col_box=(7.1, 3.4, 3.0))
    for cx, cz in [(-512, -258), (-502, -264), (-488, -248), (-494, -206)]:
        place_cc0("village_crate.glb", cx, cz, scale=9.2, yaw_deg=cx * 3, y_offset=max(0.0, 4.5 - sample_h(cx, cz)), col_name=col_p, add_col_box=(1.5, 1.5, 1.5))
    place_cc0("car_suv.glb", -460, -252, scale=1.18, yaw_deg=35, col_name=col_p, add_col_box=(2.5, 4.9, 1.8))

    # --- POI 2: VILA ABANDONADA (-375, -120) ---
    col_v = "POI_02_VilaAbandonada"
    for fn, hx, hz, sc, yd in [
        ("building_house_1.glb", -428, -168, 3.4, 15),
        ("building_house_2.glb", -375, -175, 3.4, -8),
        ("building_2_small.glb", -322, -160, 2.9, 25),
        ("building_house_2.glb", -434, -108, 3.3, 88),
        ("building_house_1.glb", -330, -100, 3.4, -82),
        ("building_4.glb", -422, -50, 2.7, 175),
        ("building_house_1.glb", -368, -46, 3.4, 185),
        ("building_house_2.glb", -310, -54, 3.3, 165),
        ("building_3_small.glb", -282, -118, 2.8, -90),
    ]:
        place_cc0(fn, hx, hz, scale=sc, yaw_deg=yd, col_name=col_v, add_col_box=(10.5, 12.0, 10.5))
    place_cc0("farm_well.glb", -375, -112, scale=2.4, yaw_deg=0, col_name=col_v, add_col_cyl=(1.6, 4.5))
    place_cc0("village_gazebo.glb", -355, -128, scale=5.6, yaw_deg=20, col_name=col_v, add_col_cyl=(3.0, 5.8))
    place_cc0("village_market_stand.glb", -395, -128, scale=3.8, yaw_deg=15, col_name=col_v, add_col_box=(3.6, 4.4, 3.6))
    place_cc0("car_normal_1.glb", -360, -82, scale=1.18, yaw_deg=110, col_name=col_v, add_col_box=(2.2, 4.9, 1.5))
    place_cc0("car_suv.glb", -406, -142, scale=1.18, yaw_deg=-35, col_name=col_v, add_col_box=(2.5, 4.9, 1.8))
    # Fluffy green & pink blossom accent trees framing the town square!
    place_fluffy("fluffy_blossom", -392, -104, scale=1.45, yaw_deg=25, col_name=col_v, trunk_col=True)
    place_fluffy("fluffy_oak_a", -345, -155, scale=1.55, yaw_deg=140, col_name=col_v, trunk_col=True)
    place_fluffy("fluffy_oak_b", -405, -72, scale=1.40, yaw_deg=70, col_name=col_v, trunk_col=True)

    # --- POI 3, 4, 5 ---
    build_galpao_velho()
    build_mina_abandonada()
    build_torre_caida()

    # --- POI 6: RUÍNAS (315, -110) ---
    col_r = "POI_06_Ruinas"
    rx, rz, hr = 315.0, -110.0, 64.0
    for tx, tz in [(rx - hr, rz - hr), (rx + hr, rz - hr), (rx - hr, rz + hr), (rx + hr, rz + hr)]:
        place_cc0("ruins_tower_large.glb", tx, tz, scale=5.0, yaw_deg=0, col_name=col_r, add_col_box=(6.5, 6.8, 20.0))
    for sz in (rz - hr, rz + hr):
        for ox in (-46, -31, -16, 16, 31, 46):
            if ox == 31 and sz > rz: continue
            place_cc0("ruins_wall_bricks.glb", rx + ox, sz, scale=5.0, yaw_deg=0, col_name=col_r, add_col_box=(7.5, 2.1, 11.5))
        place_cc0("ruins_arch.glb", rx, sz, scale=3.5, yaw_deg=0, col_name=col_r)
    for sx in (rx - hr, rx + hr):
        for oz in (-46, -31, -16, 16, 31, 46):
            if oz == -31 and sx < rx: continue
            place_cc0("ruins_wall_bricks.glb", sx, rz + oz, scale=5.0, yaw_deg=90, col_name=col_r, add_col_box=(7.5, 2.1, 11.5))
        place_cc0("ruins_arch.glb", sx, rz, scale=3.5, yaw_deg=90, col_name=col_r)
    m_col = get_mat("Mat_Ruins_Column", (0.62, 0.61, 0.56), roughness=0.86)
    for ad in range(0, 360, 45):
        px, pz = rx + math.cos(math.radians(ad)) * 25.0, rz + math.sin(math.radians(ad)) * 25.0
        ch = 8.4 if (ad % 90 == 0) else 4.6
        add_cyl(f"Ruins_Col_{ad}-col", to_bl(px, sample_h(px, pz) + ch * 0.5, pz), 1.45, ch, segs=18, mat=m_col, col=col_r)
    place_cc0("ruins_tower_small.glb", rx - 26, rz - 26, scale=4.5, yaw_deg=0, col_name=col_r, add_col_box=(3.8, 3.8, 9.0))
    place_cc0("ruins_tower_small.glb", rx + 26, rz + 26, scale=4.5, yaw_deg=0, col_name=col_r, add_col_box=(3.8, 3.8, 9.0))
    for dx, dz, k in [(-34, 14, "fluffy_oak_a"), (32, -18, "fluffy_blossom"), (-10, 36, "fluffy_oak_b"), (16, -34, "fluffy_oak_a")]:
        place_fluffy(k, rx + dx, rz + dz, scale=1.55, yaw_deg=dx * 11, col_name=col_r, trunk_col=True)

    # --- POI 7: LAGO AZUL (-25, -40) + 3 BRIDGES + CENTRAL ISLAND ---
    col_l = "POI_07_LagoAzul"
    place_cc0("village_gazebo.glb", -22, -16, scale=6.8, yaw_deg=15, col_name=col_l, add_col_cyl=(3.5, 6.8))
    place_fluffy("fluffy_blossom", -36, -24, scale=1.5, yaw_deg=30, col_name=col_l, trunk_col=True)
    place_fluffy("fluffy_oak_a", -8, -28, scale=1.6, yaw_deg=120, col_name=col_l, trunk_col=True)
    place_fluffy("fluffy_oak_b", -12, -2, scale=1.45, yaw_deg=220, col_name=col_l, trunk_col=True)
    for dx, dz, sc in [(-18, 2, 1.8), (18, -3, 2.0), (2, 17, 1.6)]:
        place_cc0("rock_1.glb", -22 + dx, -16 + dz, scale=sc, yaw_deg=dx * 9, col_name=col_l, add_col_cyl=(1.5 * sc, 1.3 * sc))
    build_bridge("Bridge_NW", -175.0, -165.0, yaw_deg=42.0, span=50.0, width=10.2)
    build_bridge("Bridge_NE", 68.0, -208.0, yaw_deg=-18.0, span=48.0, width=10.2)
    build_bridge("Bridge_SW", -148.0, 192.0, yaw_deg=-26.0, span=52.0, width=10.2)
    place_cc0("ship_boat.glb", 35, 32, scale=11.0, yaw_deg=40, y_offset=0.0 - sample_h(35, 32), col_name=col_l, sink=0.0)

    # --- POI 8: FLORESTA (-345, 130) — grand fluffy multi-species canopy! ---
    col_f = "POI_08_Floresta"
    place_cc0("farm_small_barn.glb", -338, 128, scale=2.2, yaw_deg=24, col_name=col_f, add_col_box=(13.2, 13.6, 10.6))
    place_cc0("prop_tent.glb", -318, 142, scale=0.28, yaw_deg=-40, col_name=col_f, add_col_box=(4.0, 6.8, 2.8))
    place_cc0("prop_wood_log.glb", -326, 118, scale=1.45, yaw_deg=18, col_name=col_f, add_col_box=(5.4, 1.6, 1.6))

    placed_fl = 0
    for _ in range(700):
        if placed_fl >= 230: break
        tx, tz = rng.uniform(-525, -175), rng.uniform(-20, 295)
        if math.hypot(tx + 345, tz - 130) > 205 or math.hypot(tx + 335, tz - 130) < 28: continue
        ev = evaluate_terrain(np.array([tx]), np.array([tz]))
        if ev["h"][0] < 3.2 or ev["road"][0] > 0.22 or ev["inland_water"][0] > 0.08: continue
        r = rng.random()
        if r < 0.55:
            key = rng.choice(["fluffy_oak_a", "fluffy_oak_b"])
            place_fluffy(key, tx, tz, scale=rng.uniform(1.35, 2.25), yaw_deg=rng.uniform(0, 360), col_name=col_f, trunk_col=True)
        elif r < 0.63:
            place_fluffy("fluffy_blossom", tx, tz, scale=rng.uniform(1.25, 1.85), yaw_deg=rng.uniform(0, 360), col_name=col_f, trunk_col=True)
        else:
            fn = rng.choice(["tree_simple_1.glb", "tree_simple_2.glb", "tree_simple_3.glb", "tree_simple_4.glb"])
            place_cc0(fn, tx, tz, scale=rng.uniform(2.3, 3.4), yaw_deg=rng.uniform(0, 360), col_name=col_f, add_col_cyl=(0.58, 7.0))
        if rng.random() < 0.20:
            place_cc0(rng.choice(["rock_1.glb", "rock_2.glb"]), tx + rng.uniform(-6, 6), tz + rng.uniform(-6, 6),
                      scale=rng.uniform(1.6, 2.8), yaw_deg=rng.uniform(0, 360), col_name=col_f, add_col_cyl=(1.9, 1.9))
        placed_fl += 1

    # --- POI 9: PRAIA (-460, 310) ---
    col_pr = "POI_09_Praia"
    for idx, (px, pz) in enumerate([
        (-495, 255), (-485, 275), (-470, 292), (-452, 312), (-435, 330),
        (-415, 348), (-395, 360), (-478, 325), (-442, 285), (-420, 315),
        (-515, 232), (-525, 208), (-375, 375), (-355, 392),
    ]):
        if sample_h(px, pz) > 0.6:
            build_palm_tree(f"Praia_Palm_{idx}", px, pz, height=rng.uniform(12.0, 17.5), yaw_deg=rng.uniform(0, 360), col=col_pr)
    add_box("Praia_Dock-col", to_bl(-498, 1.4, 342), (36.0, 6.4, 0.55), rot=(0, 0, math.radians(-35)), mat=m_pier, col=col_pr)
    place_cc0("ship_boat.glb", -518, 355, scale=12.0, yaw_deg=35, y_offset=0.0 - sample_h(-518, 355), col_name=col_pr, sink=0.0)
    place_cc0("ship_boat_sail.glb", -482, 378, scale=10.5, yaw_deg=-25, y_offset=0.0 - sample_h(-482, 378), col_name=col_pr, sink=0.0)
    place_cc0("ship_lifeboat.glb", -465, 335, scale=8.0, yaw_deg=60, col_name=col_pr)
    place_cc0("village_gazebo.glb", -445, 305, scale=5.5, yaw_deg=30, col_name=col_pr, add_col_cyl=(2.8, 5.5))
    place_cc0("prop_tent.glb", -428, 290, scale=0.26, yaw_deg=-20, col_name=col_pr, add_col_box=(3.8, 6.4, 2.6))
    for rx_, rz_, sc in [(-520, 275, 3.0), (-465, 355, 2.6), (-395, 385, 3.2)]:
        place_cc0("rock_2.glb", rx_, rz_, scale=sc, yaw_deg=rx_ * 5, col_name=col_pr, add_col_cyl=(1.4 * sc, 1.2 * sc))

    # --- POI 10: CAMPO ABERTO (95, 255) — tactical cover every <= 22m + vibrant wildflower beds! ---
    col_ca = "POI_10_CampoAberto"
    for gx_c in range(-75, 265, 36):
        for gz_c in range(135, 385, 36):
            jx, jz = gx_c + rng.uniform(-9, 9), gz_c + rng.uniform(-9, 9)
            ev = evaluate_terrain(np.array([jx]), np.array([jz]))
            if ev["h"][0] < 3.0 or ev["inland_water"][0] > 0.1 or ev["road"][0] > 0.35 or ev["crop"][0] > 0.2: continue
            pick = rng.random()
            if pick < 0.30:
                sc = rng.uniform(1.7, 2.9)
                place_cc0(rng.choice(["rock_1.glb", "rock_2.glb", "rock_3.glb"]), jx, jz, scale=sc, yaw_deg=rng.uniform(0, 360), col_name=col_ca, add_col_cyl=(1.4 * sc, 1.5 * sc))
            elif pick < 0.56:
                place_cc0("village_hay.glb", jx, jz, scale=11.5, yaw_deg=rng.uniform(0, 180), col_name=col_ca, add_col_box=(1.4, 1.4, 2.0))
                place_cc0("village_hay.glb", jx + 2.3, jz + 1.0, scale=11.0, yaw_deg=rng.uniform(0, 180), col_name=col_ca, add_col_box=(1.4, 1.4, 1.9))
            elif pick < 0.74:
                place_cc0("farm_fence.glb", jx, jz, scale=1.55, yaw_deg=rng.uniform(0, 180), col_name=col_ca, add_col_box=(9.0, 0.5, 1.7))
            elif pick < 0.90:
                k = rng.choice(["fluffy_oak_a", "fluffy_oak_b", "fluffy_blossom"])
                place_fluffy(k, jx, jz, scale=rng.uniform(1.3, 1.9), yaw_deg=rng.uniform(0, 360), col_name=col_ca, trunk_col=True)
            else:
                place_cc0(rng.choice(["car_normal_1.glb", "car_suv.glb"]), jx, jz, scale=1.18, yaw_deg=rng.uniform(0, 360), col_name=col_ca, add_col_box=(2.4, 4.9, 1.8))

    # --- POI 11: FAZENDA ABANDONADA (410, 170) ---
    col_fz = "POI_11_FazendaAbandonada"
    place_cc0("farm_big_barn.glb", 435, 140, scale=3.2, yaw_deg=-15, col_name=col_fz, add_col_box=(24.5, 26.0, 24.5))
    place_cc0("farm_silo.glb", 468, 132, scale=2.8, yaw_deg=0, col_name=col_fz, add_col_cyl=(5.1, 25.0))
    place_cc0("farm_barn.glb", 355, 258, scale=2.7, yaw_deg=12, col_name=col_fz, add_col_box=(20.5, 22.0, 16.0))
    place_cc0("farm_open_barn.glb", 478, 195, scale=2.4, yaw_deg=78, col_name=col_fz, add_col_box=(13.6, 14.6, 11.2))
    place_cc0("farm_windmill.glb", 398, 225, scale=2.4, yaw_deg=30, col_name=col_fz, add_col_cyl=(3.5, 26.0))
    place_cc0("farm_coop.glb", 412, 185, scale=2.4, yaw_deg=5, col_name=col_fz, add_col_box=(5.6, 5.0, 4.4))
    place_cc0("farm_well.glb", 405, 155, scale=2.4, yaw_deg=0, col_name=col_fz, add_col_cyl=(1.6, 4.5))
    place_cc0("village_cart.glb", 418, 165, scale=3.8, yaw_deg=42, col_name=col_fz, add_col_box=(1.9, 3.6, 3.0))
    place_cc0("car_normal_1.glb", 455, 175, scale=1.18, yaw_deg=-65, col_name=col_fz, add_col_box=(2.2, 4.9, 1.5))
    for hx, hz in [(385, 150), (392, 154), (398, 245), (430, 265), (438, 270), (320, 245), (490, 235), (498, 242)]:
        place_cc0("village_hay.glb", hx, hz, scale=11.5, yaw_deg=hx * 7, col_name=col_fz, add_col_box=(1.4, 1.4, 2.0))
    for fx in range(290, 385, 12):
        place_cc0("farm_fence.glb", fx, 112, scale=1.8, yaw_deg=0, col_name=col_fz, add_col_box=(10.5, 0.5, 1.8))
        place_cc0("farm_fence.glb", fx, 228, scale=1.8, yaw_deg=0, col_name=col_fz, add_col_box=(10.5, 0.5, 1.8))

    # --- POI 12: AVIÃO CAÍDO ---
    build_aviao_caido()

    # --- DENSE 3D WILDFLOWER BEDS & GRASS TUFTS (Fire on Water signature look!) ---
    col_flw = "02_Wildflowers"
    f_keys = ["flowers_purple", "flowers_pink", "flowers_gold", "flowers_teal"]
    for fx, fz, fr, cid in FLOWER_ZONES:
        fk = f_keys[cid]
        for _ in range(18):
            a, r_ = rng.uniform(0, math.tau), fr * math.sqrt(rng.uniform(0.02, 0.88))
            px, pz = fx + math.cos(a) * r_, fz + math.sin(a) * r_
            ev = evaluate_terrain(np.array([px]), np.array([pz]))
            if ev["h"][0] > 2.0 and ev["road"][0] < 0.25 and ev["inland_water"][0] < 0.05:
                place_fluffy(fk, px, pz, scale=rng.uniform(1.05, 1.55), yaw_deg=rng.uniform(0, 360), col_name=col_flw, trunk_col=False)

    # --- ISLAND-WIDE FLUFFY TREES, BLOSSOM ACCENTS & TIERED NE MOUNTAIN PINES ---
    col_nat = "02_Nature_Scatter"
    poi_keepouts = [
        (-545, -275, 78), (-375, -120, 95), (-105, -365, 72), (195, -395, 72),
        (475, -305, 62), (315, -110, 74), (-460, 310, 68), (-185, 485, 58),
        (410, 170, 98), (95, 255, 125), (-345, 130, 175),
    ]
    placed_nat = 0
    for _ in range(1600):
        if placed_nat >= 310: break
        tx, tz = rng.uniform(-630, 630), rng.uniform(-610, 630)
        if any(math.hypot(tx - px, tz - pz) < pr for px, pz, pr in poi_keepouts): continue
        ev = evaluate_terrain(np.array([tx]), np.array([tz]))
        if ev["h"][0] < 3.6 or ev["road"][0] > 0.20 or ev["inland_water"][0] > 0.08 or ev["crop"][0] > 0.15: continue
        if ev["mountain"][0] > 0.35 or (tx > 80 and tz < -220):
            # Tiered pines on the NE mountain slopes!
            place_fluffy("tiered_pine", tx, tz, scale=rng.uniform(1.3, 2.2), yaw_deg=rng.uniform(0, 360), col_name=col_nat, trunk_col=True)
        else:
            r = rng.random()
            if r < 0.62:
                place_fluffy(rng.choice(["fluffy_oak_a", "fluffy_oak_b"]), tx, tz, scale=rng.uniform(1.3, 2.2), yaw_deg=rng.uniform(0, 360), col_name=col_nat, trunk_col=True)
            elif r < 0.72:
                place_fluffy("fluffy_blossom", tx, tz, scale=rng.uniform(1.25, 1.85), yaw_deg=rng.uniform(0, 360), col_name=col_nat, trunk_col=True)
            else:
                fn = rng.choice(["tree_simple_1.glb", "tree_simple_2.glb", "tree_simple_3.glb", "tree_simple_4.glb"])
                place_cc0(fn, tx, tz, scale=rng.uniform(2.3, 3.4), yaw_deg=rng.uniform(0, 360), col_name=col_nat, add_col_cyl=(0.58, 7.0))
        if rng.random() < 0.22:
            place_cc0(rng.choice(["rock_1.glb", "rock_2.glb", "rock_3.glb"]), tx + rng.uniform(-8, 8), tz + rng.uniform(-8, 8),
                      scale=rng.uniform(1.8, 3.2), yaw_deg=rng.uniform(0, 360), col_name=col_nat, add_col_cyl=(2.2, 2.2))
        placed_nat += 1
    print(f"  Placed {placed_fl} Floresta trees + {placed_nat} island-wide trees + wildflower beds ({INST_COUNTER} instances).")


# ============================================================================
# 9. COMPUTE 29 GROUND-SAMPLED TEAM SPAWNS + EXPORT + RENDER 5 PREVIEWS
# ============================================================================

def compute_spawns():
    raw = [
        ("Spawn_LagoAzul_N", "LAGO AZUL", -22, -16),
        ("Spawn_LagoAzul_E", "LAGO AZUL", 118, -32),
        ("Spawn_LagoAzul_S", "LAGO AZUL", -18, 128),
        ("Spawn_PortoVelho_N", "PORTO VELHO", -455, -295),
        ("Spawn_PortoVelho_S", "PORTO VELHO", -455, -210),
        ("Spawn_Vila_W", "VILA ABANDONADA", -445, -135),
        ("Spawn_Vila_E", "VILA ABANDONADA", -295, -85),
        ("Spawn_Vila_N", "VILA ABANDONADA", -360, -210),
        ("Spawn_Galpao_W", "GALPÃO VELHO", -165, -350),
        ("Spawn_Galpao_E", "GALPÃO VELHO", -35, -370),
        ("Spawn_Mina_W", "MINA ABANDONADA", 135, -375),
        ("Spawn_Mina_E", "MINA ABANDONADA", 265, -370),
        ("Spawn_Torre_W", "TORRE CAÍDA", 415, -315),
        ("Spawn_Torre_S", "TORRE CAÍDA", 485, -225),
        ("Spawn_Ruinas_W", "RUÍNAS", 232, -105),
        ("Spawn_Ruinas_E", "RUÍNAS", 398, -105),
        ("Spawn_Ruinas_S", "RUÍNAS", 315, -22),
        ("Spawn_Floresta_N", "FLORESTA", -355, 45),
        ("Spawn_Floresta_W", "FLORESTA", -435, 145),
        ("Spawn_Floresta_E", "FLORESTA", -245, 145),
        ("Spawn_Praia_W", "PRAIA", -465, 295),
        ("Spawn_Praia_E", "PRAIA", -385, 345),
        ("Spawn_Campo_W", "CAMPO ABERTO", 25, 245),
        ("Spawn_Campo_E", "CAMPO ABERTO", 165, 255),
        ("Spawn_Campo_S", "CAMPO ABERTO", 95, 365),
        ("Spawn_Fazenda_N", "FAZENDA ABANDONADA", 410, 88),
        ("Spawn_Fazenda_S", "FAZENDA ABANDONADA", 405, 275),
        ("Spawn_Aviao_N", "AVIÃO CAÍDO", -185, 415),
        ("Spawn_Aviao_S", "AVIÃO CAÍDO", -145, 545),
    ]
    spawns = [{"name": n, "poi": p, "team": i, "x": round(float(x), 2), "y": round(float(max(1.5, sample_h(x, z)) + 1.0), 2), "z": round(float(z), 2)}
              for i, (n, p, x, z) in enumerate(raw, 1)]
    min_d = min(math.hypot(spawns[i]["x"] - spawns[j]["x"], spawns[i]["z"] - spawns[j]["z"])
                for i in range(len(spawns)) for j in range(i + 1, len(spawns)))
    print(f"  Computed {len(spawns)} team spawns (min distance = {min_d:.1f} m)")
    with open(SPAWNS_JSON, "w") as f:
        json.dump(spawns, f, indent=2)

def export_and_render():
    print("[4/6] Saving .blend and exporting ilha_verde_1600m.glb...")
    bpy.ops.wm.save_as_mainfile(filepath=OUT_BLEND)
    bpy.ops.object.select_all(action='DESELECT')
    for o in bpy.context.scene.objects:
        if o.type in ('MESH', 'EMPTY'):
            o.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=OUT_GLB, export_format='GLB', use_selection=True,
        export_yup=True, export_apply=False, export_materials='EXPORT',
        export_image_format='AUTO', export_lights=False, export_cameras=False,
    )
    print(f"  Exported GLB: {OUT_GLB} ({os.path.getsize(OUT_GLB)/1024/1024:.2f} MB)")

    cc = bpy.data.collections.get("99_Colliders")
    if cc:
        cc.hide_render = True; cc.hide_viewport = True

    print("[5/6] Rendering 5 painterly Cycles previews...")
    cam_d = bpy.data.cameras.new("PreviewCam"); cam_d.clip_start = 0.5; cam_d.clip_end = 5000.0
    cam_o = bpy.data.objects.new("PreviewCam", cam_d)
    bpy.context.scene.collection.objects.link(cam_o)
    bpy.context.scene.camera = cam_o

    def look_at(cg, tg, lens=32.0):
        c, t = Vector(to_bl(*cg)), Vector(to_bl(*tg))
        cam_o.location = c; cam_d.lens = lens
        cam_o.rotation_euler = (t - c).to_track_quat('-Z', 'Y').to_euler()

    shots = [
        ("ilha_verde_v2_aerial.png", (0.0, 1180.0, 820.0), (0.0, 0.0, 10.0), 26.0),
        ("ilha_verde_v2_lago_azul.png", (-210.0, 130.0, 195.0), (-15.0, 5.0, -35.0), 34.0),
        ("ilha_verde_v2_aviao_fazenda.png", (-265.0, 88.0, 615.0), (-60.0, 12.0, 395.0), 28.0),
        ("ilha_verde_v2_porto_praia.png", (-790.0, 175.0, 110.0), (-455.0, 8.0, -80.0), 30.0),
        ("ilha_verde_v2_ground_view.png", (42.0, sample_h(42, 238) + 3.6, 238.0), (145.0, sample_h(145, 220) + 10.0, 220.0), 28.0),
    ]
    for fn, cg, tg, lens in shots:
        look_at(cg, tg, lens)
        p = os.path.join(PREVIEWS_DIR, fn)
        bpy.context.scene.render.filepath = p
        bpy.ops.render.render(write_still=True)
        print(f"  Rendered {fn} ({os.path.getsize(p)/1024:.0f} KB)")
    print("[6/6] ALL DONE!")

if __name__ == "__main__":
    generate_terrain_texture_2k(OUT_TEX)
    reset_scene()
    build_terrain_and_water()
    populate_all_pois()
    compute_spawns()
    export_and_render()
