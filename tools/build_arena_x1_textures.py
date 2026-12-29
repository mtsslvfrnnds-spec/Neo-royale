#!/usr/bin/env python3
"""Gera texturas estilizadas táticas para a Arena X1 do Neo Royale (mobile 90 FPS)."""
import math
import os
import random
from PIL import Image, ImageDraw, ImageFilter

OUT_DIR = "/workspace/neo-royale-godot/assets/textures/arena_x1"
os.makedirs(OUT_DIR, exist_ok=True)


def add_subtle_grunge(img: Image.Image, strength: int = 8, seed: int = 42) -> Image.Image:
    rng = random.Random(seed)
    w, h = img.size
    noise = Image.new("RGB", (w // 2, h // 2))
    px = noise.load()
    for y in range(h // 2):
        for x in range(w // 2):
            v = 128 + rng.randint(-strength, strength)
            px[x, y] = (v, v, v)
    noise = noise.resize((w, h), Image.Resampling.BILINEAR)
    base = img.convert("RGB")
    bp = base.load()
    np_ = noise.load()
    for y in range(h):
        for x in range(w):
            r, g, b = bp[x, y]
            d = np_[x, y][0] - 128
            bp[x, y] = (
                max(0, min(255, r + d)),
                max(0, min(255, g + d)),
                max(0, min(255, b + d)),
            )
    return base


def build_floor_concrete():
    size = 1024
    img = Image.new("RGB", (size, size), (126, 136, 147))
    draw = ImageDraw.Draw(img)

    # 4x4 placas modulares de concreto com variação sutil de tom
    cells = 4
    step = size // cells
    tones = [
        (130, 140, 151), (122, 132, 143), (128, 138, 149), (120, 130, 141),
        (124, 134, 145), (132, 142, 153), (121, 131, 142), (129, 139, 150),
    ]
    for cy in range(cells):
        for cx in range(cells):
            x0, y0 = cx * step, cy * step
            x1, y1 = x0 + step, y0 + step
            col = tones[(cy * 3 + cx) % len(tones)]
            draw.rectangle([x0 + 3, y0 + 3, x1 - 3, y1 - 3], fill=col)
            # Chanfro claro interno no topo/esquerda e sombra embaixo/direita
            draw.line([x0 + 5, y0 + 5, x1 - 5, y0 + 5], fill=(154, 164, 175), width=2)
            draw.line([x0 + 5, y0 + 5, x0 + 5, y1 - 5], fill=(148, 158, 169), width=2)
            draw.line([x0 + 5, y1 - 5, x1 - 5, y1 - 5], fill=(92, 102, 113), width=2)
            draw.line([x1 - 5, y0 + 5, x1 - 5, y1 - 5], fill=(92, 102, 113), width=2)
            # Parafusos/cantos em aço ardósia
            for px, py in [(x0 + 18, y0 + 18), (x1 - 18, y0 + 18), (x0 + 18, y1 - 18), (x1 - 18, y1 - 18)]:
                draw.ellipse([px - 4, py - 4, px + 4, py + 4], fill=(74, 86, 99))
            # Juntas escuras
            draw.rectangle([x0, y0, x1, y0 + 3], fill=(64, 74, 86))
            draw.rectangle([x0, y0, x0 + 3, y1], fill=(64, 74, 86))

    # Moldura azul-ardósia cruzando o centro da textura
    mid = size // 2
    draw.rectangle([mid - 14, 0, mid + 14, size], fill=(66, 78, 92))
    draw.rectangle([0, mid - 14, size, mid + 14], fill=(66, 78, 92))
    draw.line([mid - 14, 0, mid - 14, size], fill=(48, 58, 70), width=2)
    draw.line([mid + 14, 0, mid + 14, size], fill=(48, 58, 70), width=2)
    draw.line([0, mid - 14, size, mid - 14], fill=(48, 58, 70), width=2)
    draw.line([0, mid + 14, size, mid + 14], fill=(48, 58, 70), width=2)

    img = add_subtle_grunge(img, strength=7, seed=101)
    img.save(os.path.join(OUT_DIR, "floor_concrete.png"), optimize=True)


def build_hazard_stripe():
    size = 512
    img = Image.new("RGB", (size, size), (45, 54, 66))
    draw = ImageDraw.Draw(img)
    stripe_w = 64
    for offset in range(-size, size * 2, stripe_w * 2):
        poly = [
            (offset, 0),
            (offset + stripe_w, 0),
            (offset + stripe_w - size, size),
            (offset - size, size),
        ]
        draw.polygon(poly, fill=(232, 168, 56))
    # Bordas escuras superior e inferior
    draw.rectangle([0, 0, size, 20], fill=(38, 46, 58))
    draw.rectangle([0, size - 20, size, size], fill=(38, 46, 58))
    img = add_subtle_grunge(img, strength=8, seed=102)
    img.save(os.path.join(OUT_DIR, "hazard_stripe.png"), optimize=True)


def build_wall_panel():
    size = 512
    img = Image.new("RGB", (size, size), (156, 166, 176))
    draw = ImageDraw.Draw(img)

    # Friso superior e inferior em aço azul-ardósia escuro (#3E4A59)
    draw.rectangle([0, 0, size, 64], fill=(62, 74, 89))
    draw.rectangle([0, size - 88, size, size], fill=(56, 68, 82))
    draw.line([0, 64, size, 64], fill=(40, 48, 58), width=4)
    draw.line([0, 68, size, 68], fill=(184, 194, 204), width=3)
    draw.line([0, size - 88, size, size - 88], fill=(40, 48, 58), width=4)
    draw.line([0, size - 92, size, size - 92], fill=(118, 128, 138), width=3)

    # Painéis verticais modulares
    for x in [0, 170, 340]:
        draw.rectangle([x, 66, x + 4, size - 88], fill=(92, 102, 114))
        draw.line([x + 6, 70, x + 6, size - 92], fill=(182, 192, 202), width=2)
        # Rebites discretos
        for ry in [92, size - 114]:
            draw.ellipse([x + 22, ry - 4, x + 30, ry + 4], fill=(82, 94, 108))
            draw.ellipse([x + 144, ry - 4, x + 152, ry + 4], fill=(82, 94, 108))

    # Friso horizontal técnico no meio
    draw.rectangle([0, 250, size, 266], fill=(136, 146, 158))
    draw.line([0, 250, size, 250], fill=(96, 106, 118), width=2)
    draw.line([0, 266, size, 266], fill=(180, 190, 200), width=2)

    # Sujeira suave na base
    for y in range(size - 140, size - 88):
        t = (y - (size - 140)) / 52.0
        alpha = int(t * 24)
        for x in range(size):
            r, g, b = img.getpixel((x, y))
            img.putpixel((x, y), (max(0, r - alpha), max(0, g - alpha), max(0, b - alpha)))

    img = add_subtle_grunge(img, strength=7, seed=103)
    img.save(os.path.join(OUT_DIR, "wall_panel.png"), optimize=True)


def build_cover_wall():
    size = 512
    img = Image.new("RGB", (size, size), (154, 164, 174))
    draw = ImageDraw.Draw(img)

    # Moldura metálica azul-ardósia ao redor
    border = 38
    draw.rectangle([0, 0, size, border], fill=(60, 72, 88))
    draw.rectangle([0, size - border, size, size], fill=(54, 66, 80))
    draw.rectangle([0, 0, border, size], fill=(60, 72, 88))
    draw.rectangle([size - border, 0, size, size], fill=(60, 72, 88))

    # Chanfros internos
    draw.rectangle([border, border, size - border, size - border], outline=(42, 50, 62), width=4)
    draw.line([border + 4, border + 4, size - border - 4, border + 4], fill=(186, 196, 206), width=3)
    draw.line([border + 4, border + 4, border + 4, size - border - 4], fill=(178, 188, 198), width=3)

    # Painel central chanfrado
    draw.rectangle([border + 28, border + 28, size - border - 28, size - border - 28], outline=(112, 122, 134), width=3)
    draw.line([size // 2, border + 28, size // 2, size - border - 28], fill=(112, 122, 134), width=3)

    # Detalhe laranja tático nos cantos superiores
    draw.rectangle([10, 10, 66, 26], fill=(224, 134, 44))
    draw.rectangle([size - 66, 10, size - 10, 26], fill=(224, 134, 44))

    # Rebites
    for rx in [18, size - 18]:
        for ry in [80, 180, 280, 380, 440]:
            draw.ellipse([rx - 5, ry - 5, rx + 5, ry + 5], fill=(92, 106, 122))

    img = add_subtle_grunge(img, strength=7, seed=104)
    img.save(os.path.join(OUT_DIR, "cover_wall.png"), optimize=True)


def build_crate(filename: str, base_col, frame_col, accent_col, style: str, seed: int):
    size = 512
    img = Image.new("RGB", (size, size), base_col)
    draw = ImageDraw.Draw(img)

    # Moldura externa grossa
    b = 46
    draw.rectangle([0, 0, size, b], fill=frame_col)
    draw.rectangle([0, size - b, size, size], fill=frame_col)
    draw.rectangle([0, 0, b, size], fill=frame_col)
    draw.rectangle([size - b, 0, size, size], fill=frame_col)
    draw.rectangle([b, b, size - b, size - b], outline=(28, 34, 42), width=5)

    # Cantoneiras reforçadas
    c = 84
    for cx, cy in [(0, 0), (size - c, 0), (0, size - c), (size - c, size - c)]:
        draw.rectangle([cx + 6, cy + 6, cx + c - 6, cy + c - 6], outline=(210, 220, 230), width=2)

    if style == "military":
        # Nervuras horizontais e travas metálicas
        for ry in [145, 225, 305, 385]:
            draw.rectangle([b + 24, ry, size - b - 24, ry + 18], fill=frame_col)
            draw.line([b + 24, ry, size - b - 24, ry], fill=(112, 126, 142), width=2)
        # Travas verticais no topo/base
        for lx in [156, 356]:
            draw.rectangle([lx - 18, 12, lx + 18, 72], fill=accent_col)
            draw.rectangle([lx - 18, size - 72, lx + 18, size - 12], fill=accent_col)
    elif style == "orange":
        # Reforço em X estilizado
        draw.line([b + 24, b + 24, size - b - 24, size - b - 24], fill=frame_col, width=28)
        draw.line([size - b - 24, b + 24, b + 24, size - b - 24], fill=frame_col, width=28)
        draw.line([b + 24, b + 24, size - b - 24, size - b - 24], fill=accent_col, width=10)
        draw.line([size - b - 24, b + 24, b + 24, size - b - 24], fill=accent_col, width=10)
        draw.rectangle([size // 2 - 42, size // 2 - 42, size // 2 + 42, size // 2 + 42], fill=frame_col, outline=accent_col, width=4)
    elif style == "green":
        # Caixa de energia com ícone de raio estilizado no centro
        draw.rectangle([b + 36, b + 36, size - b - 36, size - b - 36], outline=frame_col, width=8)
        # Círculo escuro + raio amarelo-claro
        draw.ellipse([172, 172, 340, 340], fill=frame_col, outline=accent_col, width=6)
        bolt = [(268, 194), (218, 266), (256, 266), (242, 322), (296, 246), (258, 246)]
        draw.polygon(bolt, fill=accent_col)
        # Faixas de trava
        draw.rectangle([b + 40, 14, size - b - 40, 34], fill=accent_col)

    img = add_subtle_grunge(img, strength=7, seed=seed)
    img.save(os.path.join(OUT_DIR, filename), optimize=True)


def build_pallet_wood():
    size = 512
    img = Image.new("RGB", (size, size), (148, 114, 78))
    draw = ImageDraw.Draw(img)
    plank_h = 85
    shades = [(154, 118, 82), (138, 104, 70), (146, 112, 76), (132, 98, 66), (150, 115, 79), (140, 106, 72)]
    for i in range(6):
        y0 = i * plank_h
        y1 = min(size, y0 + plank_h - 6)
        draw.rectangle([0, y0, size, y1], fill=shades[i])
        # Veios sutis
        for vy in range(y0 + 12, y1 - 8, 16):
            draw.line([0, vy, size, vy + 3], fill=(116, 86, 56), width=2)
        # Fresta escura entre tábuas
        draw.rectangle([0, y1, size, min(size, y0 + plank_h)], fill=(62, 44, 28))
        # Pregos
        for nx in [40, 256, 472]:
            draw.ellipse([nx - 4, y0 + 24, nx + 4, y0 + 32], fill=(64, 58, 54))
            draw.ellipse([nx - 4, y1 - 30, nx + 4, y1 - 22], fill=(64, 58, 54))
    img = add_subtle_grunge(img, strength=8, seed=108)
    img.save(os.path.join(OUT_DIR, "pallet_wood.png"), optimize=True)


def build_chainlink_fence():
    size = 512
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    step = 32
    wire_col = (140, 152, 166, 255)
    hi_col = (195, 206, 218, 255)
    for offset in range(-size, size * 2, step):
        draw.line([offset, 0, offset + size, size], fill=wire_col, width=5)
        draw.line([offset + 1, 0, offset + size + 1, size], fill=hi_col, width=2)
        draw.line([offset, size, offset + size, 0], fill=wire_col, width=5)
        draw.line([offset + 1, size, offset + size + 1, 0], fill=hi_col, width=2)
    img.save(os.path.join(OUT_DIR, "chainlink_fence.png"), optimize=True)


if __name__ == "__main__":
    build_floor_concrete()
    build_hazard_stripe()
    build_wall_panel()
    build_cover_wall()
    build_crate("crate_military.png", (62, 76, 94), (42, 52, 66), (138, 152, 168), "military", 105)
    build_crate("crate_orange.png", (218, 128, 42), (72, 54, 42), (242, 182, 92), "orange", 106)
    build_crate("crate_green.png", (92, 118, 72), (48, 60, 44), (235, 212, 96), "green", 107)
    build_pallet_wood()
    build_chainlink_fence()
    print("Generated 9 textures in", OUT_DIR)
