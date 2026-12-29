# -*- coding: utf-8 -*-
"""
Neo Royale - Blockout cinza (greybox) de area representativa da ilha.
Reproduzivel:  blender --background --python design/build_blockout_ilha.py
Sem pintura, sem textura: apenas materiais cinza neutros (R = G = B).
Eixos Blender: Z para cima, 1 unidade = 1 metro. Export glTF converte para Y-up (Godot).
"""
import bpy, bmesh, math, os, json
from mathutils import Vector, Matrix

OUT = "/workspace/neo-royale-godot/design"
RENDER = os.environ.get("BLOCKOUT_RENDER", "1") == "1"
RES = (1600, 900)

# ----------------------------------------------------------------- reset
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.unit_settings.system = "METRIC"
scene.unit_settings.scale_length = 1.0

# ----------------------------------------------------------------- collections
COLL_NAMES = ["01_Terrain", "02_POI_TowerHangar", "03_Urban_Buildings", "04_Cover_Low",
              "05_Cover_High", "06_Flank_Ramps_Catwalks", "07_Cave_Crystals",
              "08_Scale_Ref_Jade", "99_Lighting_Cameras"]
COLLS = {}
for cn in COLL_NAMES:
    c = bpy.data.collections.new(cn)
    scene.collection.children.link(c)
    COLLS[cn] = c

# ----------------------------------------------------------------- materiais (cinza puro)
def grey_mat(name, v, rough=0.85):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (v, v, v, 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.3
    m.diffuse_color = (v, v, v, 1.0)
    return m

MATS = {
    "urban":    grey_mat("Grey_Terrain_Urban", 0.40),
    "mountain": grey_mat("Grey_Terrain_Mountain", 0.70),
    "poi":      grey_mat("Grey_POI_Main", 0.27),
    "low":      grey_mat("Grey_Cover_Low", 0.56),
    "high":     grey_mat("Grey_Cover_High", 0.33),
    "crystal":  grey_mat("Grey_Crystal_Geo", 0.88, 0.55),
    "scale":    grey_mat("Grey_ScaleRef_Jade", 0.10),
    "rock":     grey_mat("Grey_Rock_Cave", 0.50),
}

STATS = {"objects": 0}

def _finish(obj, name, mat, coll, atlas, lod_group, smooth=False):
    obj.name = name
    obj.data.name = name + "_Mesh"
    obj.data.materials.clear()
    obj.data.materials.append(MATS[mat])
    for c in list(obj.users_collection):
        c.objects.unlink(obj)
    COLLS[coll].objects.link(obj)
    obj["lod"] = "LOD0"
    obj["lod_plan"] = "LOD0 100% / LOD1 ~50% / LOD2 ~20% via visibility_range (Godot 4)"
    obj["atlas"] = atlas
    obj["lod_group"] = lod_group
    obj["greybox"] = True
    for p in obj.data.polygons:
        p.use_smooth = smooth
    STATS["objects"] += 1
    return obj

def box(name, center, size, mat, coll, atlas, lod_group, rot_z=0.0, rot=(0, 0, 0)):
    """Caixa com centro 'center' e dimensoes 'size' (aplicadas -> escala 1,1,1)."""
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=center)
    o = bpy.context.object
    o.scale = size
    o.rotation_euler = (rot[0], rot[1], rot[2] + rot_z)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    return _finish(o, name, mat, coll, atlas, lod_group)

def box_base(name, base_xy, size, z0, mat, coll, atlas, lod_group, rot_z=0.0):
    """Caixa apoiada em z0, centrada em base_xy."""
    return box(name, (base_xy[0], base_xy[1], z0 + size[2] / 2.0), size, mat, coll, atlas, lod_group, rot_z)

def mesh_obj(name, verts, faces, mat, coll, atlas, lod_group, smooth=False):
    me = bpy.data.meshes.new(name + "_Mesh")
    me.from_pydata([tuple(v) for v in verts], [], faces)
    me.validate()
    bm = bmesh.new(); bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name, me)
    scene.collection.objects.link(o)
    return _finish(o, name, mat, coll, atlas, lod_group, smooth)

def link_instance(src, name, location, rot_z=0.0):
    """Duplicata vinculada (mesmo mesh) -> instancing / MultiMesh no Godot."""
    o = src.copy()  # linked duplicate: shares mesh data
    o.name = name
    o.location = location
    o.rotation_euler = (0, 0, rot_z)
    for c in src.users_collection:
        c.objects.link(o)
    STATS["objects"] += 1
    return o

# ----------------------------------------------------------------- terreno
# Area jogavel ~150 x 150 m (x,y em [-75, 75]).
def smoothstep(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)

def gauss(d, s):
    return math.exp(-(d * d) / (2 * s * s))

PEAK = 15.0

def raw_mountain(x, y):
    # sobe do sul (urbano) para o norte; massa principal a nordeste
    north = smoothstep(4.0, 66.0, y)
    east_bias = 0.55 + 0.45 * smoothstep(-60.0, 30.0, x)
    h = PEAK * (north ** 1.15) * east_bias
    # pico suave
    h += 2.2 * gauss(x - 22.0, 16.0) * gauss(y - 58.0, 14.0) * north
    return h

def terrace(h, step=3.8, sharp=0.62):
    """Degraus/platos: mistura altura suave com altura quantizada."""
    q = math.floor(h / step)
    f = h / step - q
    # plato plano no meio do degrau, transicao curta
    if f < 0.5:
        ff = 0.5 * smoothstep(0.0, 0.5, f) * 0.0 + 0.5 * (f / 0.5) ** 2 * 0.0
        fq = 0.0 if f < 0.30 else smoothstep(0.30, 0.5, f) * 0.5
    else:
        fq = 0.5 if f < 0.80 else 0.5 + smoothstep(0.80, 1.0, f) * 0.5
    terr = (q + fq) * step
    return h * (1 - sharp) + terr * sharp

# corredor da caverna (rota de flanco baixa): entrada ao sul, sai a oeste/noroeste
CAVE_PATH = [(-30.0, -2.0), (-34.0, 12.0), (-40.0, 26.0), (-50.0, 36.0), (-62.0, 40.0)]

def dist_to_polyline(px, py, pts):
    best = 1e9
    for i in range(len(pts) - 1):
        ax, ay = pts[i]; bx, by = pts[i + 1]
        dx, dy = bx - ax, by - ay
        L2 = dx * dx + dy * dy
        t = max(0.0, min(1.0, ((px - ax) * dx + (py - ay) * dy) / L2))
        qx, qy = ax + t * dx, ay + t * dy
        best = min(best, math.hypot(px - qx, py - qy))
    return best

def terrain_height(x, y):
    h = terrace(raw_mountain(x, y))
    # corredor da caverna rebaixado ate ~0.0-0.6 m (rota baixa de flanco)
    d = dist_to_polyline(x, y, CAVE_PATH)
    corridor = 1.0 - smoothstep(5.0, 11.0, d)
    # o corredor so corta onde a montanha esta alta; mantem piso quase plano
    floor_h = 0.15 + 0.35 * smoothstep(-2.0, 40.0, y)
    h = h * (1 - corridor) + min(h, floor_h) * corridor
    # borda sul/urbana totalmente plana
    h *= smoothstep(-2.0, 8.0, y) if y < 8.0 else 1.0
    return max(0.0, h)

GRID_N = 56
EXT = 75.0

def build_terrain():
    verts = []
    faces = []
    n = GRID_N
    step = 2 * EXT / n
    for j in range(n + 1):
        for i in range(n + 1):
            x = -EXT + i * step
            y = -EXT + j * step
            verts.append((x, y, terrain_height(x, y)))
    for j in range(n):
        for i in range(n):
            a = j * (n + 1) + i
            faces.append((a, a + 1, a + n + 2, a + n + 1))
    # saia lateral para fechar volume (evita ver "embaixo do mapa")
    base = len(verts)
    # fundo
    zbot = -1.5
    bottom_start = len(verts)
    for (x, y, z) in verts[:]:
        pass
    o = mesh_obj("Terrain_Island_Sector_LOD0", verts, faces, "urban", "01_Terrain", "Atlas_TerrainSnow", "Terrain")
    # separar material montanha por face (altura media > 0.6)
    me = o.data
    me.materials.append(MATS["mountain"])
    for p in me.polygons:
        zs = [me.vertices[v].co.z for v in p.vertices]
        cy = sum(me.vertices[v].co.y for v in p.vertices) / len(p.vertices)
        if sum(zs) / len(zs) > 0.55:
            p.material_index = 1
    # solidificar para baixo
    bm = bmesh.new(); bm.from_mesh(me)
    res = bmesh.ops.extrude_face_region(bm, geom=bm.faces[:])
    bv = [e for e in res["geom"] if isinstance(e, bmesh.types.BMVert)]
    for v in bv:
        v.co.z = zbot
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me); bm.free()
    return o

terrain = build_terrain()

def H(x, y):
    return terrain_height(x, y)

# ----------------------------------------------------------------- helpers de construcao
def wall_with_openings(name, axis, fixed, a0, a1, z0, height, thickness, openings, mat, coll, atlas, lod):
    """Parede ao longo de 'axis' ('x' ou 'y') em coordenada fixa 'fixed'.
    openings: lista de (inicio, fim, z_baixo_rel, z_alto_rel) relativos a z0."""
    cuts = sorted(set([a0, a1] + [v for o in openings for v in (o[0], o[1])]))
    idx = 0
    for k in range(len(cuts) - 1):
        s0, s1 = cuts[k], cuts[k + 1]
        if s1 - s0 < 1e-4:
            continue
        mid = (s0 + s1) / 2
        inside = [o for o in openings if o[0] <= mid <= o[1]]
        # intervalos verticais solidos
        spans = []
        if not inside:
            spans = [(0.0, height)]
        else:
            o = inside[0]
            if o[2] > 0.01:
                spans.append((0.0, o[2]))
            if o[3] < height - 0.01:
                spans.append((o[3], height))
        for (za, zb) in spans:
            L = s1 - s0
            c = (s0 + s1) / 2
            zc = z0 + (za + zb) / 2
            idx += 1
            if axis == "x":
                box(f"{name}_{idx:02d}_LOD0", (c, fixed, zc), (L, thickness, zb - za), mat, coll, atlas, lod)
            else:
                box(f"{name}_{idx:02d}_LOD0", (fixed, c, zc), (thickness, L, zb - za), mat, coll, atlas, lod)

WIN_SILL = 1.1
WIN_W = 1.6
WIN_H = 1.8
WALL_T = 0.3

def windows_along(a0, a1, count, floor_z_rel):
    ops = []
    span = a1 - a0
    for k in range(count):
        c = a0 + span * (k + 0.5) / count
        ops.append((c - WIN_W / 2, c + WIN_W / 2, floor_z_rel + WIN_SILL, floor_z_rel + WIN_SILL + WIN_H))
    return ops

def modular_building(tag, cx, cy, sx, sy, floors, door_side="-y", win_counts=(2, 1)):
    """Predio modular vazado (paredes com janelas), telhado jogavel.
    floors = 1 -> telhado a 3.8 m; floors = 2 -> laje a 3.8 e telhado a 7.6 m."""
    coll = "03_Urban_Buildings"
    atlas = "Atlas_Urban"
    x0, x1 = cx - sx / 2, cx + sx / 2
    y0, y1 = cy - sy / 2, cy + sy / 2
    top = 3.8 * floors
    z0 = 0.0
    DOOR_W, DOOR_H = 2.4, 3.0
    sides = {
        "-y": ("x", y0 + WALL_T / 2, x0, x1),
        "+y": ("x", y1 - WALL_T / 2, x0, x1),
        "-x": ("y", x0 + WALL_T / 2, y0 + WALL_T, y1 - WALL_T),
        "+x": ("y", x1 - WALL_T / 2, y0 + WALL_T, y1 - WALL_T),
    }
    for s, (axis, fixed, a0, a1) in sides.items():
        ops = []
        for f in range(floors):
            cnt = win_counts[0] if axis == "x" else win_counts[1]
            ops += windows_along(a0 + 0.3, a1 - 0.3, cnt, 3.8 * f)
        if s == door_side:
            c = (a0 + a1) / 2
            # porta substitui janela do terreo mais proxima do centro
            ops = [o for o in ops if not (o[2] < 1.2 and abs((o[0] + o[1]) / 2 - c) < WIN_W + DOOR_W / 2)]
            ops.append((c - DOOR_W / 2, c + DOOR_W / 2, 0.0, DOOR_H))
        wall_with_openings(f"{tag}_Wall_{s.replace('+','P').replace('-','N')}", axis, fixed, a0, a1, z0, top, WALL_T, ops, "high", coll, atlas, "Building")
    # piso terreo
    box(f"{tag}_Floor_Ground_LOD0", (cx, cy, 0.06), (sx - 2 * WALL_T, sy - 2 * WALL_T, 0.12), "urban", coll, atlas, "Building")
    if floors == 2:
        # laje do 1o andar com abertura de acesso (alcapao 2.5 x 3.0 junto a parede norte)
        slab_z = 3.8
        hx0, hx1 = cx - 1.25, cx + 1.25
        hy1 = y1 - WALL_T
        hy0 = hy1 - 3.0
        ix0, ix1 = x0 + WALL_T, x1 - WALL_T
        iy0, iy1 = y0 + WALL_T, y1 - WALL_T
        t = 0.25
        box(f"{tag}_Slab_L1_A_LOD0", ((ix0 + ix1) / 2, (iy0 + hy0) / 2, slab_z - t / 2), (ix1 - ix0, hy0 - iy0, t), "high", coll, atlas, "Building")
        box(f"{tag}_Slab_L1_B_LOD0", ((ix0 + hx0) / 2, (hy0 + hy1) / 2, slab_z - t / 2), (hx0 - ix0, hy1 - hy0, t), "high", coll, atlas, "Building")
        box(f"{tag}_Slab_L1_C_LOD0", ((hx1 + ix1) / 2, (hy0 + hy1) / 2, slab_z - t / 2), (ix1 - hx1, hy1 - hy0, t), "high", coll, atlas, "Building")
    # telhado jogavel com beiral
    box(f"{tag}_Roof_Playable_LOD0", (cx, cy, top + 0.15), (sx + 0.6, sy + 0.6, 0.3), "high", coll, atlas, "Building")
    # platibanda baixa (0.5 m) nas bordas do telhado, com vao de acesso
    pz = top + 0.3
    for s, (axis, fixed, a0, a1) in sides.items():
        if s == "+y":
            # vao de 3 m para acesso por passarela/rampa
            c = cx
            segs = [(a0 - 0.3, c - 1.5), (c + 1.5, a1 + 0.3)]
        else:
            segs = [(a0 - 0.3, a1 + 0.3)] if axis == "x" else [(a0, a1)]
        for k, (s0, s1) in enumerate(segs):
            if s1 - s0 < 0.05:
                continue
            c = (s0 + s1) / 2
            if axis == "x":
                box(f"{tag}_Parapet_{s.replace('+','P').replace('-','N')}{k}_LOD0", (c, fixed, pz + 0.25), (s1 - s0, 0.25, 0.5), "high", coll, atlas, "Building")
            else:
                box(f"{tag}_Parapet_{s.replace('+','P').replace('-','N')}{k}_LOD0", (fixed, c, pz + 0.25), (0.25, s1 - s0, 0.5), "high", coll, atlas, "Building")
    return top

# ----------------------------------------------------------------- rampas
def ramp(name, p_low, p_high, width, coll="06_Flank_Ramps_Catwalks", atlas="Atlas_Urban", mat="high", thickness=0.35):
    """Rampa solida (prisma) da superficie p_low ate p_high (topos). Largura perpendicular ao eixo XY."""
    a = Vector(p_low); b = Vector(p_high)
    d = Vector((b.x - a.x, b.y - a.y, 0))
    L = d.length
    d.normalize()
    perp = Vector((-d.y, d.x, 0)) * (width / 2)
    # estende um pouco para baixo para assentar
    verts = []
    for p, top in ((a, True), (b, True)):
        pass
    za_bot = a.z - thickness
    zb_bot = b.z - thickness
    # base inferior no chao do ponto baixo para solidez
    v = [
        a - perp, a + perp, b + perp, b - perp,                       # topo 0..3
        Vector((a.x, a.y, za_bot)) - perp, Vector((a.x, a.y, za_bot)) + perp,
        Vector((b.x, b.y, zb_bot)) + perp, Vector((b.x, b.y, zb_bot)) - perp,  # baixo 4..7
    ]
    faces = [(0, 1, 2, 3), (7, 6, 5, 4), (0, 3, 7, 4), (1, 5, 6, 2), (0, 4, 5, 1), (3, 2, 6, 7)]
    o = mesh_obj(name, v, faces, mat, coll, atlas, "Ramp")
    ang = math.degrees(math.atan2(b.z - a.z, L))
    o["slope_deg"] = round(ang, 2)
    o["width_m"] = width
    return o, ang

def ramp_to_height(name, start_xy, direction_xy, rise, angle_deg, width, z_start=0.0, **kw):
    d = Vector((direction_xy[0], direction_xy[1], 0)).normalized()
    run = rise / math.tan(math.radians(angle_deg))
    a = Vector((start_xy[0], start_xy[1], z_start))
    b = a + d * run + Vector((0, 0, rise))
    o, ang = ramp(name, a, b, width, **kw)
    return o, ang, b, run

# ----------------------------------------------------------------- zona urbana: pisos
U = "01_Terrain"
# patio de concreto central
box("Urban_Plaza_Concrete_LOD0", (0, -22, 0.03), (70, 52, 0.06), "urban", U, "Atlas_Urban", "Terrain")
# calcadas / ruas marcadas por desnivel minimo (0.12 m) - legivel e nao trava corrida
box("Urban_Sidewalk_West_LOD0", (-52, -20, 0.06), (16, 70, 0.12), "low", U, "Atlas_Urban", "Terrain")
box("Urban_Sidewalk_East_LOD0", (52, -24, 0.06), (16, 64, 0.12), "low", U, "Atlas_Urban", "Terrain")
box("Urban_Road_South_LOD0", (0, -64, 0.02), (150, 12, 0.04), "urban", U, "Atlas_Urban", "Terrain")

# ----------------------------------------------------------------- POI: Galpao Tatico + Torre de Antena/Radar
P = "02_POI_TowerHangar"
AP = "Atlas_Urban"
# Galpao: 30 x 18 m, pe-direito 9.5 m, telhado duas aguas ate ~11 m
HX0, HX1 = -14.0, 16.0
HY0, HY1 = -8.0, 10.0
HCX, HCY = (HX0 + HX1) / 2, (HY0 + HY1) / 2
HANG_H = 9.5
# paredes com porta de carga ao sul (8 x 6.5) e janelas altas
hang_ops_s = [(-3.0 + HCX - HCX, 0, 0, 0)]
south_ops = [(HCX - 4.0, HCX + 4.0, 0.0, 6.5)]
for k in range(3):
    c = HX0 + 4.0 + k * 11.0
    if abs(c - HCX) < 6.5:
        continue
    south_ops.append((c - 0.8, c + 0.8, 4.6, 6.4))
wall_with_openings("POI_Hangar_Wall_S", "x", HY0 + 0.2, HX0, HX1, 0, HANG_H, 0.4, south_ops, "poi", P, AP, "POI")
north_ops = [(HCX - 2.0, HCX + 2.0, 0.0, 3.2)] + [(HX0 + 5 + k * 10 - 0.8, HX0 + 5 + k * 10 + 0.8, 4.6, 6.4) for k in range(3)]
wall_with_openings("POI_Hangar_Wall_N", "x", HY1 - 0.2, HX0, HX1, 0, HANG_H, 0.4, north_ops, "poi", P, AP, "POI")
side_ops_w = [(HY0 + 4 + k * 5 - 0.8, HY0 + 4 + k * 5 + 0.8, 4.6, 6.4) for k in range(3)]
wall_with_openings("POI_Hangar_Wall_W", "y", HX0 + 0.2, HY0, HY1, 0, HANG_H, 0.4, side_ops_w, "poi", P, AP, "POI")
wall_with_openings("POI_Hangar_Wall_E", "y", HX1 - 0.2, HY0, HY1, 0, HANG_H, 0.4, side_ops_w, "poi", P, AP, "POI")
box("POI_Hangar_Floor_LOD0", (HCX, HCY, 0.05), (HX1 - HX0 - 0.8, HY1 - HY0 - 0.8, 0.1), "urban", P, AP, "POI")

# telhado duas aguas (prisma), cumeeira a 11.0 m
ridge_z = 11.0
eave = 0.6
rx0, rx1 = HX0 - eave, HX1 + eave
ry0, ry1 = HY0 - eave, HY1 + eave
roof_v = [
    (rx0, ry0, HANG_H), (rx1, ry0, HANG_H), (rx1, HCY, ridge_z), (rx0, HCY, ridge_z),
    (rx0, ry1, HANG_H), (rx1, ry1, HANG_H),
    (rx0, ry0, HANG_H - 0.35), (rx1, ry0, HANG_H - 0.35), (rx1, HCY, ridge_z - 0.35), (rx0, HCY, ridge_z - 0.35),
    (rx0, ry1, HANG_H - 0.35), (rx1, ry1, HANG_H - 0.35),
]
roof_f = [
    (0, 1, 2, 3), (3, 2, 5, 4),            # aguas superiores
    (6, 9, 8, 7), (9, 10, 11, 8),          # inferiores
    (0, 6, 7, 1), (4, 5, 11, 10),          # beirais
    (0, 3, 9, 6), (3, 4, 10, 9),           # oitão oeste
    (1, 7, 8, 2), (2, 8, 11, 5),           # oitão leste
]
mesh_obj("POI_Hangar_Roof_Gable_LOD0", roof_v, roof_f, "poi", P, AP, "POI")

# Torre treliçada anexada ao lado leste do galpao (assimetrica)
TX, TY = 22.0, 1.0
LEG = 0.45
HALF = 2.6
TOWER_TOP = 24.0
leg_positions = [(TX - HALF, TY - HALF), (TX + HALF, TY - HALF), (TX + HALF, TY + HALF), (TX - HALF, TY + HALF)]
for i, (lx, ly) in enumerate(leg_positions):
    box(f"POI_Tower_Leg_{i}_LOD0", (lx, ly, TOWER_TOP / 2), (LEG, LEG, TOWER_TOP), "poi", P, AP, "POI")

def beam_between(name, p0, p1, thick, mat, coll, atlas, lod):
    p0 = Vector(p0); p1 = Vector(p1)
    d = p1 - p0
    L = d.length
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(p0 + p1) / 2)
    o = bpy.context.object
    o.scale = (thick, thick, L)
    o.rotation_mode = "QUATERNION"
    o.rotation_quaternion = d.to_track_quat("Z", "Y")
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    o.rotation_mode = "XYZ"
    return _finish(o, name, mat, coll, atlas, lod)

# travessas horizontais e diagonais (trelica) em niveis
brace_levels = [1.9, 5.7, 9.6, 13.5, 17.4, 21.2, 24.0]
for li, z in enumerate(brace_levels):
    for s in range(4):
        a = leg_positions[s]; b = leg_positions[(s + 1) % 4]
        beam_between(f"POI_Tower_Brace_H{li}_{s}_LOD0", (a[0], a[1], z), (b[0], b[1], z), 0.22, "poi", P, AP, "POI")
for li in range(len(brace_levels) - 1):
    z0 = brace_levels[li]; z1 = brace_levels[li + 1]
    for s in range(4):
        a = leg_positions[s]; b = leg_positions[(s + 1) % 4]
        if li % 2 == 0:
            beam_between(f"POI_Tower_Diag_{li}_{s}_LOD0", (a[0], a[1], z0), (b[0], b[1], z1), 0.16, "poi", P, AP, "POI")
        else:
            beam_between(f"POI_Tower_Diag_{li}_{s}_LOD0", (b[0], b[1], z0), (a[0], a[1], z1), 0.16, "poi", P, AP, "POI")

# plataformas intermediarias da torre a 3.8 e 7.6 m
PLAT = 7.2
box("POI_Tower_Platform_3m8_LOD0", (TX, TY, 3.8 - 0.15), (PLAT, PLAT, 0.3), "poi", P, AP, "POI")
box("POI_Tower_Platform_7m6_LOD0", (TX, TY, 7.6 - 0.15), (PLAT, PLAT, 0.3), "poi", P, AP, "POI")
box("POI_Tower_Platform_Top_LOD0", (TX, TY, TOWER_TOP + 0.15), (PLAT + 0.6, PLAT + 0.6, 0.3), "poi", P, AP, "POI")
# guarda-corpos simples (0.9) nas plataformas, com vaos
def railing(tag, cx, cy, size, z, skip_sides=()):
    h = 0.9
    half = size / 2
    sides = {"-y": (cx, cy - half, size, 0.12), "+y": (cx, cy + half, size, 0.12),
             "-x": (cx - half, cy, 0.12, size), "+x": (cx + half, cy, 0.12, size)}
    for s, (x, y, sx, sy) in sides.items():
        if s in skip_sides:
            continue
        box(f"{tag}_Rail_{s.replace('+','P').replace('-','N')}_LOD0", (x, y, z + h / 2), (sx, sy, h), "poi", P, AP, "POI")
railing("POI_Tower_Platform_3m8", TX, TY, PLAT, 3.8, skip_sides=("-y", "-x"))
railing("POI_Tower_Platform_7m6", TX, TY, PLAT, 7.6, skip_sides=("-x", "+y"))
railing("POI_Tower_Platform_Top", TX, TY, PLAT + 0.6, TOWER_TOP + 0.3, skip_sides=())

# cabine tecnica no topo (assimetria) + mastro + antenas + prato de radar
box("POI_Tower_TopCabin_LOD0", (TX - 1.2, TY + 1.0, TOWER_TOP + 0.3 + 1.4), (3.2, 3.0, 2.8), "poi", P, AP, "POI")
mast_base = TOWER_TOP + 0.3
MAST_TOP = 30.0
bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.35, depth=MAST_TOP - mast_base, location=(TX + 1.0, TY - 0.8, (MAST_TOP + mast_base) / 2))
_finish(bpy.context.object, "POI_Antenna_Mast_LOD0", "poi", P, AP, "POI")
for i, z in enumerate([26.2, 27.6, 29.0]):
    box(f"POI_Antenna_Crossbar_{i}_LOD0", (TX + 1.0, TY - 0.8, z), (3.6 - i * 0.7, 0.18, 0.18), "poi", P, AP, "POI")
    box(f"POI_Antenna_CrossbarY_{i}_LOD0", (TX + 1.0, TY - 0.8, z), (0.18, 3.6 - i * 0.7, 0.18), "poi", P, AP, "POI")
# prato de radar parabolico facetado, inclinado, deslocado (silhueta assimetrica)
bpy.ops.mesh.primitive_cone_add(vertices=12, radius1=2.6, radius2=0.25, depth=1.1, location=(TX - 1.6, TY - 2.2, TOWER_TOP + 3.2))
dish = bpy.context.object
dish.rotation_euler = (math.radians(65), 0, math.radians(-35))
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
_finish(dish, "POI_Radar_Dish_LOD0", "poi", P, AP, "POI")
beam_between("POI_Radar_Arm_LOD0", (TX - 1.2, TY - 1.0, TOWER_TOP + 1.6), (TX - 1.6, TY - 2.2, TOWER_TOP + 3.0), 0.25, "poi", P, AP, "POI")

# passarela do telhado do galpao ate a plataforma 7.6? telhado cumeeira 11 m; ponte lateral do galpao
# plataforma de servico no lado leste do galpao a 7.6 (marquise) ligada a torre
box("POI_Hangar_SideDeck_7m6_LOD0", (HX1 + 1.6, TY, 7.6 - 0.15), (3.2, 6.0, 0.3), "poi", P, AP, "POI")

# ----------------------------------------------------------------- predios urbanos modulares
modular_building("Bldg_A_2F_West", -54.0, -38.0, 16.0, 12.0, 2, door_side="-y", win_counts=(3, 2))
modular_building("Bldg_B_1F_South", -8.0, -44.0, 14.0, 10.0, 1, door_side="+y", win_counts=(3, 2))
modular_building("Bldg_C_2F_East", 40.0, -14.0, 14.0, 12.0, 2, door_side="-x", win_counts=(2, 2))
modular_building("Bldg_D_1F_SouthEast", 30.0, -42.0, 12.0, 10.0, 1, door_side="+y", win_counts=(2, 2))

# ----------------------------------------------------------------- coberturas
CL = "04_Cover_Low"
CH = "05_Cover_High"
APC = "Atlas_PropsCover"

# prototipos modulares (instanciaveis)
crate_proto = box_base("Prop_Crate_Tactical_1m1_LOD0", (-20.0, -30.0), (1.2, 1.2, 1.1), 0.06, "low", CL, APC, "CoverLow")
crate_positions = [(-16.5, -30.0), (-20.0, -26.6), (6.0, -26.0), (9.0, -27.5), (6.0, -29.0),
                   (-2.0, -14.0), (24.0, -30.0), (27.0, -30.0), (-44.0, -36.0), (14.0, -52.0),
                   (-30.0, -50.0), (46.0, -30.0), (-8.0, -8.0 + 0)]
for i, (x, y) in enumerate(crate_positions):
    link_instance(crate_proto, f"Prop_Crate_Tactical_1m1_LOD0.{i+1:03d}", (x, y, 0.06 + 1.1 / 2), rot_z=math.radians((i * 17) % 40 - 20))

# muretas de concreto 1.1 m
low_walls = [
    ((-28.0, -34.0), (6.0, 0.45, 1.1), 0),
    ((-10.0, -28.0), (0.45, 5.0, 1.1), 0),
    ((12.0, -20.0), (5.5, 0.45, 1.1), 0),
    ((-24.0, -12.0), (4.5, 0.45, 1.1), math.radians(0)),
    ((20.0, -36.0), (0.45, 6.0, 1.1), 0),
    ((36.0, -30.0), (5.0, 0.45, 1.1), math.radians(20)),
    ((-46.0, -8.0), (0.45, 6.0, 1.1), 0),
    ((2.0, -56.0), (7.0, 0.45, 1.1), 0),
    ((-58.0, -44.0), (5.0, 0.45, 1.1), math.radians(-15)),
    ((50.0, -50.0), (0.45, 5.0, 1.1), 0),
    ((-14.0, -40.0), (4.0, 0.45, 1.1), 0),
    ((30.0, -22.0), (4.5, 0.45, 1.1), 0),
]
for i, ((x, y), s, r) in enumerate(low_walls):
    box_base(f"Cover_LowWall_Concrete_1m1_{i:02d}_LOD0", (x, y), s, 0.0, "low", CL, APC, "CoverLow", rot_z=r)

# sacos / barreiras baixas 1.0 m
for i, (x, y, r) in enumerate([(-4.0, -34.0, 10), (16.0, -30.0, -8), (-34.0, -6.0, 0), (8.0, -38.0, 0)]):
    box_base(f"Cover_Barrier_Low_1m0_{i:02d}_LOD0", (x, y), (3.0, 0.8, 1.0), 0.0, "low", CL, APC, "CoverLow", rot_z=math.radians(r))

# containers 2.6 m (cover alto) - prototipo + instancias
cont_proto = box_base("Prop_Container_6m_High_2m6_LOD0", (-22.0, -44.0), (6.0, 2.44, 2.6), 0.0, "high", CH, APC, "CoverHigh")
# frisos simples para leitura de container (cinza)
for i, (x, y, r, z) in enumerate([
        (-14.0, -44.0, 0, 0.0), (-22.0, -41.4, 0, 0.0),
        (18.0, -14.0, 90, 0.0), (40.0, -30.0, 0, 0.0),
        (-50.0, -26.0, 90, 0.0), (6.0, -16.0, 0, 0.0),
        (24.0, -52.0, 15, 0.0), (-6.0, -20.0, 0, 0.0)]):
    link_instance(cont_proto, f"Prop_Container_6m_High_2m6_LOD0.{i+1:03d}", (x, y, z + 2.6 / 2), rot_z=math.radians(r))
# container empilhado (cover alto 5.2 m) perto do patio
link_instance(cont_proto, "Prop_Container_6m_High_2m6_Stacked_LOD0", (-22.0, -44.0, 2.6), rot_z=0)

# paredoes 3.2 m
high_walls = [
    ((-40.0, -52.0), (10.0, 0.5, 3.2), 0),
    ((44.0, -4.0), (0.5, 9.0, 3.2), 0),
    ((-2.0, -6.0), (8.0, 0.5, 3.0), 0),
    ((54.0, -36.0), (0.5, 8.0, 3.4), 0),
    ((-60.0, -16.0), (0.5, 8.0, 3.2), 0),
    ((14.0, -60.0), (9.0, 0.5, 2.8), 0),
]
for i, ((x, y), s, r) in enumerate(high_walls):
    box_base(f"Cover_HighWall_3m_{i:02d}_LOD0", (x, y), s, 0.0, "high", CH, APC, "CoverHigh", rot_z=r)

# ----------------------------------------------------------------- rampas e passarelas (rotas de flanco verticais)
FR = "06_Flank_Ramps_Catwalks"
ramp_angles = {}

# rampa sul -> telhado Bldg_B (1 andar, 4.1 m topo do telhado incl. laje 0.3)
roofB = 3.8 + 0.3
o, ang, endB, run = ramp_to_height("Ramp_South_To_BldgB_Roof_LOD0", (-8.0, -44.0 - 5.0 - 0.0), (0, -1), roofB, 24.0, 3.0)
# recalcula: quero que a rampa chegue na borda sul do telhado
bpy.data.objects.remove(o, do_unlink=True)
target_y = -44.0 - 5.0 - 0.3  # borda sul do telhado com beiral
run = roofB / math.tan(math.radians(24.0))
o, ang = ramp("Ramp_South_To_BldgB_Roof_LOD0", (-8.0, target_y - run, 0.0), (-8.0, target_y, roofB), 3.0)
ramp_angles["Ramp_South_To_BldgB_Roof"] = ang

# passarela elevada a 3.8 m ligando Bldg A (laje 1o andar nao, telhado 7.9) ... passarela conecta
# plataforma da torre 3.8 ao predio C? Vamos criar passarela leste: torre plataforma 3.8 -> Bldg C nao.
# Passarela oeste-leste ao norte do patio, a 3.8 m, entre Bldg A e lateral do galpao.
CAT_Z = 3.8
# passarela do lado norte: de x=-28 (junto a Bldg A, lado leste) ate x=-14 (galpao oeste), y = 4
def catwalk(name, x0, x1, y0, y1, z, axis_support=True):
    box(f"{name}_Deck_LOD0", ((x0 + x1) / 2, (y0 + y1) / 2, z - 0.15), (x1 - x0, y1 - y0, 0.3), "high", FR, "Atlas_Urban", "Catwalk")
    # guarda-corpos laterais
    if (x1 - x0) >= (y1 - y0):
        for yy in (y0 + 0.06, y1 - 0.06):
            box(f"{name}_Rail_{'S' if yy < (y0+y1)/2 else 'N'}_LOD0", ((x0 + x1) / 2, yy, z + 0.5), (x1 - x0, 0.12, 1.0), "high", FR, "Atlas_Urban", "Catwalk")
    else:
        for xx in (x0 + 0.06, x1 - 0.06):
            box(f"{name}_Rail_{'W' if xx < (x0+x1)/2 else 'E'}_LOD0", (xx, (y0 + y1) / 2, z + 0.5), (0.12, y1 - y0, 1.0), "high", FR, "Atlas_Urban", "Catwalk")
    # pilares
    n = max(2, int((max(x1 - x0, y1 - y0)) // 6) + 1)
    for k in range(n):
        t = k / (n - 1)
        if (x1 - x0) >= (y1 - y0):
            px = x0 + 0.4 + t * (x1 - x0 - 0.8)
            for yy in (y0 + 0.3, y1 - 0.3):
                box(f"{name}_Pillar_{k}_{'a' if yy < (y0+y1)/2 else 'b'}_LOD0", (px, yy, (z - 0.3) / 2), (0.35, 0.35, z - 0.3), "high", FR, "Atlas_Urban", "Catwalk")
        else:
            py = y0 + 0.4 + t * (y1 - y0 - 0.8)
            for xx in (x0 + 0.3, x1 - 0.3):
                box(f"{name}_Pillar_{k}_{'a' if xx < (x0+x1)/2 else 'b'}_LOD0", (xx, py, (z - 0.3) / 2), (0.35, 0.35, z - 0.3), "high", FR, "Atlas_Urban", "Catwalk")

# Passarela norte do patio a 3.8 m: liga a face leste do Bldg A (x=-28) ate a face oeste do galpao... galpao comeca x=-14
# Bldg A ocupa x -44..-28, y -24..-12. Passarela ao longo de y, do norte do Bldg A.
catwalk("Catwalk_West_Flank_3m8", -23.5, -20.5, -12.0, 6.0, CAT_Z)
catwalk("Catwalk_North_3m8", -23.5, -14.0, 3.0, 6.0, CAT_Z)
# rampa de acesso a passarela oeste, vindo do sul, inclinacao 24 graus, largura 3 m
run = CAT_Z / math.tan(math.radians(24.0))
o, ang = ramp("Ramp_West_To_Catwalk_3m8_LOD0", (-22.0, -12.0 - run, 0.0), (-22.0, -12.0, CAT_Z), 3.0)
ramp_angles["Ramp_West_To_Catwalk_3m8"] = ang

# passarela leste a 3.8 ligando plataforma da torre (3.8) ao Bldg C
# torre plataforma vai de TX-3.6 a TX+3.6 => x 18.4..25.6, y -2.6..4.6
catwalk("Catwalk_East_Tower_To_BldgC_3m8", 25.6, 33.0, -1.5, 1.5, CAT_Z)
# Bldg C ocupa x 33..47, y -20..-8. Conectar passarela ate a lateral oeste do Bldg C no nivel 3.8? Bldg C e 2 andares, laje a 3.8 interna.
# rampa leste do chao ate passarela
o, ang = ramp("Ramp_East_To_Catwalk_3m8_LOD0", (29.3, -1.5 - run, 0.0), (29.3, -1.5, CAT_Z), 3.0)
ramp_angles["Ramp_East_To_Catwalk_3m8"] = ang

# rampa para plataforma da torre 3.8 pelo sul
o, ang = ramp("Ramp_Tower_South_To_3m8_LOD0", (TX, TY - PLAT / 2 - run, 0.0), (TX, TY - PLAT / 2, CAT_Z), 3.0)
ramp_angles["Ramp_Tower_South_To_3m8"] = ang

# rampa da plataforma 3.8 para 7.6 ao longo do lado norte da torre? espaco.
rise2 = 7.6 - 3.8
run2 = rise2 / math.tan(math.radians(24.0))
# rampa externa a leste da torre subindo de 3.8 para 7.6, sentido +y
o, ang = ramp("Ramp_Tower_3m8_To_7m6_LOD0", (TX + PLAT / 2 + 1.6, TY - run2 / 2, 3.8), (TX + PLAT / 2 + 1.6, TY + run2 / 2, 7.6), 2.8)
ramp_angles["Ramp_Tower_3m8_To_7m6"] = ang
# patamar de conexao
box("Landing_Tower_East_3m8_LOD0", (TX + PLAT / 2 + 1.6, TY - run2 / 2 - 1.5, 3.8 - 0.15), (2.8, 3.0, 0.3), "high", FR, "Atlas_Urban", "Catwalk")

# ----------------------------------------------------------------- montanha: rochas, neve, rampas
# rochas de cover na encosta
rock_specs = [
    (-8.0, 22.0, 3.2, 2.4, 1.2, 15),
    (4.0, 30.0, 4.0, 3.0, 2.8, -20),
    (18.0, 26.0, 3.0, 2.6, 1.1, 30),
    (30.0, 36.0, 5.0, 3.4, 3.2, 10),
    (10.0, 44.0, 3.6, 2.8, 1.15, -35),
    (40.0, 22.0, 3.4, 2.6, 2.6, 25),
    (-16.0, 34.0, 3.0, 2.2, 1.2, 5),
    (26.0, 50.0, 4.4, 3.2, 3.0, -12),
    (48.0, 40.0, 3.8, 3.0, 1.1, 40),
    (0.0, 54.0, 3.2, 2.6, 2.7, 18),
    (56.0, 56.0, 4.0, 3.0, 1.2, -25),
    (-22.0, 46.0, 3.0, 2.4, 1.1, 8),
]
for i, (x, y, sx, sy, h, r) in enumerate(rock_specs):
    z = H(x, y)
    coll = CL if h <= 1.3 else CH
    mat = "low" if h <= 1.3 else "high"
    box_base(f"Rock_Cover_{'Low' if h <= 1.3 else 'High'}_{i:02d}_LOD0", (x, y), (sx, sy, h + 0.4), z - 0.4, mat, coll, "Atlas_TerrainSnow", "Rock", rot_z=math.radians(r))

# cristas de neve: volumes suaves (icospheres achatadas) em cinza claro
def snow_ridge(name, x, y, sx, sy, sz, rot):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=1.0, location=(x, y, H(x, y) - sz * 0.35))
    o = bpy.context.object
    o.scale = (sx, sy, sz)
    o.rotation_euler = (0, 0, math.radians(rot))
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    return _finish(o, name, "mountain", "01_Terrain", "Atlas_TerrainSnow", "Snow", smooth=True)

for i, (x, y, sx, sy, sz, r) in enumerate([
        (14.0, 40.0, 9.0, 4.0, 1.6, 20),
        (34.0, 48.0, 11.0, 4.5, 1.8, -15),
        (-6.0, 46.0, 8.0, 3.6, 1.4, 35),
        (24.0, 62.0, 12.0, 5.0, 2.0, 5),
        (46.0, 62.0, 8.0, 4.0, 1.5, -30),
        (52.0, 30.0, 7.0, 3.5, 1.3, 60),
        (-12.0, 58.0, 7.5, 3.4, 1.4, 10),
    ]):
    snow_ridge(f"Snow_Ridge_{i:02d}_LOD0", x, y, sx, sy, sz, r)

# rampa de terreno na encosta (rota de flanco pela montanha): do urbano ate um plato
# encontrar altura em (20, 24)
def ramp_on_terrain(name, x, y_start, y_end, width):
    z0 = H(x, y_start)
    z1 = H(x, y_end)
    o, ang = ramp(name, (x, y_start, z0 + 0.05), (x, y_end, z1 + 0.05), width, mat="mountain", atlas="Atlas_TerrainSnow")
    return ang

ramp_angles["Ramp_Mountain_Flank_West"] = ramp_on_terrain("Ramp_Mountain_Flank_West_LOD0", -4.0, 8.0, 24.0, 3.2)
ramp_angles["Ramp_Mountain_Flank_East"] = ramp_on_terrain("Ramp_Mountain_Flank_East_LOD0", 36.0, 6.0, 22.0, 3.2)

# ----------------------------------------------------------------- caverna de cristal
CV = "07_Cave_Crystals"
AC = "Atlas_CrystalCave"
# Entrada: arco rochoso na boca sul do corredor, centrado perto de (-31, 1)
# Arco: dois pilares + lintel facetado. Largura interna ~8 m, altura ~5.6 m
mouth = Vector((-31.0, 1.0))
# direcao do tunel
t_dir = Vector((-34.0 - (-30.0), 12.0 - (-2.0))).normalized()
t_perp = Vector((-t_dir.y, t_dir.x))
yaw = math.atan2(t_dir.y, t_dir.x) - math.pi / 2  # alinhar eixo local X com perp? usaremos rotacao

def cave_block(name, along, side, z, size, rot_extra=0.0, mat="rock"):
    """Bloco posicionado ao longo do caminho da caverna. along = distancia a partir da boca, side = deslocamento lateral."""
    p = mouth + t_dir * along + t_perp * side
    ang = math.atan2(t_dir.y, t_dir.x)
    return box(name, (p.x, p.y, z), size, mat, CV, AC, "Cave", rot_z=ang + rot_extra)

INNER_W = 8.0
ARCH_H = 5.6
PILLAR = 2.4
# pilares da boca
cave_block("Cave_Arch_Pillar_L_LOD0", 0.0, -(INNER_W / 2 + PILLAR / 2), 3.4, (PILLAR, 3.2, 6.8))
cave_block("Cave_Arch_Pillar_R_LOD0", 0.0, +(INNER_W / 2 + PILLAR / 2), 3.4, (PILLAR, 3.2, 6.8))
# lintel
cave_block("Cave_Arch_Lintel_LOD0", 0.0, 0.0, ARCH_H + 1.0, (INNER_W + 2 * PILLAR, 3.4, 2.0))
# blocos de arco chanfrados (facetados) nos cantos superiores internos
cave_block("Cave_Arch_Chamfer_L_LOD0", 0.0, -(INNER_W / 2 - 0.6), ARCH_H - 0.5, (2.0, 3.2, 1.2), rot_extra=0.0)
cave_block("Cave_Arch_Chamfer_R_LOD0", 0.0, +(INNER_W / 2 - 0.6), ARCH_H - 0.5, (2.0, 3.2, 1.2))

# tunel: paredes laterais e teto ao longo do caminho, segmentos
seg_len = 4.0
for i, along in enumerate([3.5, 7.5, 11.5, 15.5, 19.5]):
    cave_block(f"Cave_Tunnel_Wall_L_{i}_LOD0", along, -(INNER_W / 2 + 1.3), 3.2, (2.6, seg_len + 0.2, 6.4))
    cave_block(f"Cave_Tunnel_Wall_R_{i}_LOD0", along, +(INNER_W / 2 + 1.3), 3.2, (2.6, seg_len + 0.2, 6.4))
    cave_block(f"Cave_Tunnel_Ceiling_{i}_LOD0", along, 0.0, ARCH_H + 0.9, (INNER_W + 5.2, seg_len + 0.2, 1.8))

# massa rochosa facetada acima/ao lado da caverna (blocos low-poly irregulares, nao cubos)
def rock_boulder(name, x, y, z, size, rot, mat="rock"):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=1.0, location=(x, y, z))
    o = bpy.context.object
    o.scale = size
    o.rotation_euler = rot
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    # achatar a base para assentar
    return _finish(o, name, mat, CV, AC, "Cave", smooth=False)

_ang_t = math.atan2(t_dir.y, t_dir.x)
for i, (along, side, sx, sy, sz, dz) in enumerate([
        (7.0, -10.5, 4.2, 4.6, 4.2, 2.4), (7.5, 10.8, 4.4, 4.8, 4.6, 2.6),
        (15.0, -11.0, 4.8, 5.2, 5.0, 3.0), (16.0, 11.0, 4.6, 5.4, 5.2, 3.2),
        (11.0, 0.0, 7.6, 5.6, 2.2, 9.2),
        (22.0, -9.5, 4.4, 4.6, 4.6, 2.8), (23.0, 9.5, 4.4, 4.8, 4.8, 3.0)]):
    p = mouth + t_dir * along + t_perp * side
    rock_boulder(f"Cave_RockMass_{i}_LOD0", p.x, p.y, dz, (sx, sy, sz),
                 (math.radians((i * 23) % 30 - 15), math.radians((i * 17) % 24 - 12), _ang_t + math.radians(i * 31)))

# cristais facetados low-poly
def crystal(name, x, y, z, radius, height, tilt, rot, sides=6):
    bpy.ops.mesh.primitive_cone_add(vertices=sides, radius1=radius, radius2=radius * 0.18, depth=height, location=(0, 0, 0))
    o = bpy.context.object
    # base em z
    o.location = (x, y, z + height / 2 * math.cos(tilt))
    o.rotation_euler = (tilt, 0, rot)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    # desloca para a base ficar proxima de z
    return _finish(o, name, "crystal", CV, AC, "Crystal")

def crystal_cluster(tag, cx, cy, n, scale=1.0, spread=1.6):
    z = H(cx, cy)
    for k in range(n):
        a = k * 2.399
        rr = spread * math.sqrt(k / max(1, n))
        x = cx + math.cos(a) * rr
        y = cy + math.sin(a) * rr
        hgt = (2.2 + (k % 3) * 1.1) * scale
        rad = (0.45 + (k % 2) * 0.2) * scale
        tilt = math.radians(8 + (k * 13) % 22)
        crystal(f"Crystal_{tag}_{k:02d}_LOD0", x, y, H(x, y) - 0.15, rad, hgt, tilt, a)

# clusters externos na boca e internos / saida do flanco
crystal_cluster("Mouth_L", -36.5, -2.0, 5, 1.15, 1.8)
crystal_cluster("Mouth_R", -25.5, -1.0, 4, 1.0, 1.5)
crystal_cluster("Inside_A", -35.0, 12.0, 4, 0.9, 1.3)
crystal_cluster("Inside_B", -39.5, 22.0, 5, 1.05, 1.6)
crystal_cluster("Exit_Flank", -52.0, 36.0, 6, 1.25, 2.2)
crystal_cluster("Exit_Flank_B", -60.0, 40.0, 4, 0.9, 1.5)

# cristais como cover: alguns clusters com altura de cover baixo/alto ja dados pelas alturas

# ----------------------------------------------------------------- manequins de escala 1.8 m
SR = "08_Scale_Ref_Jade"

def mannequin(name, x, y, z, face=0.0):
    parts = []
    def cyl(nm, loc, r, depth, verts=8):
        bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=depth, location=loc)
        return bpy.context.object
    # pes no z, altura total 1.8
    parts.append(cyl("leg", (x - 0.11, y, z + 0.42), 0.075, 0.84))
    parts.append(cyl("leg", (x + 0.11, y, z + 0.42), 0.075, 0.84))
    bpy.ops.mesh.primitive_cube_add(size=1, location=(x, y, z + 1.12))
    torso = bpy.context.object
    torso.scale = (0.42, 0.24, 0.58)
    bpy.ops.object.transform_apply(scale=True)
    parts.append(torso)
    parts.append(cyl("arm", (x - 0.27, y, z + 1.10), 0.055, 0.62))
    parts.append(cyl("arm", (x + 0.27, y, z + 1.10), 0.055, 0.62))
    bpy.ops.mesh.primitive_uv_sphere_add(segments=10, ring_count=6, radius=0.13, location=(x, y, z + 1.8 - 0.13))
    parts.append(bpy.context.object)
    for p in parts:
        p.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    o = bpy.context.object
    o.rotation_euler = (0, 0, face)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    o = _finish(o, name, "scale", SR, "Atlas_PropsCover", "ScaleRef")
    o["height_m"] = 1.8
    o["note"] = "Referencia de escala humana 1.8 m (capsula de colisao da Jade no Godot: 1.56 m)"
    return o

mannequin("ScaleRef_Jade_1m8_LowCover_LOD0", -18.2, -28.2, 0.06, face=math.radians(200))
mannequin("ScaleRef_Jade_1m8_HangarDoor_LOD0", 1.0, -10.5, 0.0, face=math.radians(180))
mannequin("ScaleRef_Jade_1m8_CaveMouth_LOD0", -30.0, -4.5, 0.0, face=0.0)

# ----------------------------------------------------------------- luzes e cameras
LC = "99_Lighting_Cameras"
sun_data = bpy.data.lights.new("Sun_Neutral", "SUN")
sun_data.energy = 3.2
sun_data.angle = math.radians(4.0)
sun_data.color = (1, 1, 1)
sun = bpy.data.objects.new("Sun_Neutral", sun_data)
LC_c = COLLS[LC]
LC_c.objects.link(sun)
sun.rotation_euler = (math.radians(48), math.radians(8), math.radians(-35))

world = bpy.data.worlds.new("World_Grey")
scene.world = world
world.use_nodes = True
bg = world.node_tree.nodes.get("Background")
bg.inputs["Color"].default_value = (0.75, 0.75, 0.75, 1)
bg.inputs["Strength"].default_value = 0.55

def camera(name, loc, target, lens=35, ortho=None):
    cd = bpy.data.cameras.new(name)
    cd.lens = lens
    cd.clip_end = 2000
    if ortho:
        cd.type = "ORTHO"
        cd.ortho_scale = ortho
    c = bpy.data.objects.new(name, cd)
    LC_c.objects.link(c)
    c.location = loc
    d = Vector(target) - Vector(loc)
    c.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    return c

cam1 = camera("Cam_Preview1_Aerial", (-112, -128, 92), (-4, -2, 3), lens=40)
cam2 = camera("Cam_Preview2_Player", (12.0, -55.0, 1.9), (4.0, -2.0, 7.5), lens=22)
cam3 = camera("Cam_Preview3_Transition", (-31.0, -30.0, 2.2), (-31.0, 6.0, 3.6), lens=24)

# ----------------------------------------------------------------- render setup
scene.render.engine = "CYCLES"
scene.cycles.samples = 96
scene.cycles.use_denoising = True
scene.cycles.device = "CPU"
scene.render.resolution_x, scene.render.resolution_y = RES
scene.render.resolution_percentage = 100
scene.render.image_settings.file_format = "PNG"
scene.render.image_settings.color_mode = "RGB"
scene.view_settings.view_transform = "Standard"
scene.view_settings.look = "None"
scene.render.film_transparent = False

# ----------------------------------------------------------------- salvar e exportar
blend_path = os.path.join(OUT, "blockout_ilha.blend")
bpy.ops.wm.save_as_mainfile(filepath=blend_path)

glb_path = os.path.join(OUT, "blockout_ilha.glb")
bpy.ops.export_scene.gltf(
    filepath=glb_path,
    export_format="GLB",
    use_selection=False,
    export_cameras=False,
    export_lights=False,
    export_extras=True,
    export_apply=True,
    export_yup=True,
    collection="",
)
# a exportacao inclui tudo; remover luz/camera se exportadas nao e necessario pois flags acima.
# Garantir que colecao 99 nao va: exportador nao tem exclusao por colecao simples; vamos checar depois.

if RENDER:
    for cam, fn in ((cam1, "blockout_preview_1.png"), (cam2, "blockout_preview_2.png"), (cam3, "blockout_preview_3.png")):
        scene.camera = cam
        scene.render.filepath = os.path.join(OUT, fn)
        bpy.ops.render.render(write_still=True)

# estatisticas
tris = 0
verts_n = 0
objs = 0
for c in COLLS.values():
    for o in c.objects:
        if o.type == "MESH":
            objs += 1
            me = o.data
            me.calc_loop_triangles()
            tris += len(me.loop_triangles)
            verts_n += len(me.vertices)
print("BLOCKOUT_STATS", json.dumps({"mesh_objects": objs, "vertices": verts_n, "triangles": tris}))
for k, v in ramp_angles.items():
    print("RAMP", k, round(v, 2))
print("DONE")
