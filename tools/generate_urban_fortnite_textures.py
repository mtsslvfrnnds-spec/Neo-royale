#!/usr/bin/env python3
"""
Gera texturas PBR seamless estilo Fortnite (512x512, mobile-first) em
/workspace/neo-royale-godot/assets/textures/buildings/:
  1. plaster_wall_{albedo,normal,roughness}.png
  2. asphalt_road_{albedo,normal,roughness}.png
  3. sidewalk_tiles_{albedo,normal,roughness}.png
  4. neon_panel_{albedo,normal,roughness,emissive}.png
"""
import os
import numpy as np
from PIL import Image, ImageDraw

OUT_DIR = "/workspace/neo-royale-godot/assets/textures/buildings"
os.makedirs(OUT_DIR, exist_ok=True)
SIZE = 512


def tileable_noise(size: int, freq: int, seed: int = 0) -> np.ndarray:
    """Ruído periódico smooth 2D [0, 1] 100% seamless via interpolação bilinear periódica."""
    rng = np.random.default_rng(seed)
    grid = rng.random((freq, freq), dtype=np.float32)
    coords = np.linspace(0, freq, size, endpoint=False, dtype=np.float32)
    x0 = np.floor(coords).astype(np.int32) % freq
    x1 = (x0 + 1) % freq
    tx = coords - np.floor(coords)
    # Smoothstep
    sx = tx * tx * (3.0 - 2.0 * tx)
    sy = sx[:, None]
    sx = sx[None, :]
    c00 = grid[x0[:, None], x0[None, :]]
    c10 = grid[x0[:, None], x1[None, :]]
    c01 = grid[x1[:, None], x0[None, :]]
    c11 = grid[x1[:, None], x1[None, :]]
    top = c00 * (1.0 - sx) + c10 * sx
    bot = c01 * (1.0 - sx) + c11 * sx
    return top * (1.0 - sy) + bot * sy


def fbm_seamless(size: int, freqs=(4, 8, 16, 32), weights=(0.45, 0.30, 0.16, 0.09), seed: int = 1) -> np.ndarray:
    acc = np.zeros((size, size), dtype=np.float32)
    wsum = 0.0
    for i, (f, w) in enumerate(zip(freqs, weights)):
        acc += w * tileable_noise(size, f, seed=seed + i * 97)
        wsum += w
    return acc / max(wsum, 1e-6)


def height_to_normal(height: np.ndarray, strength: float = 2.0) -> np.ndarray:
    """Converte heightmap seamless [0,1] em Normal Map OpenGL/Godot (+X dir, +Y cima, +Z fora)."""
    # Periodic central differences
    dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * 0.5 * strength
    dy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * 0.5 * strength
    # OpenGL: Y points up in UV space, image row increases downward -> +dy for ny
    nx = -dx
    ny = dy
    nz = np.ones_like(height)
    length = np.sqrt(nx * nx + ny * ny + nz * nz) + 1e-6
    nx /= length
    ny /= length
    nz /= length
    rgb = np.stack([(nx * 0.5 + 0.5), (ny * 0.5 + 0.5), (nz * 0.5 + 0.5)], axis=-1)
    return np.clip(rgb * 255.0, 0, 255).astype(np.uint8)


def save_rgb(name: str, arr: np.ndarray) -> None:
    Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), mode="RGB").save(
        os.path.join(OUT_DIR, name), optimize=True
    )


def save_gray(name: str, arr01: np.ndarray) -> None:
    g = np.clip(arr01 * 255.0, 0, 255).astype(np.uint8)
    Image.fromarray(g, mode="L").save(os.path.join(OUT_DIR, name), optimize=True)


# ─────────────────────────────────────────────────────────────────────────────
# 1. PLASTER WALL (Reboco estilizado estilo Fortnite, creme-areia neutro #E7DFCE)
# ─────────────────────────────────────────────────────────────────────────────
def build_plaster_wall():
    n_broad = fbm_seamless(SIZE, (4, 8, 16), (0.55, 0.30, 0.15), seed=101)
    # Pinceladas horizontais suaves (anisotrópicas)
    n_brush_x = tileable_noise(SIZE, 6, seed=105)
    n_brush_fine = tileable_noise(SIZE, 24, seed=109)
    n_micro = fbm_seamless(SIZE, (32, 64), (0.6, 0.4), seed=113)

    # Estilização em degraus suaves de pincelada (painterly)
    painterly = 0.55 * n_broad + 0.25 * n_brush_x + 0.12 * n_brush_fine + 0.08 * n_micro
    painterly = np.clip((painterly - 0.5) * 1.15 + 0.5, 0.0, 1.0)
    # Quantização suave mista para look pintado à mão
    quant = np.floor(painterly * 7.0) / 7.0
    p_mix = 0.72 * painterly + 0.28 * quant

    # Micro-relevo de espátula / reboco
    y_idx = np.linspace(0, 2 * np.pi, SIZE, endpoint=False)
    x_idx = np.linspace(0, 2 * np.pi, SIZE, endpoint=False)
    xx, yy = np.meshgrid(x_idx, y_idx)
    trowel = 0.5 + 0.5 * np.sin(xx * 3.0 + np.sin(yy * 2.0) * 1.2) * np.cos(yy * 4.0)
    height = np.clip(0.55 * p_mix + 0.25 * n_micro + 0.20 * trowel, 0.0, 1.0)

    # Base neutra quente #E7DFCE (231, 223, 206) -> permite tinting vibrante por cidade
    base = np.array([231.0, 223.0, 206.0], dtype=np.float32)
    warm_hi = np.array([245.0, 240.0, 228.0], dtype=np.float32)
    cool_lo = np.array([203.0, 194.0, 178.0], dtype=np.float32)

    albedo = np.zeros((SIZE, SIZE, 3), dtype=np.float32)
    t = p_mix[:, :, None]
    albedo = cool_lo * (1.0 - t) + warm_hi * t
    albedo = 0.55 * albedo + 0.45 * base

    # Linhas horizontais muito sutis de junta de reboco (estilo fachada arquitetônica)
    for row in [0, SIZE // 2]:
        dist = np.minimum(np.abs(np.arange(SIZE) - row), SIZE - np.abs(np.arange(SIZE) - row))
        seam = np.exp(-((dist / 2.2) ** 2))[:, None]
        albedo -= seam[:, :, None] * 14.0
        height -= seam * 0.22

    rough = np.clip(0.76 + (0.5 - p_mix) * 0.16 + (n_micro - 0.5) * 0.08, 0.62, 0.92)

    save_rgb("plaster_wall_albedo.png", albedo)
    save_rgb("plaster_wall_normal.png", height_to_normal(height, strength=2.6))
    save_gray("plaster_wall_roughness.png", rough)


# ─────────────────────────────────────────────────────────────────────────────
# 2. ASPHALT ROAD (Asfalto estilizado Fortnite #4A535E / #3E4650)
# ─────────────────────────────────────────────────────────────────────────────
def build_asphalt_road():
    from PIL import ImageFilter

    rng = np.random.default_rng(2027)
    ss = 2
    n = SIZE * ss

    def mask():
        return Image.new("L", (n, n), 0)

    def polygon(draw, pts, fill):
        for ox in (-n, 0, n):
            for oy in (-n, 0, n):
                draw.polygon([(x * ss + ox, y * ss + oy) for x, y in pts], fill=int(fill))

    def line(draw, pts, width, fill):
        for ox in (-n, 0, n):
            for oy in (-n, 0, n):
                p = [(x * ss + ox, y * ss + oy) for x, y in pts]
                draw.line(p, fill=int(fill), width=max(1, int(round(width * ss))), joint="curve")

    def down(im):
        return np.asarray(im.resize((SIZE, SIZE), Image.Resampling.LANCZOS), dtype=np.float32) / 255.0

    broad = fbm_seamless(SIZE, (3, 5, 9), (0.5, 0.32, 0.18), seed=201)
    broad = np.clip((broad - broad.min()) / (broad.max() - broad.min()), 0, 1)
    grit = fbm_seamless(SIZE, (24, 48, 96), (0.45, 0.35, 0.20), seed=207)

    # Pinceladas largas e assimetricas: legiveis mesmo a distancia.
    strokes_dark = mask()
    strokes_light = mask()
    dd, dl = ImageDraw.Draw(strokes_dark), ImageDraw.Draw(strokes_light)
    for i in range(75):
        cx, cy = rng.uniform(0, SIZE, 2)
        length = rng.uniform(30, 115)
        width = rng.uniform(8, 24)
        angle = rng.normal(np.pi * 0.5, 0.22)
        u = np.array([np.cos(angle), np.sin(angle)])
        v = np.array([-u[1], u[0]])
        c = np.array([cx, cy])
        pts = [c-u*length*.5, c-u*length*.25+v*width*.45, c+u*length*.30+v*width*.5,
               c+u*length*.5+v*width*.1, c+u*length*.2-v*width*.5, c-u*length*.3-v*width*.35]
        polygon(dl if i % 2 else dd, [tuple(p) for p in pts], rng.integers(100, 230))

    # Duas trilhas curvas de pneus, em pinceladas interrompidas.
    tires = mask()
    dt = ImageDraw.Draw(tires)
    for lane in range(2):
        base = 125 if lane == 0 else 355
        for track in (-24, 24):
            for seg in range(3):
                start = seg * 170 + rng.uniform(-12, 12)
                pts = []
                for k in range(18):
                    y = start + k * 7.0
                    x = base + track + 22*np.sin(2*np.pi*y/SIZE + lane*1.7)
                    pts.append((float(x), float(y)))
                line(dt, pts, rng.uniform(8, 14), rng.integers(115, 190))

    # Agregado estilizado em lascas poligonais, com face iluminada.
    chips_dark, chips_light, chips_mid = mask(), mask(), mask()
    drawers = [ImageDraw.Draw(chips_dark), ImageDraw.Draw(chips_light), ImageDraw.Draw(chips_mid)]
    for i in range(620):
        cx, cy = rng.uniform(0, SIZE, 2)
        r = rng.uniform(2.6, 6.5) if i < 520 else rng.uniform(6.5, 10.5)
        count = int(rng.integers(5, 8))
        angles = np.linspace(0, 2*np.pi, count, endpoint=False) + rng.uniform(0, 2*np.pi)
        stretch = rng.uniform(.55, 1.35)
        pts = []
        for a in angles:
            rr = r * rng.uniform(.7, 1.2)
            pts.append((cx + np.cos(a)*rr*stretch, cy + np.sin(a)*rr))
        kind = int(rng.choice([0, 1, 2], p=[.32, .38, .30]))
        polygon(drawers[kind], pts, rng.integers(175, 256))

    # Rachaduras angulares pintadas, com ramificacoes curtas.
    cracks = mask()
    cr = ImageDraw.Draw(cracks)
    crack_paths = [
        [(65, 70), (91, 94), (87, 117), (119, 137), (143, 132), (158, 161), (190, 175), (198, 199)],
        [(119, 137), (111, 163), (124, 184), (117, 207)],
        [(337, 45), (350, 76), (340, 98), (369, 119), (394, 116), (412, 143), (445, 151)],
        [(369, 119), (365, 145), (378, 162)],
        [(245, 270), (270, 291), (263, 315), (290, 332), (316, 327), (335, 354), (370, 367), (381, 394)],
        [(290, 332), (278, 360), (289, 383), (275, 407)],
        [(72, 350), (100, 343), (121, 363), (144, 358), (158, 382), (184, 390)],
        [(425, 432), (447, 449), (476, 444), (501, 462), (526, 459)],
        [(220, 455), (239, 478), (235, 500), (251, 525)],
    ]
    for i, path in enumerate(crack_paths):
        main = i in (0, 2, 4)
        for j in range(len(path)-1):
            taper = 1.0 - .55 * j / max(1, len(path)-1)
            line(cr, [path[j], path[j+1]], (5.2 if main else 3.5) * taper, 255)

    sd, sl = down(strokes_dark), down(strokes_light)
    tire = down(tires.filter(ImageFilter.GaussianBlur(1.5)))
    cd, cl, cm = [down(m) for m in (chips_dark, chips_light, chips_mid)]
    crack = down(cracks)
    # Borda clara deslocada ao lado da fissura.
    crack_lip = np.clip(np.roll(np.roll(crack, 2, axis=0), 2, axis=1) - crack, 0, 1)

    dark = np.array([43.0, 53.0, 66.0], dtype=np.float32)
    light = np.array([83.0, 96.0, 111.0], dtype=np.float32)
    albedo = dark + (light-dark) * broad[:, :, None]
    albedo += ((grit-.5)*20)[:, :, None]

    def blend(color, amount):
        nonlocal albedo
        a = np.clip(amount, 0, 1)[:, :, None]
        albedo = albedo*(1-a) + np.array(color, dtype=np.float32)*a

    blend([35, 44, 57], sd*.65)
    blend([105, 117, 128], sl*.65)
    blend([30, 36, 46], tire*.65)
    blend([30, 37, 47], cd*.85)
    blend([157, 164, 166], cl*.92)
    blend([111, 119, 124], cm*.85)
    blend([116, 127, 137], crack_lip*.65)
    blend([22, 27, 35], crack*.95)

    height = .40 + .10*(broad-.5) + .10*(grit-.5)
    height += .24*cl + .17*cm - .15*cd - .32*crack - .04*tire
    height = np.asarray(Image.fromarray(np.clip(height*255, 0, 255).astype(np.uint8)).filter(
        ImageFilter.GaussianBlur(.55)), dtype=np.float32) / 255.0

    rough = .88 + .08*(broad-.5)
    rough -= .34*tire + .23*cl + .12*cm + .08*sl
    rough += .10*crack + .06*cd
    rough = np.clip(rough, .38, .98)

    save_rgb("asphalt_road_albedo.png", albedo)
    save_rgb("asphalt_road_normal.png", height_to_normal(height, strength=4.2))
    save_gray("asphalt_road_roughness.png", rough)


# ─────────────────────────────────────────────────────────────────────────────
# 3. SIDEWALK TILES (Lajotas de calçada e piso interno #BFC5CB / #AEB5BC)
# ─────────────────────────────────────────────────────────────────────────────
def build_sidewalk_tiles():
    tiles = 4
    tile_sz = SIZE // tiles
    yy, xx = np.mgrid[0:SIZE, 0:SIZE]
    tx = (xx // tile_sz).astype(np.int32)
    ty = (yy // tile_sz).astype(np.int32)
    lx = (xx % tile_sz).astype(np.float32) / tile_sz
    ly = (yy % tile_sz).astype(np.float32) / tile_sz

    # Distância até a borda da lajota (para rejunte + chanfro)
    edge_x = np.minimum(lx, 1.0 - lx)
    edge_y = np.minimum(ly, 1.0 - ly)
    edge = np.minimum(edge_x, edge_y)

    grout_w = 0.026
    bevel_w = 0.075
    grout_mask = np.clip(1.0 - edge / grout_w, 0.0, 1.0)
    bevel = np.clip((edge - grout_w) / (bevel_w - grout_w), 0.0, 1.0)

    # Variação tonal sutil por lajota
    rng = np.random.default_rng(303)
    tile_tone = rng.uniform(-0.06, 0.06, size=(tiles, tiles)).astype(np.float32)
    per_tile = tile_tone[ty, tx]

    n_surf = fbm_seamless(SIZE, (8, 16, 32), (0.5, 0.3, 0.2), seed=311)
    n_micro = tileable_noise(SIZE, 64, seed=317)

    base_hi = np.array([202.0, 208.0, 214.0], dtype=np.float32)
    base_lo = np.array([170.0, 177.0, 185.0], dtype=np.float32)
    grout_col = np.array([112.0, 118.0, 126.0], dtype=np.float32)

    t = np.clip(0.5 + (n_surf - 0.5) * 0.75 + per_tile, 0.0, 1.0)[:, :, None]
    albedo = base_lo * (1.0 - t) + base_hi * t
    # Highlight suave no chanfro estilo Fortnite
    bevel_hi = np.clip(1.0 - np.abs(edge - 0.055) / 0.025, 0.0, 1.0)[:, :, None] * 14.0
    albedo += bevel_hi * (1.0 - grout_mask[:, :, None])
    # Rejunte mais escuro
    albedo = albedo * (1.0 - grout_mask[:, :, None]) + grout_col * grout_mask[:, :, None]

    height = np.clip(0.75 * bevel + 0.15 * n_surf + 0.10 * n_micro - grout_mask * 0.65, 0.0, 1.0)
    rough = np.clip(0.74 + (0.5 - n_surf) * 0.12 + grout_mask * 0.18, 0.58, 0.95)

    save_rgb("sidewalk_tiles_albedo.png", albedo)
    save_rgb("sidewalk_tiles_normal.png", height_to_normal(height, strength=3.6))
    save_gray("sidewalk_tiles_roughness.png", rough)


# ─────────────────────────────────────────────────────────────────────────────
# 4. NEON PANEL (Painéis futuristas Cidade Neon #344459 / #263345 + Emissivo)
# ─────────────────────────────────────────────────────────────────────────────
def build_neon_panel():
    yy, xx = np.mgrid[0:SIZE, 0:SIZE]
    u = xx.astype(np.float32) / SIZE
    v = yy.astype(np.float32) / SIZE

    # Grade arquitetônica assimétrica futurista (2 colunas x 4 painéis horizontais)
    gx = np.minimum(np.abs((u * 2.0) % 1.0), 1.0 - np.abs((u * 2.0) % 1.0))
    gy = np.minimum(np.abs((v * 4.0) % 1.0), 1.0 - np.abs((v * 4.0) % 1.0))
    seam_x = np.clip(1.0 - gx / 0.018, 0.0, 1.0)
    seam_y = np.clip(1.0 - gy / 0.022, 0.0, 1.0)
    seam = np.maximum(seam_x, seam_y)

    # Sub-painel chanfrado interno
    inner_edge = np.minimum(gx, gy)
    bevel = np.clip((inner_edge - 0.018) / 0.032, 0.0, 1.0)

    n_metal = fbm_seamless(SIZE, (6, 16, 32), (0.55, 0.30, 0.15), seed=401)
    # Brushed horizontal sutil
    n_brush = tileable_noise(SIZE, 32, seed=409) * 0.5 + tileable_noise(SIZE, 64, seed=413) * 0.5

    col_lo = np.array([38.0, 51.0, 69.0], dtype=np.float32)   # #263345
    col_hi = np.array([58.0, 76.0, 99.0], dtype=np.float32)   # #3A4C63
    seam_col = np.array([20.0, 28.0, 40.0], dtype=np.float32)

    # Alterna tom entre faixas horizontais
    band = ((yy // (SIZE // 4)) % 2).astype(np.float32)
    t = np.clip(0.55 * n_metal + 0.25 * n_brush + 0.20 * band, 0.0, 1.0)[:, :, None]
    albedo = col_lo * (1.0 - t) + col_hi * t
    # Edge highlight metálico nas bordas dos painéis
    edge_hi = np.clip(1.0 - np.abs(inner_edge - 0.038) / 0.016, 0.0, 1.0)[:, :, None] * 18.0
    albedo += edge_hi * (1.0 - seam[:, :, None])
    albedo = albedo * (1.0 - seam[:, :, None]) + seam_col * seam[:, :, None]

    # Filetes emissivos ciano (#38F2FF) e magenta (#FF4FD8) super limpos!
    emissive = np.zeros((SIZE, SIZE, 3), dtype=np.float32)
    # Filete ciano fino próximo ao topo da faixa 1 e 3
    cyan_line = (
        np.exp(-(((v - 0.25) / 0.009) ** 2))
        + np.exp(-(((v - 0.75) / 0.009) ** 2))
    )
    # Filete magenta fino próximo ao meio
    mag_line = np.exp(-(((v - 0.50) / 0.007) ** 2)) * (np.abs(u - 0.5) < 0.38).astype(np.float32)
    # Pequenos LEDs verticais nas juntas
    led_dots = np.exp(-(((u - 0.5) / 0.008) ** 2)) * np.clip(np.sin(v * 4.0 * np.pi) ** 8, 0.0, 1.0)

    cyan_col = np.array([56.0, 242.0, 255.0], dtype=np.float32)
    mag_col = np.array([255.0, 79.0, 216.0], dtype=np.float32)

    emissive += cyan_line[:, :, None] * cyan_col * 0.95
    emissive += mag_line[:, :, None] * mag_col * 0.85
    emissive += led_dots[:, :, None] * cyan_col * 0.60

    # Pinta também o filete levemente no albedo para boa leitura mesmo sem bloom
    albedo = np.clip(albedo + emissive * 0.35, 0.0, 255.0)

    height = np.clip(0.70 * bevel + 0.18 * n_metal + 0.12 * n_brush - seam * 0.60, 0.0, 1.0)
    rough = np.clip(0.46 + (0.5 - n_metal) * 0.14 + seam * 0.25 - np.clip(cyan_line + mag_line, 0, 1) * 0.25, 0.22, 0.85)

    save_rgb("neon_panel_albedo.png", albedo)
    save_rgb("neon_panel_normal.png", height_to_normal(height, strength=3.4))
    save_gray("neon_panel_roughness.png", rough)
    save_rgb("neon_panel_emissive.png", emissive)


if __name__ == "__main__":
    build_plaster_wall()
    build_asphalt_road()
    build_sidewalk_tiles()
    build_neon_panel()
    print("[OK] Generated 13 urban Fortnite PBR textures in", OUT_DIR)
