#!/usr/bin/env python3
"""
Neo Royale — Complete 800x800m Ilha Verde 3D Battle Royale Map Builder (Blender 4.2 LTS -> Godot 4)
Builds all 12 official POIs from mapa-ilha-verde-oficial.webp with Fortnite-inspired stylized
cartoon low-poly aesthetics, strict anti-cheat/collision/Jetpack metrics, and exports:
  1. Stylized colored GLB with Godot '-col' collision meshes: assets/maps/ilha_verde_800m.glb
  2. 3 vibrant sunny Cycles previews: previews/ilha_verde_*.png
  3. Neutral gray clay blockout GLB: design/ilha_verde_800m_blockout.glb
  4. 2 crisp gray blockout photos: design/ilha_verde_blockout_*.png
"""

import bpy
import bmesh
import math
import random
import os
from mathutils import Vector, Matrix, Euler

random.seed(42)

BASE_DIR = "/workspace/neo-royale-godot"
os.makedirs(f"{BASE_DIR}/assets/maps", exist_ok=True)
os.makedirs(f"{BASE_DIR}/previews", exist_ok=True)
os.makedirs(f"{BASE_DIR}/design", exist_ok=True)

# ---------------------------------------------------------------------------
# 1. CLEAR SCENE
# ---------------------------------------------------------------------------
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
collection = scene.collection

# ---------------------------------------------------------------------------
# 2. STYLIZED FORTNITE-INSPIRED SHARED MATERIALS
# ---------------------------------------------------------------------------
def make_mat(name, color, roughness=0.78, metallic=0.0, emission=None, emission_strength=0.0, alpha=1.0):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if emission is not None and emission_strength > 0.0:
        if "Emission Color" in bsdf.inputs:
            bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
            bsdf.inputs["Emission Strength"].default_value = emission_strength
    if alpha < 1.0:
        bsdf.inputs["Alpha"].default_value = alpha
        mat.blend_method = 'BLEND' if hasattr(mat, 'blend_method') else 'HASHED'
    return mat

MATS = {
    # Terrain & Nature
    "grass_lush":    make_mat("Mat_Grass_Lush",    (0.11, 0.44, 0.05), roughness=0.86),
    "grass_light":   make_mat("Mat_Grass_Light",   (0.21, 0.54, 0.07), roughness=0.85),
    "grass_forest":  make_mat("Mat_Grass_Forest",  (0.06, 0.28, 0.04), roughness=0.88),
    "sand":          make_mat("Mat_Sand",          (0.76, 0.60, 0.24), roughness=0.90),
    "road":          make_mat("Mat_Road",          (0.52, 0.36, 0.16), roughness=0.92),
    "rock_cliff":    make_mat("Mat_Rock_Cliff",    (0.26, 0.29, 0.33), roughness=0.86),
    "rock_dark":     make_mat("Mat_Rock_Dark",     (0.18, 0.20, 0.24), roughness=0.88),
    "lakebed":       make_mat("Mat_LakeBed",       (0.22, 0.58, 0.58), roughness=0.85),
    "farmland":      make_mat("Mat_Farmland",      (0.46, 0.31, 0.16), roughness=0.92),

    # Water
    "ocean":         make_mat("Mat_Ocean",         (0.008, 0.22, 0.58), roughness=0.18, metallic=0.05),
    "lake":          make_mat("Mat_Lake",          (0.02, 0.52, 0.66), roughness=0.14, metallic=0.05),

    # Foliage
    "leaf_bright":   make_mat("Mat_Leaf_Bright",   (0.12, 0.48, 0.06), roughness=0.78),
    "leaf_mid":      make_mat("Mat_Leaf_Mid",      (0.06, 0.34, 0.05), roughness=0.80),
    "leaf_pine":     make_mat("Mat_Leaf_Pine",     (0.03, 0.22, 0.05), roughness=0.82),
    "leaf_palm":     make_mat("Mat_Leaf_Palm",     (0.26, 0.62, 0.18), roughness=0.76),
    "trunk":         make_mat("Mat_Trunk",         (0.36, 0.22, 0.11), roughness=0.90),

    # Architecture
    "wood_warm":     make_mat("Mat_Wood_Warm",     (0.56, 0.36, 0.18), roughness=0.82),
    "wood_dark":     make_mat("Mat_Wood_Dark",     (0.34, 0.21, 0.11), roughness=0.86),
    "roof_red":      make_mat("Mat_Roof_Red",      (0.68, 0.09, 0.06), roughness=0.68),
    "roof_orange":   make_mat("Mat_Roof_Orange",   (0.84, 0.36, 0.14), roughness=0.70),
    "roof_blue":     make_mat("Mat_Roof_Blue",     (0.18, 0.38, 0.62), roughness=0.68),
    "wall_cream":    make_mat("Mat_Wall_Cream",    (0.88, 0.82, 0.70), roughness=0.82),
    "wall_peach":    make_mat("Mat_Wall_Peach",    (0.88, 0.70, 0.56), roughness=0.82),
    "wall_mint":     make_mat("Mat_Wall_Mint",     (0.70, 0.84, 0.78), roughness=0.82),
    "wall_white":    make_mat("Mat_Wall_White",    (0.90, 0.90, 0.88), roughness=0.78),
    "barn_red":      make_mat("Mat_Barn_Red",      (0.64, 0.07, 0.06), roughness=0.74),
    "stone_ruin":    make_mat("Mat_Stone_Ruin",    (0.60, 0.59, 0.54), roughness=0.88),
    "concrete":      make_mat("Mat_Concrete",      (0.66, 0.67, 0.68), roughness=0.84),

    # Metal, Props & Accents
    "metal_gray":    make_mat("Mat_Metal_Gray",    (0.56, 0.60, 0.65), roughness=0.42, metallic=0.65),
    "metal_dark":    make_mat("Mat_Metal_Dark",    (0.24, 0.27, 0.31), roughness=0.48, metallic=0.70),
    "tower_red":     make_mat("Mat_Tower_Red",     (0.82, 0.20, 0.16), roughness=0.46, metallic=0.45),
    "plane_body":    make_mat("Mat_Plane_Body",    (0.80, 0.82, 0.84), roughness=0.40, metallic=0.45),
    "plane_stripe":  make_mat("Mat_Plane_Stripe",  (0.82, 0.16, 0.16), roughness=0.42, metallic=0.20),
    "crate_wood":    make_mat("Mat_Crate_Wood",    (0.66, 0.46, 0.22), roughness=0.82),
    "container_blue":make_mat("Mat_Cont_Blue",     (0.14, 0.42, 0.72), roughness=0.55, metallic=0.35),
    "container_red": make_mat("Mat_Cont_Red",      (0.76, 0.18, 0.18), roughness=0.55, metallic=0.35),
    "container_teal":make_mat("Mat_Cont_Teal",     (0.12, 0.58, 0.56), roughness=0.55, metallic=0.35),
    "container_yel": make_mat("Mat_Cont_Yellow",   (0.86, 0.66, 0.14), roughness=0.55, metallic=0.30),
    "wheat_gold":    make_mat("Mat_Wheat_Gold",    (0.74, 0.54, 0.08), roughness=0.82),
    "crystal_cyan":  make_mat("Mat_Crystal_Cyan",  (0.16, 0.88, 0.96), roughness=0.18, metallic=0.10,
                              emission=(0.18, 0.90, 1.0), emission_strength=2.6),
    "crystal_violet":make_mat("Mat_Crystal_Violet",(0.62, 0.28, 0.96), roughness=0.20, metallic=0.10,
                              emission=(0.68, 0.30, 1.0), emission_strength=2.2),
    "window_dark":   make_mat("Mat_Window_Dark",   (0.12, 0.20, 0.28), roughness=0.22, metallic=0.25),
}

# ---------------------------------------------------------------------------
# 3. ISLAND HEIGHTMAP, RIVERS, ROADS & POI PADS (800x800m)
# ---------------------------------------------------------------------------
def smoothstep(edge0, edge1, x):
    t = max(0.0, min(1.0, (x - edge0) / (edge1 - edge0)))
    return t * t * (3.0 - 2.0 * t)

def dist_to_segment(px, py, ax, ay, bx, by):
    vx, vy = bx - ax, by - ay
    wx, wy = px - ax, py - ay
    c1 = vx * wx + vy * wy
    if c1 <= 0.0:
        return math.hypot(px - ax, py - ay)
    c2 = vx * vx + vy * vy
    if c2 <= c1:
        return math.hypot(px - bx, py - by)
    b = c1 / c2
    return math.hypot(px - (ax + b * vx), py - (ay + b * vy))

def dist_to_polyline(px, py, pts):
    best = 1e9
    for i in range(len(pts) - 1):
        d = dist_to_segment(px, py, pts[i][0], pts[i][1], pts[i+1][0], pts[i+1][1])
        if d < best:
            best = d
    return best

# River paths radiating from Lago Azul (0, 10)
RIVER_NW = [(0, 20), (-35, 55), (-78, 86), (-120, 118), (-160, 155), (-220, 185)]
RIVER_SW = [(-8, -18), (-32, -55), (-58, -95), (-82, -135), (-115, -180), (-155, -225), (-195, -275)]
RIVER_E  = [(30, 6), (62, -2), (96, -6)]

# Road network connecting all 12 POIs (matching official map dirt roads)
ROADS = [
    # Central loop around Lago Azul
    [(-110, 60), (-78, 86), (-20, 96), (48, 85), (105, 45), (115, -35), (60, -85), (-10, -95), (-72, -110), (-115, -40), (-110, 60)],
    # NW to Porto Velho & Vila Abandonada
    [(-110, 60), (-195, 90), (-250, 140), (-290, 175)],
    # North to Galpão Velho & Mina Abandonada
    [(-20, 96), (-55, 165), (-55, 215)],
    [(48, 85), (85, 155), (105, 200)],
    # NE to Torre Caída
    [(105, 45), (185, 130), (255, 195)],
    # East to Ruínas & Fazenda Abandonada
    [(105, 45), (190, 80)],
    [(115, -35), (185, -65), (235, -95)],
    # South to Campo Aberto & Avião Caído
    [(60, -85), (55, -145), (-15, -210), (-75, -255)],
    [(-72, -110), (-75, -185), (-75, -255)],
    # SW to Floresta & Praia
    [(-115, -40), (-195, -85), (-250, -165), (-275, -210)],
]

# Flattened POI pads: (x, y, flat_radius, blend_radius, target_z)
POI_PADS = {
    "porto":   (-290,  175, 38, 62,  3.2),
    "vila":    (-195,   90, 52, 82,  8.5),
    "galpao":  ( -55,  215, 44, 72, 10.5),
    "mina":    ( 105,  205, 36, 65, 16.0),
    "torre":   ( 260,  200, 34, 62, 19.5),
    "ruinas":  ( 190,   80, 48, 76, 11.5),
    "floresta":(-195,  -85, 45, 78,  9.5),
    "praia":   (-275, -210, 40, 68,  2.6),
    "campo":   (  55, -145, 48, 80,  8.8),
    "fazenda": ( 235,  -95, 56, 86,  9.8),
    "aviao":   ( -75, -255, 46, 76,  8.2),
}

def island_mask(x, y):
    """Organic silhouette matching mapa-ilha-verde-oficial.webp."""
    angle = math.atan2(y, x)
    # Base radius ~345m with organic lobes matching the official map shape
    r_base = 342.0
    # Slight lobes: NE headland, SE cape, S peninsula (Avião), NW harbor indentation, SW beach cove
    r_mod = (
        18.0 * math.cos(2.0 * angle - 0.6)
        + 24.0 * math.sin(3.0 * angle + 0.4)
        + 14.0 * math.cos(5.0 * angle - 1.1)
        + 9.0  * math.sin(7.0 * angle + 0.7)
    )
    # Indent slightly at Porto Velho bay (West-NW) & Praia cove (SW)
    d_porto_bay = math.hypot(x + 345, y - 165)
    d_praia_bay = math.hypot(x + 325, y + 210)
    r_eff = r_base + r_mod
    dist = math.hypot(x * 0.96, y * 1.02)
    # Push out S peninsula for Avião Caído
    if y < -180 and -160 < x < 40:
        dist -= 26.0 * smoothstep(-180, -300, y)
    # Push out NE for Torre Caída
    if x > 180 and y > 120:
        dist -= 16.0
    if d_porto_bay < 75:
        dist += 22.0 * (1.0 - d_porto_bay / 75.0)
    if d_praia_bay < 80:
        dist += 16.0 * (1.0 - d_praia_bay / 80.0)
    return 1.0 - smoothstep(r_eff - 65.0, r_eff + 22.0, dist)

def get_height(x, y):
    m = island_mask(x, y)
    if m <= 0.001:
        return -4.5

    # Rolling stylized hills (smooth low-frequency fBM)
    h = 8.5
    h += 3.2 * math.sin(x * 0.011 + 0.5) * math.cos(y * 0.011 - 0.3)
    h += 1.8 * math.sin(x * 0.023 - y * 0.017)
    h += 0.9 * math.cos((x + y) * 0.032)

    # Northern rocky mountain massif behind Mina Abandonada (X=105, Y=265)
    d_mtn = math.hypot((x - 105) * 0.85, (y - 265) * 1.1)
    if d_mtn < 130.0:
        h += 28.0 * (1.0 - smoothstep(18.0, 130.0, d_mtn))

    # NE Hilltop for Torre Caída (X=260, Y=200)
    d_torre = math.hypot(x - 260, y - 200)
    if d_torre < 110.0:
        h += 11.5 * (1.0 - smoothstep(25.0, 110.0, d_torre))

    # Gentle northern ridge near Galpão Velho
    d_nw_hill = math.hypot(x + 150, y - 260)
    if d_nw_hill < 95.0:
        h += 9.0 * (1.0 - smoothstep(15.0, 95.0, d_nw_hill))

    # Blend flattened POI pads
    for name, (px, py, r_flat, r_blend, tz) in POI_PADS.items():
        d = math.hypot(x - px, y - py)
        if d < r_blend:
            w = 1.0 - smoothstep(r_flat, r_blend, d)
            h = h * (1.0 - w) + tz * w

    # Carve Lago Azul central lake (centered around (0, 10), radius ~54m)
    # Plus central grassy island at (-10, 22, r=14m)
    d_lake = math.hypot((x - 2) * 0.92, (y - 10) * 1.08)
    d_isle = math.hypot(x + 10, y - 22)
    lake_depth = 1.0 - smoothstep(38.0, 62.0, d_lake)
    if lake_depth > 0.0:
        isle_w = 1.0 - smoothstep(10.0, 18.0, d_isle)
        lake_t = lake_depth * (1.0 - isle_w)
        h = h * (1.0 - lake_t) + (-1.2) * lake_t
        if isle_w > 0.0:
            h = h * (1.0 - isle_w) + 5.0 * isle_w

    # Carve 3 rivers from Lago Azul
    for rpath, rw in [(RIVER_NW, 11.0), (RIVER_SW, 12.0), (RIVER_E, 9.0)]:
        dr = dist_to_polyline(x, y, rpath)
        if dr < rw + 12.0:
            rw_t = 1.0 - smoothstep(rw * 0.55, rw + 12.0, dr)
            h = h * (1.0 - rw_t) + (-0.8) * rw_t

    # Apply coastline drop into ocean (-4.5m seabed)
    h = -4.5 * (1.0 - m) + h * m
    return h

def is_on_road(x, y):
    for r in ROADS:
        if dist_to_polyline(x, y, r) < 5.5:
            return True
    return False

# ---------------------------------------------------------------------------
# 4. MESH HELPERS (BMESH -> CLEAN GODOT OBJECTS)
# ---------------------------------------------------------------------------
def create_mesh_obj(name, bm, mat_list, location=(0, 0, 0), rotation=(0, 0, 0)):
    mesh = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()
    for m in mat_list:
        mesh.materials.append(m)
    obj = bpy.data.objects.new(name, mesh)
    obj.location = location
    obj.rotation_euler = rotation
    collection.objects.link(obj)
    return obj

def add_box(bm, center, size, rot_z=0.0, rot_x=0.0, rot_y=0.0, mat_idx=0):
    mat = (
        Matrix.Translation(Vector(center))
        @ Euler((rot_x, rot_y, rot_z), 'XYZ').to_matrix().to_4x4()
        @ Matrix.Diagonal((size[0], size[1], size[2], 1.0))
    )
    ret = bmesh.ops.create_cube(bm, size=1.0, matrix=mat)
    verts = set(ret["verts"])
    for f in bm.faces:
        if all(v in verts for v in f.verts):
            f.material_index = mat_idx

def add_cyl(bm, center, r_bot, r_top, depth, segs=12, rot=(0, 0, 0), mat_idx=0):
    mat = (
        Matrix.Translation(Vector(center))
        @ Euler(rot, 'XYZ').to_matrix().to_4x4()
    )
    ret = bmesh.ops.create_cone(
        bm, cap_ends=True, cap_tris=False, segments=segs,
        radius1=r_bot, radius2=r_top, depth=depth, matrix=mat
    )
    verts = set(ret["verts"])
    for f in bm.faces:
        if all(v in verts for v in f.verts):
            f.material_index = mat_idx

def add_icosphere(bm, center, radius, subdiv=1, scale=(1, 1, 1), rot=(0, 0, 0), mat_idx=0):
    mat = (
        Matrix.Translation(Vector(center))
        @ Euler(rot, 'XYZ').to_matrix().to_4x4()
        @ Matrix.Diagonal((scale[0], scale[1], scale[2], 1.0))
    )
    ret = bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=radius, matrix=mat)
    verts = set(ret["verts"])
    for f in bm.faces:
        if all(v in verts for v in f.verts):
            f.material_index = mat_idx

def add_pitched_roof(bm, center, length_x, width_y, height_z, rot_z=0.0, mat_idx=0):
    """Creates a clean triangular prism gable roof resting at center.z."""
    hx, hy = length_x * 0.5, width_y * 0.5
    local_verts = [
        Vector((-hx, -hy, 0)), Vector((hx, -hy, 0)),
        Vector((hx,  hy, 0)),  Vector((-hx, hy, 0)),
        Vector((-hx, 0, height_z)), Vector((hx, 0, height_z)),
    ]
    xform = Matrix.Translation(Vector(center)) @ Euler((0, 0, rot_z), 'XYZ').to_matrix().to_4x4()
    v = [bm.verts.new(xform @ lv) for lv in local_verts]
    faces = [
        (v[0], v[1], v[5], v[4]),  # south slope
        (v[2], v[3], v[4], v[5]),  # north slope
        (v[0], v[4], v[3]),        # west gable
        (v[1], v[2], v[5]),        # east gable
        (v[3], v[2], v[1], v[0]),  # bottom cap
    ]
    for fverts in faces:
        f = bm.faces.new(fverts)
        f.material_index = mat_idx

def add_ramp(bm, center, length_x, width_y, height_z, rot_z=0.0, mat_idx=0):
    """Wedge ramp rising along +X from z=0 to z=height_z (guaranteed <= 35 deg when length >= 1.5*height)."""
    hx, hy = length_x * 0.5, width_y * 0.5
    local_verts = [
        Vector((-hx, -hy, 0)), Vector((hx, -hy, 0)),
        Vector((hx,  hy, 0)),  Vector((-hx, hy, 0)),
        Vector((hx, -hy, height_z)), Vector((hx, hy, height_z)),
    ]
    xform = Matrix.Translation(Vector(center)) @ Euler((0, 0, rot_z), 'XYZ').to_matrix().to_4x4()
    v = [bm.verts.new(xform @ lv) for lv in local_verts]
    faces = [
        (v[0], v[1], v[4]),        # side -Y
        (v[2], v[3], v[5]),        # side +Y
        (v[1], v[2], v[5], v[4]),  # back +X
        (v[0], v[4], v[5], v[3]),  # ramp slope
        (v[3], v[2], v[1], v[0]),  # bottom
    ]
    for fverts in faces:
        f = bm.faces.new(fverts)
        f.material_index = mat_idx

# ---------------------------------------------------------------------------
# 5. BUILD TERRAIN MESH (160x160 grid over 840x840m) + WATER
# ---------------------------------------------------------------------------
print("Building 800x800m Ilha Verde terrain...")
terrain_mats = [
    MATS["grass_lush"],    # 0
    MATS["grass_light"],   # 1
    MATS["grass_forest"],  # 2
    MATS["sand"],          # 3
    MATS["road"],          # 4
    MATS["rock_cliff"],    # 5
    MATS["lakebed"],       # 6
    MATS["farmland"],      # 7
]

bm_ter = bmesh.new()
GRID_N = 160
SPAN = 840.0
STEP = SPAN / GRID_N
HALF = SPAN * 0.5

verts_grid = []
for iy in range(GRID_N + 1):
    row = []
    y = -HALF + iy * STEP
    for ix in range(GRID_N + 1):
        x = -HALF + ix * STEP
        z = get_height(x, y)
        row.append(bm_ter.verts.new((x, y, z)))
    verts_grid.append(row)

bm_ter.verts.ensure_lookup_table()
for iy in range(GRID_N):
    for ix in range(GRID_N):
        v00 = verts_grid[iy][ix]
        v10 = verts_grid[iy][ix + 1]
        v11 = verts_grid[iy + 1][ix + 1]
        v01 = verts_grid[iy + 1][ix]
        f = bm_ter.faces.new((v00, v10, v11, v01))
        cx = (v00.co.x + v10.co.x + v11.co.x + v01.co.x) * 0.25
        cy = (v00.co.y + v10.co.y + v11.co.y + v01.co.y) * 0.25
        cz = (v00.co.z + v10.co.z + v11.co.z + v01.co.z) * 0.25
        # Slope check
        dz = max(v00.co.z, v10.co.z, v11.co.z, v01.co.z) - min(v00.co.z, v10.co.z, v11.co.z, v01.co.z)
        slope = dz / STEP

        d_lake = math.hypot((cx - 2) * 0.92, (cy - 10) * 1.08)
        d_mtn = math.hypot((cx - 105) * 0.85, (cy - 255) * 1.1)
        d_forest = math.hypot((cx + 195) * 0.85, (cy + 85) * 0.95)
        d_campo = math.hypot(cx - 55, cy + 145)
        d_fazenda = math.hypot(cx - 235, cy + 95)

        if cz < 1.3 and d_lake < 68.0:
            f.material_index = 6  # lakebed
        elif cz < 3.6 and island_mask(cx, cy) > 0.05:
            f.material_index = 3  # sandy beach
        elif slope > 0.62 or (d_mtn < 88.0 and cz > 15.0):
            f.material_index = 5  # rocky cliff / northern mountain
        elif is_on_road(cx, cy) and cz > 2.2:
            f.material_index = 4  # dirt road
        elif d_fazenda < 54.0 and (cx < 225 or cy < -115):
            f.material_index = 7  # farmland soil
        elif d_forest < 105.0 or (cy > 215 and cx < 15):
            f.material_index = 2  # deep forest green
        elif d_campo < 95.0:
            f.material_index = 1  # sunlit open plains green
        else:
            f.material_index = 0  # lush meadow green

create_mesh_obj("Terrain_IlhaVerde-col", bm_ter, terrain_mats)

# Ocean plane (non-colliding visual water)
bm_ocean = bmesh.new()
bmesh.ops.create_grid(bm_ocean, x_segments=8, y_segments=8, size=1100.0, matrix=Matrix.Translation((0, 0, 0.0)))
create_mesh_obj("Water_Ocean", bm_ocean, [MATS["ocean"]])

# Lago Azul + River water sheet (non-colliding, sits cleanly at Z=1.1m inside carved basins)
bm_lake = bmesh.new()
bmesh.ops.create_grid(bm_lake, x_segments=48, y_segments=48, size=290.0, matrix=Matrix.Translation((-30, -30, 1.15)))
# Remove faces outside the carved lake/river zone so water never pokes through hills
to_del = []
for f in bm_lake.faces:
    c = f.calc_center_median()
    if get_height(c.x, c.y) > 2.0 or island_mask(c.x, c.y) < 0.25:
        to_del.append(f)
bmesh.ops.delete(bm_lake, geom=to_del, context='FACES')
create_mesh_obj("Water_LagoAzul", bm_lake, [MATS["lake"]])

# ---------------------------------------------------------------------------
# 6. POI 1: LAGO AZUL — BRIDGES, CENTRAL ISLAND SHRINE & DOCK
# ---------------------------------------------------------------------------
print("Building POI 1: Lago Azul & Bridges...")
def build_bridge(bm, ax, ay, bx, by, width=7.5, deck_z=5.6):
    mx, my = (ax + bx) * 0.5, (ay + by) * 0.5
    length = math.hypot(bx - ax, by - ay)
    ang = math.atan2(by - ay, bx - ax)
    # Main sturdy deck (0.55m thick slab)
    add_box(bm, (mx, my, deck_z), (length, width, 0.55), rot_z=ang, mat_idx=0)
    # Side railings (low cover 1.05m above deck)
    for side in (-1, 1):
        ox = -math.sin(ang) * (width * 0.45) * side
        oy =  math.cos(ang) * (width * 0.45) * side
        add_box(bm, (mx + ox, my + oy, deck_z + 0.72), (length, 0.35, 0.90), rot_z=ang, mat_idx=1)
    # Support pilings down into riverbed
    for frac in (-0.36, 0.0, 0.36):
        px = mx + math.cos(ang) * (length * frac)
        py = my + math.sin(ang) * (length * frac)
        for side in (-0.38, 0.38):
            qx = px - math.sin(ang) * (width * side)
            qy = py + math.cos(ang) * (width * side)
            add_cyl(bm, (qx, qy, deck_z - 3.5), 0.42, 0.42, 7.0, segs=8, mat_idx=1)
    # Smooth end ramps down to bank ground
    for end_sign in (-1, 1):
        ex = mx + math.cos(ang) * (length * 0.5 + 3.2) * end_sign
        ey = my + math.sin(ang) * (length * 0.5 + 3.2) * end_sign
        gz = get_height(ex, ey)
        ramp_h = max(0.4, deck_z - gz)
        if ramp_h > 0.3:
            add_ramp(bm, (ex, ey, gz - 0.2), 6.8, width, ramp_h + 0.45, rot_z=(ang if end_sign == -1 else ang + math.pi), mat_idx=0)

bm_lago = bmesh.new()
# 3 iconic bridges over the 3 river branches
build_bridge(bm_lago, -94, 72, -62, 100, width=7.5, deck_z=5.6)   # NW river bridge
build_bridge(bm_lago, -92, -104, -52, -118, width=7.5, deck_z=5.5) # SW river bridge
build_bridge(bm_lago, 54, -22, 68, 16, width=7.0, deck_z=5.4)     # East stream bridge
# Central island stone shrine & wooden lakeside dock
iz = get_height(-10, 22)
add_cyl(bm_lago, (-10, 22, iz + 0.4), 3.6, 3.2, 0.8, segs=8, mat_idx=2)
add_cyl(bm_lago, (-10, 22, iz + 2.0), 0.7, 0.5, 2.8, segs=8, mat_idx=2)
# Lakeside wooden jetty on South bank
dz = get_height(18, -32)
add_box(bm_lago, (18, -28, 2.2), (4.5, 12.0, 0.45), rot_z=0.15, mat_idx=0)
create_mesh_obj("POI_LagoAzul_Bridges-col", bm_lago, [MATS["wood_warm"], MATS["wood_dark"], MATS["stone_ruin"]])

# ---------------------------------------------------------------------------
# 7. POI 2: PORTO VELHO (West Coast: -290, 175)
# ---------------------------------------------------------------------------
print("Building POI 2: Porto Velho...")
bm_porto = bmesh.new()
pz = POI_PADS["porto"][4]
# Harbor stone quay platform
add_box(bm_porto, (-298, 175, pz - 1.5), (42, 68, 4.2), mat_idx=0)
# 3 wooden piers extending into ocean (-X)
for py_off in (-22, 0, 22):
    add_box(bm_porto, (-336, 175 + py_off, pz + 0.1), (36, 5.2, 0.50), mat_idx=1)
    for px_p in (-322, -334, -346, -352):
        for s in (-2.0, 2.0):
            add_cyl(bm_porto, (px_p, 175 + py_off + s, pz - 2.6), 0.35, 0.35, 5.6, segs=8, mat_idx=2)
# 4 docked wooden boats
for bx, by, bang in [(-332, 147, 0.15), (-346, 166, -0.1), (-338, 184, 0.25), (-328, 206, -0.2)]:
    add_box(bm_porto, (bx, by, 0.9), (9.5, 3.6, 1.5), rot_z=bang, mat_idx=1)
    add_box(bm_porto, (bx + 1.5, by, 2.2), (3.2, 2.6, 1.6), rot_z=bang, mat_idx=3)
# 2 coastal warehouses (thick 0.50m walls, wide doors, pitched red roofs)
for wx, wy in [(-285, 155), (-285, 194)]:
    wz = get_height(wx, wy)
    # Floor slab
    add_box(bm_porto, (wx, wy, wz - 0.5), (18, 13, 1.6), mat_idx=0)
    # Walls with wide 3.4m doorway on West & East ends
    add_box(bm_porto, (wx, wy - 6.2, wz + 2.6), (18, 0.55, 4.8), mat_idx=3)
    add_box(bm_porto, (wx, wy + 6.2, wz + 2.6), (18, 0.55, 4.8), mat_idx=3)
    for sx in (-8.7, 8.7):
        add_box(bm_porto, (wx + sx, wy - 4.1, wz + 2.6), (0.55, 4.2, 4.8), mat_idx=3)
        add_box(bm_porto, (wx + sx, wy + 4.1, wz + 2.6), (0.55, 4.2, 4.8), mat_idx=3)
        add_box(bm_porto, (wx + sx, wy, wz + 4.4), (0.55, 4.2, 1.2), mat_idx=3)
    add_pitched_roof(bm_porto, (wx, wy, wz + 5.0), 19.2, 14.2, 3.4, mat_idx=4)
# Colorful shipping containers (high cover 2.6m) & crates (low cover 1.1m)
containers = [
    (-306, 165, 0.0, 5), (-306, 172, 0.05, 6), (-305, 185, -0.08, 7),
    (-296, 175, 1.57, 8), (-272, 175, 0.1, 5), (-270, 184, -0.05, 6),
    (-312, 198, 0.3, 7), (-308, 148, -0.2, 8),
]
for cx, cy, cang, cmat in containers:
    cz = max(pz, get_height(cx, cy))
    add_box(bm_porto, (cx, cy, cz + 1.35), (6.4, 2.6, 2.7), rot_z=cang, mat_idx=cmat)
for crx, cry in [(-314, 174), (-300, 160), (-295, 189), (-276, 168)]:
    cz = max(pz, get_height(crx, cry))
    add_box(bm_porto, (crx, cry, cz + 0.55), (1.4, 1.4, 1.1), rot_z=0.3, mat_idx=1)
# Harbor Crane Landmark (19m tall!)
add_box(bm_porto, (-312, 157, pz + 7.5), (2.2, 2.2, 15.0), mat_idx=8)
add_box(bm_porto, (-320, 157, pz + 15.5), (18.0, 1.6, 1.6), rot_y=-0.12, mat_idx=8)
create_mesh_obj("POI_PortoVelho-col", bm_porto, [
    MATS["concrete"], MATS["wood_warm"], MATS["wood_dark"], MATS["wall_cream"], MATS["roof_red"],
    MATS["container_blue"], MATS["container_red"], MATS["container_teal"], MATS["container_yel"]
])

# ---------------------------------------------------------------------------
# 8. POI 3: VILA ABANDONADA (West-NW: -195, 90)
# ---------------------------------------------------------------------------
print("Building POI 3: Vila Abandonada...")
bm_vila = bmesh.new()
def add_village_house(bm, x, y, rot_z, w=11.0, d=9.0, wall_mat=0, roof_mat=3, two_story=False):
    z = get_height(x, y)
    h_wall = 5.4 if two_story else 3.5  # Calibrated to Jetpack: 1st floor 3.5m, 2nd roof 5.4m
    # Foundation + floor slab (extends 2m underground so never floats)
    add_box(bm, (x, y, z - 0.8), (w + 0.4, d + 0.4, 2.2), rot_z=rot_z, mat_idx=6)
    # 4 thick walls (0.48m) with wide 2.6m x 2.8m front doorway
    ca, sa = math.cos(rot_z), math.sin(rot_z)
    def local_pt(lx, ly, lz):
        return (x + lx * ca - ly * sa, y + lx * sa + ly * ca, z + lz)
    # Back wall
    add_box(bm, local_pt(0, d*0.5 - 0.24, h_wall*0.5), (w, 0.48, h_wall), rot_z=rot_z, mat_idx=wall_mat)
    # Side walls
    add_box(bm, local_pt(-w*0.5 + 0.24, 0, h_wall*0.5), (0.48, d, h_wall), rot_z=rot_z, mat_idx=wall_mat)
    add_box(bm, local_pt( w*0.5 - 0.24, 0, h_wall*0.5), (0.48, d, h_wall), rot_z=rot_z, mat_idx=wall_mat)
    # Front wall split around wide doorway (2.6m wide, 2.8m tall)
    seg_w = (w - 2.6) * 0.5
    add_box(bm, local_pt(-(1.3 + seg_w*0.5), -d*0.5 + 0.24, h_wall*0.5), (seg_w, 0.48, h_wall), rot_z=rot_z, mat_idx=wall_mat)
    add_box(bm, local_pt( (1.3 + seg_w*0.5), -d*0.5 + 0.24, h_wall*0.5), (seg_w, 0.48, h_wall), rot_z=rot_z, mat_idx=wall_mat)
    add_box(bm, local_pt(0, -d*0.5 + 0.24, 2.8 + (h_wall - 2.8)*0.5), (2.8, 0.48, h_wall - 2.8), rot_z=rot_z, mat_idx=wall_mat)
    # Balcony ledge at 3.4m on two-story houses (Jetpack 1-charge sweet spot!)
    if two_story:
        add_box(bm, local_pt(0, -d*0.5 - 1.1, 3.35), (w * 0.65, 2.2, 0.50), rot_z=rot_z, mat_idx=7)
    # Pitched roof + chimney
    add_pitched_roof(bm, (x, y, z + h_wall), w + 1.2, d + 1.2, 2.8, rot_z=rot_z, mat_idx=roof_mat)
    add_box(bm, local_pt(w*0.28, d*0.18, h_wall + 2.2), (1.1, 1.1, 2.6), rot_z=rot_z, mat_idx=6)

vila_houses = [
    (-222, 118,  0.10, 12.0, 9.5, 0, 3, True),
    (-196, 124, -0.05, 11.0, 9.0, 1, 4, False),
    (-168, 116,  0.18, 12.5, 9.5, 2, 3, True),
    (-226,  88,  1.52, 11.0, 9.0, 1, 5, False),
    (-164,  86, -1.48, 11.5, 9.0, 0, 4, False),
    (-222,  58, -0.12, 12.0, 9.0, 2, 3, True),
    (-194,  54,  0.04, 11.0, 8.8, 0, 4, False),
    (-166,  58, -0.22, 11.5, 9.0, 1, 5, False),
    (-248,  98,  0.35, 10.0, 8.5, 0, 3, False),
]
for hspec in vila_houses:
    add_village_house(bm_vila, *hspec)
# Central Village Plaza Well + low stone cover walls (1.05m) & flank crates
vz = get_height(-195, 90)
add_cyl(bm_vila, (-195, 90, vz + 0.65), 2.4, 2.4, 1.3, segs=10, mat_idx=6)
for lx, ly, lang in [(-208, 90, 1.57), (-182, 90, 1.57), (-195, 104, 0.0), (-195, 74, 0.0)]:
    lz = get_height(lx, ly)
    add_box(bm_vila, (lx, ly, lz + 0.55), (7.0, 0.55, 1.1), rot_z=lang, mat_idx=6)
create_mesh_obj("POI_VilaAbandonada-col", bm_vila, [
    MATS["wall_cream"], MATS["wall_peach"], MATS["wall_mint"],
    MATS["roof_red"], MATS["roof_orange"], MATS["roof_blue"],
    MATS["stone_ruin"], MATS["wood_warm"]
])

# ---------------------------------------------------------------------------
# 9. POI 4: GALPÃO VELHO (North: -55, 215)
# ---------------------------------------------------------------------------
print("Building POI 4: Galpão Velho...")
bm_galpao = bmesh.new()
gx, gy = -55, 215
gz = POI_PADS["galpao"][4]
# Main Iconic Red-Roofed Warehouse (44m x 22m, open hangar ends, interior catwalks + ramp)
add_box(bm_galpao, (gx, gy, gz - 0.8), (45.0, 23.0, 2.2), mat_idx=0)
# Long side walls (0.55m thick)
add_box(bm_galpao, (gx, gy - 11.0, gz + 3.0), (44.0, 0.55, 6.0), mat_idx=1)
add_box(bm_galpao, (gx, gy + 11.0, gz + 3.0), (44.0, 0.55, 6.0), mat_idx=1)
# End walls with huge 8m wide x 4.8m tall open hangar doorways
for sx in (-21.7, 21.7):
    add_box(bm_galpao, (gx + sx, gy - 7.5, gz + 3.0), (0.55, 7.0, 6.0), mat_idx=1)
    add_box(bm_galpao, (gx + sx, gy + 7.5, gz + 3.0), (0.55, 7.0, 6.0), mat_idx=1)
    add_box(bm_galpao, (gx + sx, gy, gz + 5.4), (0.55, 8.2, 1.3), mat_idx=1)
# Iconic giant red pitched roof
add_pitched_roof(bm_galpao, (gx, gy, gz + 6.0), 46.5, 24.5, 5.8, mat_idx=2)
# Interior catwalk at 3.4m + walkable 28-deg ramp up to catwalk
add_box(bm_galpao, (gx, gy + 8.5, gz + 3.4), (36.0, 3.6, 0.50), mat_idx=3)
add_ramp(bm_galpao, (gx - 12.0, gy + 8.5, gz), 7.2, 3.2, 3.4, rot_z=0.0, mat_idx=3)
# Exterior ramp up to roof eave (30 deg)
add_ramp(bm_galpao, (gx - 28.5, gy - 11.5, gz), 11.5, 3.5, 5.8, rot_z=0.0, mat_idx=3)
# 3 Auxiliary sheds & wooden crate cover
for sx, sy, sang in [(-84, 200, 0.25), (-22, 238, -0.3), (-72, 244, 0.1)]:
    sz = get_height(sx, sy)
    add_box(bm_galpao, (sx, sy, sz + 1.8), (11.0, 7.5, 3.8), rot_z=sang, mat_idx=4)
    add_pitched_roof(bm_galpao, (sx, sy, sz + 3.7), 12.0, 8.4, 2.2, rot_z=sang, mat_idx=2)
# Tall Water Tower Landmark (19m tall!)
wtx, wty = -26, 194
wtz = get_height(wtx, wty)
for lx in (-2.2, 2.2):
    for ly in (-2.2, 2.2):
        add_cyl(bm_galpao, (wtx + lx, wty + ly, wtz + 6.5), 0.35, 0.28, 13.0, segs=8, mat_idx=5)
add_cyl(bm_galpao, (wtx, wty, wtz + 15.2), 4.2, 4.2, 5.2, segs=14, mat_idx=5)
add_cyl(bm_galpao, (wtx, wty, wtz + 19.0), 4.5, 0.2, 2.6, segs=14, mat_idx=2)
# Crates cover around yard
for crx, cry in [(-55, 195), (-40, 196), (-68, 194), (-52, 234), (-36, 215)]:
    cz = get_height(crx, cry)
    add_box(bm_galpao, (crx, cry, cz + 0.65), (2.2, 1.6, 1.3), rot_z=0.4, mat_idx=4)
create_mesh_obj("POI_GalpaoVelho-col", bm_galpao, [
    MATS["concrete"], MATS["wall_cream"], MATS["roof_red"], MATS["metal_gray"], MATS["crate_wood"], MATS["metal_dark"]
])

# ---------------------------------------------------------------------------
# 10. POI 5: MINA ABANDONADA (North-NE: 105, 230) — Mountain + Crystal Cave!
# ---------------------------------------------------------------------------
print("Building POI 5: Mina Abandonada & Crystal Cave...")
bm_mina = bmesh.new()
mx, my = 105, 205
mz = POI_PADS["mina"][4]
# Walkable Crystal Mine Tunnel carved into the mountain face (Y=205..258)
# Thick closed walls (>= 1.2m) & thick closed ceiling (>= 1.4m), 11m wide x 7.5m high interior!
add_box(bm_mina, (mx, 234, mz - 0.6), (14.5, 56.0, 1.6), mat_idx=0)           # Tunnel floor slab
add_box(bm_mina, (mx - 6.8, 234, mz + 4.2), (2.4, 56.0, 9.6), mat_idx=0)      # West thick cave wall
add_box(bm_mina, (mx + 6.8, 234, mz + 4.2), (2.4, 56.0, 9.6), mat_idx=0)      # East thick cave wall
add_box(bm_mina, (mx, 234, mz + 8.8), (16.5, 56.0, 2.4), mat_idx=0)           # Thick cave ceiling
add_box(bm_mina, (mx, 261, mz + 4.2), (16.5, 2.4, 9.6), mat_idx=0)            # Closed back wall
# Rocky mountain boulders framing the mine portal
for bx, by, br in [(mx - 10, 208, 6.5), (mx + 10, 208, 6.5), (mx, 212, 7.0), (mx - 13, 224, 8.0), (mx + 13, 224, 8.0)]:
    add_icosphere(bm_mina, (bx, by, mz + br * 0.7), br, subdiv=1, scale=(1.2, 1.0, 0.9), mat_idx=0)
# Timber support arches along tunnel
for ty in (207, 216, 225, 234, 243, 252):
    add_box(bm_mina, (mx - 5.2, ty, mz + 3.6), (0.65, 0.65, 7.2), mat_idx=1)
    add_box(bm_mina, (mx + 5.2, ty, mz + 3.6), (0.65, 0.65, 7.2), mat_idx=1)
    add_box(bm_mina, (mx, ty, mz + 7.2), (11.2, 0.75, 0.75), mat_idx=1)
# Mine cart rails + 3 mining carts (low cover 1.2m)
for rx in (mx - 1.0, mx + 1.0):
    add_box(bm_mina, (rx, 224, mz + 0.15), (0.18, 54.0, 0.18), mat_idx=2)
for cy in (198, 218, 244):
    add_box(bm_mina, (mx, cy, mz + 0.85), (2.2, 3.2, 1.3), mat_idx=2)
# Wooden Mining Headframe / Ore Crane Landmark outside entrance (22m tall!)
hfx, hfy = mx - 18, 192
hfz = get_height(hfx, hfy)
for lx in (-3.2, 3.2):
    for ly in (-3.2, 3.2):
        add_box(bm_mina, (hfx + lx, hfy + ly, hfz + 8.5), (0.75, 0.75, 17.0), mat_idx=1)
add_box(bm_mina, (hfx, hfy, hfz + 17.2), (8.2, 8.2, 1.2), mat_idx=1)
add_cyl(bm_mina, (hfx, hfy, hfz + 19.5), 3.2, 3.2, 0.8, segs=12, rot=(1.57, 0, 0), mat_idx=2)
# Mining shack & ore piles
shz = get_height(mx + 18, 192)
add_box(bm_mina, (mx + 18, 192, shz + 2.0), (10.0, 7.5, 4.2), rot_z=-0.2, mat_idx=3)
add_pitched_roof(bm_mina, (mx + 18, 192, shz + 4.1), 11.0, 8.4, 2.2, rot_z=-0.2, mat_idx=4)
create_mesh_obj("POI_MinaAbandonada-col", bm_mina, [
    MATS["rock_dark"], MATS["wood_dark"], MATS["metal_dark"], MATS["wood_warm"], MATS["roof_red"]
])

# Glowing Nexus Crystal Clusters (visual accent + landmark glow)
bm_crys = bmesh.new()
crystals = [
    (mx - 4.2, 212, mz + 0.5, 1.2, 3.6, 0), (mx + 4.4, 222, mz + 0.5, 1.4, 4.2, 1),
    (mx - 4.0, 238, mz + 0.5, 1.5, 4.6, 0), (mx + 3.8, 250, mz + 0.5, 1.6, 5.0, 1),
    (mx - 9.0, 200, mz + 0.5, 1.8, 5.2, 0), (mx + 9.5, 199, mz + 0.5, 1.5, 4.4, 1),
    (mx, 255, mz + 0.5, 2.0, 6.2, 0),
]
for cx, cy, cz, cr, ch, cmat in crystals:
    for tilt in (-0.25, 0.0, 0.28):
        add_cyl(bm_crys, (cx + tilt * 1.4, cy, cz + ch * 0.45), cr, 0.05, ch, segs=6, rot=(tilt, tilt * 0.7, 0), mat_idx=cmat)
create_mesh_obj("POI_Mina_Crystals", bm_crys, [MATS["crystal_cyan"], MATS["crystal_violet"]])

# ---------------------------------------------------------------------------
# 11. POI 6: TORRE CAÍDA (Northeast Hilltop: 260, 200)
# ---------------------------------------------------------------------------
print("Building POI 6: Torre Caída...")
bm_torre = bmesh.new()
tx, ty = 260, 200
tz = POI_PADS["torre"][4]
# Broken octagonal stone/concrete tower base (8m tall, enterable)
add_cyl(bm_torre, (tx, ty, tz + 0.4), 9.5, 9.0, 1.6, segs=8, mat_idx=0)
for i in range(8):
    if i in (0, 4):  # 2 wide opposite doorways
        continue
    ang = i * (math.pi / 4.0)
    wx = tx + math.cos(ang) * 7.5
    wy = ty + math.sin(ang) * 7.5
    h_seg = 7.5 if i % 2 == 0 else 5.2  # broken uneven top
    add_box(bm_torre, (wx, wy, tz + h_seg * 0.5), (1.2, 5.6, h_seg), rot_z=ang, mat_idx=0)
# MASSIVE FALLEN/TILTED 38m STEEL LATTICE TOWER resting across the hill (iconic landmark!)
fall_ang_z = -0.55   # leaning SE
fall_tilt  = 1.18    # dramatically fallen (~68 deg from vertical -> ~22 deg ramp!)
for seg in range(7):
    t = seg * 5.2
    sx = tx + 6.0 + math.cos(fall_ang_z) * t * math.sin(fall_tilt)
    sy = ty - 3.0 + math.sin(fall_ang_z) * t * math.sin(fall_tilt)
    sz = tz + 7.5 - t * math.cos(fall_tilt) * 0.42
    w_s = max(1.6, 4.6 - seg * 0.42)
    m_i = 1 if seg % 2 == 0 else 2  # Red & white aviation stripes!
    add_box(bm_torre, (sx, sy, sz), (5.0, w_s, w_s), rot_z=fall_ang_z, rot_y=0.35, mat_idx=m_i)
# Fallen radar dish & spire at tip
add_cyl(bm_torre, (tx + 34, ty - 20, tz + 2.5), 4.5, 3.8, 1.2, segs=12, rot=(0.5, 0.8, 0), mat_idx=2)
# Concrete rubble cover blocks & guard shack
for rx, ry in [(tx - 16, ty + 6), (tx - 10, ty - 14), (tx + 12, ty + 14), (tx + 24, ty - 4)]:
    rz = get_height(rx, ry)
    add_box(bm_torre, (rx, ry, rz + 0.65), (3.4, 1.4, 1.3), rot_z=0.5, mat_idx=0)
create_mesh_obj("POI_TorreCaida-col", bm_torre, [MATS["concrete"], MATS["tower_red"], MATS["wall_white"], MATS["metal_dark"]])

# ---------------------------------------------------------------------------
# 12. POI 7: RUÍNAS (East: 190, 80)
# ---------------------------------------------------------------------------
print("Building POI 7: Ruínas...")
bm_ruinas = bmesh.new()
rx0, ry0 = 190, 80
rz0 = POI_PADS["ruinas"][4]
HALF_R = 34.0
# Square ancient fortress perimeter walls with 4 wide gateways (N, S, E, W)
for side in (-1, 1):
    # North & South walls split into 2 segments each (10m wide central gateway)
    for seg_s in (-1, 1):
        add_box(bm_ruinas, (rx0 + seg_s * 19.5, ry0 + side * HALF_R, rz0 + 2.2), (27.0, 1.8, 4.8), mat_idx=0)
        add_box(bm_ruinas, (rx0 + side * HALF_R, ry0 + seg_s * 19.5, rz0 + 2.2), (1.8, 27.0, 4.8), mat_idx=0)
    # Corner watch bastions (6.5m tall!)
    for sy_s in (-1, 1):
        add_box(bm_ruinas, (rx0 + side * HALF_R, ry0 + sy_s * HALF_R, rz0 + 3.2), (7.5, 7.5, 6.8), mat_idx=0)
# 12 Ancient Stone Columns inside courtyard
for cx_o in (-18, 0, 18):
    for cy_o in (-18, 18):
        ch = 7.5 if (cx_o + cy_o) % 36 == 0 else 4.8
        add_cyl(bm_ruinas, (rx0 + cx_o, ry0 + cy_o, rz0 + ch * 0.5), 1.35, 1.15, ch, segs=10, mat_idx=0)
# Central Elevated Stepped Stone Altar / Ziggurat (3.4m mid tier, 5.5m top tier + stairs/ramps!)
add_box(bm_ruinas, (rx0, ry0, rz0 + 1.6), (18.0, 18.0, 3.4), mat_idx=0)
add_box(bm_ruinas, (rx0, ry0, rz0 + 4.3), (10.0, 10.0, 2.3), mat_idx=1)
# 4 Broad walkable ramps leading onto the central altar
add_ramp(bm_ruinas, (rx0 - 12.5, ry0, rz0), 7.5, 5.0, 3.4, rot_z=0.0, mat_idx=0)
add_ramp(bm_ruinas, (rx0 + 12.5, ry0, rz0), 7.5, 5.0, 3.4, rot_z=math.pi, mat_idx=0)
add_ramp(bm_ruinas, (rx0, ry0 - 12.5, rz0), 7.5, 5.0, 3.4, rot_z=math.pi * 0.5, mat_idx=0)
add_ramp(bm_ruinas, (rx0, ry0 + 12.5, rz0), 7.5, 5.0, 3.4, rot_z=-math.pi * 0.5, mat_idx=0)
create_mesh_obj("POI_Ruinas-col", bm_ruinas, [MATS["stone_ruin"], MATS["rock_cliff"]])

# ---------------------------------------------------------------------------
# 13. POI 8 & 9: FLORESTA (-195, -85) & PRAIA (-275, -210)
# ---------------------------------------------------------------------------
print("Building POI 8 & 9: Floresta Ranger Post & Praia...")
bm_praia = bmesh.new()
# Ranger cabin in Floresta
fx, fy = -195, -85
fz = get_height(fx, fy)
add_box(bm_praia, (fx, fy, fz + 1.8), (9.5, 7.5, 3.6), rot_z=0.35, mat_idx=0)
add_pitched_roof(bm_praia, (fx, fy, fz + 3.6), 10.8, 8.8, 2.4, rot_z=0.35, mat_idx=1)
# Praia beached wooden boats & beach pier
for bx, by, bang in [(-278, -206, 0.5), (-264, -222, -0.3), (-290, -196, 0.9), (-252, -234, 0.15)]:
    bz = get_height(bx, by)
    add_box(bm_praia, (bx, by, bz + 0.65), (7.5, 2.8, 1.3), rot_z=bang, mat_idx=0)
# Beach wooden jetty
add_box(bm_praia, (-296, -216, 1.8), (18.0, 4.2, 0.45), rot_z=-0.5, mat_idx=0)
# Beach cabana / lifeguard tower
ltx, lty = -262, -196
ltz = get_height(ltx, lty)
for lx in (-1.6, 1.6):
    for ly in (-1.6, 1.6):
        add_box(bm_praia, (ltx + lx, lty + ly, ltz + 1.8), (0.35, 0.35, 3.6), mat_idx=0)
add_box(bm_praia, (ltx, lty, ltz + 3.6), (4.6, 4.6, 0.45), mat_idx=0)
add_pitched_roof(bm_praia, (ltx, lty, ltz + 5.8), 5.2, 5.2, 1.6, mat_idx=1)
create_mesh_obj("POI_Floresta_Praia-col", bm_praia, [MATS["wood_warm"], MATS["roof_red"], MATS["wood_dark"]])

# ---------------------------------------------------------------------------
# 14. POI 10: CAMPO ABERTO (South-Center: 55, -145)
# ---------------------------------------------------------------------------
print("Building POI 10: Campo Aberto...")
bm_campo = bmesh.new()
cx0, cy0 = 55, -145
cz0 = POI_PADS["campo"][4]
# Open rustic crossroads wooden pavilion (cover + high ground 3.4m roof)
add_box(bm_campo, (cx0, cy0, cz0 - 0.3), (12.0, 12.0, 0.8), mat_idx=0)
for lx in (-5.0, 5.0):
    for ly in (-5.0, 5.0):
        add_box(bm_campo, (cx0 + lx, cy0 + ly, cz0 + 1.8), (0.55, 0.55, 3.6), mat_idx=1)
add_pitched_roof(bm_campo, (cx0, cy0, cz0 + 3.6), 13.5, 13.5, 2.8, mat_idx=2)
# Ranch fences & low stone outcrops across Campo Aberto so players always have retreat cover
for fx_o, fy_o, fang in [(-24, 18, 0.2), (26, 22, -0.3), (-20, -24, 0.1), (28, -20, -0.2), (0, -34, 0.0)]:
    fz_o = get_height(cx0 + fx_o, cy0 + fy_o)
    add_box(bm_campo, (cx0 + fx_o, cy0 + fy_o, fz_o + 0.55), (9.0, 0.35, 1.1), rot_z=fang, mat_idx=1)
for hx_o, hy_o in [(-16, 4), (18, -6), (-8, 26), (12, -26), (34, 6), (-32, -8)]:
    hz_o = get_height(cx0 + hx_o, cy0 + hy_o)
    add_cyl(bm_campo, (cx0 + hx_o, cy0 + hy_o, hz_o + 0.85), 1.4, 1.4, 1.7, segs=10, rot=(1.57, 0, 0.4), mat_idx=3)
create_mesh_obj("POI_CampoAberto-col", bm_campo, [MATS["stone_ruin"], MATS["wood_warm"], MATS["roof_orange"], MATS["wheat_gold"]])

# ---------------------------------------------------------------------------
# 15. POI 11: FAZENDA ABANDONADA (Southeast: 235, -95)
# ---------------------------------------------------------------------------
print("Building POI 11: Fazenda Abandonada...")
bm_faz = bmesh.new()
bx, by = 248, -76
bz = POI_PADS["fazenda"][4]
# Iconic Bright Red Barn (26m x 18m) with wide open double doors + interior loft
add_box(bm_faz, (bx, by, bz - 0.8), (27.0, 19.0, 2.2), mat_idx=0)
add_box(bm_faz, (bx, by - 8.7, bz + 3.0), (26.0, 0.55, 6.0), mat_idx=1)
add_box(bm_faz, (bx, by + 8.7, bz + 3.0), (26.0, 0.55, 6.0), mat_idx=1)
for sx in (-12.7, 12.7):
    add_box(bm_faz, (bx + sx, by - 6.0, bz + 3.0), (0.55, 5.5, 6.0), mat_idx=1)
    add_box(bm_faz, (bx + sx, by + 6.0, bz + 3.0), (0.55, 5.5, 6.0), mat_idx=1)
    add_box(bm_faz, (bx + sx, by, bz + 5.3), (0.55, 6.8, 1.4), mat_idx=1)
add_pitched_roof(bm_faz, (bx, by, bz + 6.0), 28.0, 20.0, 5.2, mat_idx=2)
# Interior hay loft (3.4m) & ramp
add_box(bm_faz, (bx + 6.0, by, bz + 3.4), (10.0, 16.5, 0.50), mat_idx=3)
add_ramp(bm_faz, (bx - 3.0, by - 4.0, bz), 7.5, 3.2, 3.4, rot_z=0.0, mat_idx=3)
# Tall Metallic Grain Silo Landmark (21m tall!)
sx_s, sy_s = 266, -66
add_cyl(bm_faz, (sx_s, sy_s, bz + 9.0), 4.6, 4.6, 18.0, segs=16, mat_idx=4)
add_icosphere(bm_faz, (sx_s, sy_s, bz + 18.0), 4.6, subdiv=2, scale=(1, 1, 0.65), mat_idx=4)
# White Farmhouse with red roof
fhx, fhy = 205, -122
fhz = get_height(fhx, fhy)
add_box(bm_faz, (fhx, fhy, fhz + 2.2), (14.0, 10.5, 4.8), rot_z=0.1, mat_idx=5)
add_pitched_roof(bm_faz, (fhx, fhy, fhz + 4.6), 15.2, 11.6, 3.0, rot_z=0.1, mat_idx=1)
# Rustic Windmill Landmark (17m tall)
wmx, wmy = 225, -108
wmz = get_height(wmx, wmy)
add_cyl(bm_faz, (wmx, wmy, wmz + 7.5), 2.2, 0.7, 15.0, segs=8, mat_idx=3)
add_cyl(bm_faz, (wmx, wmy - 1.2, wmz + 15.0), 3.6, 3.6, 0.35, segs=12, rot=(1.57, 0, 0), mat_idx=4)
# Golden Hay Bales (low cover 1.1m) + Ranch Fences
for hx, hy in [
    (232, -88), (238, -96), (255, -102), (242, -114), (222, -92),
    (216, -78), (250, -124), (264, -108), (218, -134), (236, -136)
]:
    hz = get_height(hx, hy)
    add_box(bm_faz, (hx, hy, hz + 0.58), (2.2, 1.5, 1.15), rot_z=random.uniform(0, 3.14), mat_idx=6)
create_mesh_obj("POI_FazendaAbandonada-col", bm_faz, [
    MATS["concrete"], MATS["barn_red"], MATS["roof_red"], MATS["wood_warm"],
    MATS["metal_gray"], MATS["wall_white"], MATS["wheat_gold"]
])

# Raised Golden Wheat / Crop Field Rows (non-colliding visual crop strips)
bm_wheat = bmesh.new()
for field_cx, field_cy, fw, fd in [(194, -84, 28, 32), (248, -118, 22, 22), (222, -136, 24, 18)]:
    rows = int(fd / 3.2)
    for r in range(rows):
        ry = field_cy - fd * 0.5 + (r + 0.5) * 3.2
        rz = get_height(field_cx, ry)
        add_box(bm_wheat, (field_cx, ry, rz + 0.45), (fw, 1.9, 0.95), mat_idx=0)
create_mesh_obj("POI_Fazenda_Wheat", bm_wheat, [MATS["wheat_gold"]])

# ---------------------------------------------------------------------------
# 16. POI 12: AVIÃO CAÍDO (South: -75, -255) — Crashed Cargo Plane!
# ---------------------------------------------------------------------------
print("Building POI 12: Avião Caído...")
bm_plane = bmesh.new()
ax, ay = -75, -255
az = POI_PADS["aviao"][4]
pang = -0.68  # angled NW-SE matching official map!
ca, sa = math.cos(pang), math.sin(pang)
def pl_pt(lx, ly, lz):
    return (ax + lx * ca - ly * sa, ay + lx * sa + ly * ca, az + lz)

# Split Hollow Walkable Fuselage (built from 4 thick curved-look hull slabs: floor, left, right, roof)
# Front fuselage section (length 22m, width 6.2m, height 5.2m) — open ends so players walk right through!
for sec_x, sec_len, yaw_off in [(-10.0, 22.0, 0.0), (14.5, 16.0, 0.22)]:
    ang_s = pang + yaw_off
    cas, sas = math.cos(ang_s), math.sin(ang_s)
    def sp(lx, ly, lz):
        cx0 = ax + sec_x * ca
        cy0 = ay + sec_x * sa
        return (cx0 + lx * cas - ly * sas, cy0 + lx * sas + ly * cas, az + lz)
    # Floor slab
    add_box(bm_plane, sp(0, 0, 0.35), (sec_len, 5.8, 0.70), rot_z=ang_s, mat_idx=2)
    # Side curved hull walls (thick 0.55m, with mid-hull breach openings)
    add_box(bm_plane, sp(0, -2.9, 2.7), (sec_len, 0.55, 4.6), rot_z=ang_s, mat_idx=0)
    add_box(bm_plane, sp(0,  2.9, 2.7), (sec_len, 0.55, 4.6), rot_z=ang_s, mat_idx=0)
    # Aviation red stripe along hull
    add_box(bm_plane, sp(0, -3.15, 2.9), (sec_len - 1.0, 0.18, 0.85), rot_z=ang_s, mat_idx=1)
    add_box(bm_plane, sp(0,  3.15, 2.9), (sec_len - 1.0, 0.18, 0.85), rot_z=ang_s, mat_idx=1)
    # Curved top fuselage roof (walkable at 5.2m!)
    add_box(bm_plane, sp(0, 0, 5.15), (sec_len, 5.4, 0.65), rot_z=ang_s, mat_idx=0)

# Cockpit nose cone
add_cyl(bm_plane, pl_pt(-23.5, 0, 2.5), 3.1, 1.0, 6.5, segs=12, rot=(0, 1.57, pang), mat_idx=0)
# TALL 16m UPRIGHT TAIL FIN LANDMARK (visible across southern half of the island!)
add_box(bm_plane, pl_pt(21.0, 1.5, 9.8), (6.5, 0.85, 11.5), rot_z=pang + 0.22, rot_y=-0.18, mat_idx=1)
add_box(bm_plane, pl_pt(21.5, 1.5, 13.8), (5.2, 0.90, 2.4), rot_z=pang + 0.22, rot_y=-0.18, mat_idx=0)
# 2 Broken Swept Wings angled down to ground -> walkable ramps onto the 5.2m fuselage top!
add_box(bm_plane, pl_pt(-5.0, -13.0, 2.6), (7.5, 22.0, 0.65), rot_z=pang - 0.15, rot_x=0.22, mat_idx=0)
add_box(bm_plane, pl_pt(-3.0,  12.5, 2.6), (7.5, 21.0, 0.65), rot_z=pang + 0.18, rot_x=-0.22, mat_idx=0)
# 2 Broken Jet Engine Nacelles
add_cyl(bm_plane, pl_pt(-7.0, -10.5, 1.6), 1.6, 1.4, 5.2, segs=12, rot=(0, 1.57, pang), mat_idx=2)
add_cyl(bm_plane, pl_pt(-5.5,  10.0, 1.6), 1.6, 1.4, 5.2, segs=12, rot=(0, 1.57, pang), mat_idx=2)
# 12 Scattered Cargo Crates around crash site (low & high cover)
for crx, cry, crh in [
    (-94, -242, 1.3), (-88, -274, 1.3), (-62, -238, 1.8), (-54, -268, 1.3),
    (-76, -280, 1.6), (-102, -262, 1.2), (-46, -248, 1.4), (-68, -226, 1.2),
    (-84, -230, 1.5), (-58, -282, 1.3)
]:
    cz = get_height(crx, cry)
    add_box(bm_plane, (crx, cry, cz + crh * 0.5), (2.2, 1.8, crh), rot_z=random.uniform(0, 3.14), mat_idx=3)
create_mesh_obj("POI_AviaoCaido-col", bm_plane, [
    MATS["plane_body"], MATS["plane_stripe"], MATS["metal_dark"], MATS["crate_wood"]
])

# ---------------------------------------------------------------------------
# 17. ISLAND-WIDE STYLIZED TREES (Trunks -col, Canopies visual) & ROCKS (-col)
# ---------------------------------------------------------------------------
print("Populating lush stylized cartoon low-poly forest, trees, palms & boulders...")
bm_trunks = bmesh.new()
bm_canopy = bmesh.new()
bm_rocks  = bmesh.new()

def add_pine_tree(x, y, scale=1.0):
    z = get_height(x, y)
    add_cyl(bm_trunks, (x, y, z + 1.8 * scale), 0.45 * scale, 0.25 * scale, 4.0 * scale, segs=6, mat_idx=0)
    # 3 stacked stylized pine cones
    add_cyl(bm_canopy, (x, y, z + 4.4 * scale), 3.0 * scale, 0.6 * scale, 3.4 * scale, segs=7, mat_idx=2)
    add_cyl(bm_canopy, (x, y, z + 6.6 * scale), 2.3 * scale, 0.4 * scale, 3.0 * scale, segs=7, mat_idx=1)
    add_cyl(bm_canopy, (x, y, z + 8.6 * scale), 1.5 * scale, 0.1 * scale, 2.4 * scale, segs=7, mat_idx=0)

def add_broadleaf_tree(x, y, scale=1.0, mat_i=0):
    z = get_height(x, y)
    add_cyl(bm_trunks, (x, y, z + 2.0 * scale), 0.50 * scale, 0.30 * scale, 4.4 * scale, segs=6, mat_idx=0)
    add_icosphere(bm_canopy, (x, y, z + 5.6 * scale), 3.2 * scale, subdiv=1, scale=(1.1, 1.0, 0.85), mat_idx=mat_i)
    add_icosphere(bm_canopy, (x + 1.4*scale, y - 0.8*scale, z + 4.8*scale), 2.0 * scale, subdiv=1, mat_idx=mat_i)
    add_icosphere(bm_canopy, (x - 1.3*scale, y + 1.0*scale, z + 5.2*scale), 2.1 * scale, subdiv=1, mat_idx=mat_i)

def add_palm_tree(x, y, scale=1.0):
    z = get_height(x, y)
    lean = random.uniform(0, 6.28)
    dx, dy = math.cos(lean) * 1.4 * scale, math.sin(lean) * 1.4 * scale
    add_cyl(bm_trunks, (x + dx*0.5, y + dy*0.5, z + 3.8 * scale), 0.42 * scale, 0.24 * scale, 8.0 * scale, segs=6, rot=(dy*0.08, -dx*0.08, 0), mat_idx=0)
    for k in range(5):
        a = k * (2.0 * math.pi / 5.0) + lean
        add_box(bm_canopy, (x + dx + math.cos(a)*2.2*scale, y + dy + math.sin(a)*2.2*scale, z + 7.4*scale),
                (4.2*scale, 1.1*scale, 0.25*scale), rot_z=a, rot_y=0.28, mat_idx=3)

# Landmark tree on Lago Azul central island
add_broadleaf_tree(-10, 25, scale=1.45, mat_i=0)

# Helper to avoid placing trees on roads, inside POI centers, or underwater
NO_TREE_ZONES = [
    (-290, 175, 48),  # Porto
    (-195,  90, 56),  # Vila
    ( -55, 215, 46),  # Galpão
    ( 105, 215, 44),  # Mina
    ( 260, 200, 38),  # Torre
    ( 190,  80, 44),  # Ruínas
    ( 235, -95, 58),  # Fazenda
    ( -75,-255, 40),  # Avião
    (  55,-145, 36),  # Campo Aberto center
    (   0,  10, 60),  # Lago Azul
]

def can_place_tree(x, y):
    z = get_height(x, y)
    if z < 4.2 or z > 28.0:
        return False
    if is_on_road(x, y):
        return False
    for rpath in [RIVER_NW, RIVER_SW, RIVER_E]:
        if dist_to_polyline(x, y, rpath) < 16.0:
            return False
    for px, py, pr in NO_TREE_ZONES:
        if math.hypot(x - px, y - py) < pr:
            return False
    return True

# Dense Floresta (SW) — 95 trees
placed = 0
for _ in range(850):
    if placed >= 165:
        break
    x = random.uniform(-295, -105)
    y = random.uniform(-205, 10)
    if math.hypot(x + 195, y + 85) < 14.0:  # clear around ranger cabin
        continue
    if can_place_tree(x, y):
        sc = random.uniform(0.95, 1.55)
        if random.random() < 0.55:
            add_pine_tree(x, y, sc)
        else:
            add_broadleaf_tree(x, y, sc, mat_i=random.choice([0, 1]))
        placed += 1

# Island-wide lush trees (North woods, East Ruínas border, South Avião clearing border) — 170 trees
placed_all = 0
for _ in range(1900):
    if placed_all >= 260:
        break
    x = random.uniform(-340, 340)
    y = random.uniform(-340, 330)
    if can_place_tree(x, y):
        sc = random.uniform(0.85, 1.45)
        if y > 150 or random.random() < 0.4:
            add_pine_tree(x, y, sc)
        else:
            add_broadleaf_tree(x, y, sc, mat_i=random.choice([0, 1]))
        placed_all += 1

# Praia & Beach Palms — 18 palms
for _ in range(180):
    x = random.uniform(-320, -210)
    y = random.uniform(-270, -155)
    z = get_height(x, y)
    if 1.8 < z < 5.2 and not is_on_road(x, y):
        add_palm_tree(x, y, random.uniform(0.9, 1.3))

# Stylized Boulders & Rock Outcrops (cover across island & coasts) — 75 rocks
for _ in range(300):
    x = random.uniform(-340, 340)
    y = random.uniform(-340, 330)
    z = get_height(x, y)
    if z < 1.2 or is_on_road(x, y):
        continue
    if any(math.hypot(x - px, y - py) < pr * 0.7 for px, py, pr in NO_TREE_ZONES):
        continue
    r = random.uniform(1.4, 3.6)
    add_icosphere(bm_rocks, (x, y, z + r * 0.45), r, subdiv=1,
                  scale=(random.uniform(0.9, 1.4), random.uniform(0.9, 1.4), random.uniform(0.65, 1.0)),
                  rot=(0, 0, random.uniform(0, 6.28)), mat_idx=0)
    if len(bm_rocks.verts) > 900:
        break

create_mesh_obj("Env_TreeTrunks-col", bm_trunks, [MATS["trunk"]])
create_mesh_obj("Env_TreeCanopy", bm_canopy, [MATS["leaf_bright"], MATS["leaf_mid"], MATS["leaf_pine"], MATS["leaf_palm"]])
create_mesh_obj("Env_Boulders-col", bm_rocks, [MATS["rock_cliff"]])

# ---------------------------------------------------------------------------
# 18. LIGHTING & CYCLES RENDER SETUP (VIBRANT SUNNY FORTNITE-STYLE DAYLIGHT)
# ---------------------------------------------------------------------------
scene.render.engine = 'CYCLES'
scene.cycles.device = 'CPU'
scene.cycles.samples = 32
scene.cycles.use_denoising = True
scene.render.resolution_x = 1280
scene.render.resolution_y = 720
scene.render.resolution_percentage = 100
scene.view_settings.view_transform = 'AgX' if 'AgX' in [i.identifier for i in scene.view_settings.bl_rna.properties['view_transform'].enum_items] else 'Filmic'
scene.view_settings.look = 'AgX - Punchy' if scene.view_settings.view_transform == 'AgX' else 'None'
scene.view_settings.exposure = -0.65

# Sunny blue sky world
world = bpy.data.worlds.new("IlhaVerdeWorld")
scene.world = world
world.use_nodes = True
wn = world.node_tree.nodes
wl = world.node_tree.links
wn.clear()
w_out = wn.new("ShaderNodeOutputWorld")
w_bg  = wn.new("ShaderNodeBackground")
w_sky = wn.new("ShaderNodeTexSky")
w_sky.sky_type = 'NISHITA'
w_sky.sun_disc = False
w_sky.sun_elevation = math.radians(46.0)
w_sky.sun_rotation  = math.radians(-35.0)
w_sky.air_density = 1.0
w_sky.dust_density = 0.6
w_bg.inputs["Strength"].default_value = 0.30
wl.new(w_sky.outputs["Color"], w_bg.inputs["Color"])
wl.new(w_bg.outputs["Background"], w_out.inputs["Surface"])

# Bright warm directional Sun
sun_data = bpy.data.lights.new(name="Sun_Key", type='SUN')
sun_data.energy = 4.5
sun_data.color = (1.0, 0.96, 0.88)
sun_data.angle = math.radians(1.8)
sun_obj = bpy.data.objects.new(name="Sun_Key", object_data=sun_data)
sun_obj.rotation_euler = (math.radians(42), math.radians(18), math.radians(-35))
collection.objects.link(sun_obj)

# Camera helper
cam_data = bpy.data.cameras.new("PreviewCam")
cam_data.clip_start = 1.0
cam_data.clip_end = 4000.0
cam_obj = bpy.data.objects.new("PreviewCam", cam_data)
collection.objects.link(cam_obj)
scene.camera = cam_obj

def render_shot(filepath, loc, target, lens=28.0):
    cam_obj.location = Vector(loc)
    direction = Vector(target) - Vector(loc)
    rot_quat = direction.to_track_quat('-Z', 'Y')
    cam_obj.rotation_euler = rot_quat.to_euler()
    cam_data.lens = lens
    scene.render.filepath = filepath
    bpy.ops.render.render(write_still=True)
    print("Rendered:", filepath)

# ---------------------------------------------------------------------------
# 19. EXPORT STYLIZED COLORED GLB & RENDER 3 SUNNY PREVIEWS
# ---------------------------------------------------------------------------
print("Exporting stylized colored GLB...")
# Hide camera & sun from GLB export by selecting only mesh objects
bpy.ops.object.select_all(action='DESELECT')
for o in collection.objects:
    if o.type == 'MESH':
        o.select_set(True)

bpy.ops.export_scene.gltf(
    filepath=f"{BASE_DIR}/assets/maps/ilha_verde_800m.glb",
    export_format='GLB',
    use_selection=True,
    export_yup=True,
    export_apply=True,
)
print("Exported:", f"{BASE_DIR}/assets/maps/ilha_verde_800m.glb")

# 3 Stylized Sunny Previews
render_shot(f"{BASE_DIR}/previews/ilha_verde_aerial.png",        (0, -115, 890), (0, -10, 0),  lens=26.0)
render_shot(f"{BASE_DIR}/previews/ilha_verde_lago_azul.png",     (-125, -155, 115), (10, 125, 14), lens=28.0)
render_shot(f"{BASE_DIR}/previews/ilha_verde_aviao_fazenda.png", (-70, -435, 132), (45, -165, 10), lens=26.0)

# ---------------------------------------------------------------------------
# 20. SWITCH TO NEUTRAL GRAY CLAY BLOCKOUT, EXPORT GLB & RENDER 2 BLOCKOUT PHOTOS
# ---------------------------------------------------------------------------
print("Switching to neutral gray clay blockout for Revisor Geral spatial gate...")
clay_terrain   = make_mat("Clay_Terrain",   (0.32, 0.34, 0.37), roughness=0.88)
clay_structure = make_mat("Clay_Structure", (0.72, 0.74, 0.77), roughness=0.80)
clay_landmark  = make_mat("Clay_Landmark",  (0.84, 0.86, 0.88), roughness=0.75)
clay_water     = make_mat("Clay_Water",     (0.16, 0.20, 0.24), roughness=0.35)
clay_foliage   = make_mat("Clay_Foliage",   (0.56, 0.58, 0.60), roughness=0.85)

for o in collection.objects:
    if o.type != 'MESH':
        continue
    if "Water" in o.name:
        m = clay_water
    elif "Terrain" in o.name:
        m = clay_terrain
    elif "Canopy" in o.name or "Wheat" in o.name or "Trunks" in o.name:
        m = clay_foliage
    elif any(k in o.name for k in ["Torre", "Aviao", "Galpao", "Mina"]):
        m = clay_landmark
    else:
        m = clay_structure
    for i in range(len(o.data.materials)):
        o.data.materials[i] = m

bpy.ops.object.select_all(action='DESELECT')
for o in collection.objects:
    if o.type == 'MESH':
        o.select_set(True)

bpy.ops.export_scene.gltf(
    filepath=f"{BASE_DIR}/design/ilha_verde_800m_blockout.glb",
    export_format='GLB',
    use_selection=True,
    export_yup=True,
    export_apply=True,
)
print("Exported:", f"{BASE_DIR}/design/ilha_verde_800m_blockout.glb")

render_shot(f"{BASE_DIR}/design/ilha_verde_blockout_aerial.png", (0, -115, 890), (0, -10, 0),  lens=26.0)
render_shot(f"{BASE_DIR}/design/ilha_verde_blockout_pois.png",   (-125, -155, 115), (10, 125, 14), lens=28.0)

print("ALL_BLENDER_EXPORTS_AND_RENDERS_COMPLETE")
