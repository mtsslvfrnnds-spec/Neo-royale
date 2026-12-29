#!/usr/bin/env python3
"""NOVA STUDIO — eclipse circular branco cortado por um feixe diagonal.
Assets PNG transparentes, renderizados com supersampling 4x."""
import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = str(Path(__file__).resolve().parents[1])
FONT = "/usr/share/fonts/truetype/sand-box/google/Montserrat/Montserrat-VariableFont_wght.ttf"
SS = 4
WHITE = (255, 255, 255, 255)
ICON = 1024
ANGLE = -32.0  # inferior-esquerdo -> superior-direito


def font(size, weight):
    f = ImageFont.truetype(FONT, size)
    try:
        f.set_variation_by_axes([weight])
    except Exception:
        try:
            f.set_variation_by_name({700: "Bold", 300: "Light", 400: "Regular"}[weight])
        except Exception:
            pass
    return f


def white_rgba(mask):
    img = Image.new("RGBA", mask.size, (255, 255, 255, 0))
    img.putalpha(mask)
    return img


def make_symbol():
    """Geometria em coordenadas normalizadas de 512 px, rasterizada em 4x."""
    big = ICON * SS
    ring_mask = np.zeros((big, big), dtype=np.uint8)
    full_mask = np.zeros((big, big), dtype=np.uint8)
    slash_mask = np.zeros((big, big), dtype=np.uint8)

    a = math.radians(ANGLE)
    ca, sa = math.cos(a), math.sin(a)
    xs = ((np.arange(big, dtype=np.float32) + 0.5) * (512.0 / big) - 256.0)[None, :]

    # Feixe em forma de lamina: duas pontas agudas e corpo conico.
    start, peak, end = -238.0, 38.0, 238.0
    half = 23.0

    for y0 in range(0, big, 256):
        y1 = min(big, y0 + 256)
        ys = ((np.arange(y0, y1, dtype=np.float32) + 0.5) * (512.0 / big) - 256.0)[:, None]
        u = xs * ca + ys * sa
        v = -xs * sa + ys * ca

        # Eclipse: arco superior-esquerdo mais cheio, inferior-direito mais fino.
        outer = xs * xs + ys * ys <= 184.0 ** 2
        inner = (xs - 10.0) ** 2 + (ys - 10.0) ** 2 <= 158.0 ** 2
        full = outer & ~inner

        width = np.where(
            u <= peak,
            half * (u - start) / (peak - start),
            half * (end - u) / (end - peak),
        )
        slash = (u >= start) & (u <= end) & (np.abs(v) <= width)

        # Recorte negativo limpo, acompanhando o perfil do feixe nas intersecoes.
        cut = np.abs(v) < np.maximum(width, 0.0) + 17.0
        ring = full & ~cut

        ring_mask[y0:y1] = ring.astype(np.uint8) * 255
        full_mask[y0:y1] = full.astype(np.uint8) * 255
        slash_mask[y0:y1] = slash.astype(np.uint8) * 255

    def finish(arr):
        return Image.fromarray(arr).resize((ICON, ICON), Image.Resampling.LANCZOS)

    rm, fm, sm = finish(ring_mask), finish(full_mask), finish(slash_mask)
    ring, full, slash = white_rgba(rm), white_rgba(fm), white_rgba(sm)
    ring.save(f"{ROOT}/assets/ui/nova_studio_ring_white.png")
    full.save(f"{ROOT}/assets/ui/nova_studio_ring_full_white.png")
    slash.save(f"{ROOT}/assets/ui/nova_studio_slash_white.png")

    # Halo branco discreto, usado somente no instante do corte.
    combined = Image.fromarray(np.maximum(np.asarray(rm), np.asarray(sm)))
    small = combined.resize((512, 512), Image.Resampling.LANCZOS)
    glow = small.filter(ImageFilter.GaussianBlur(12))
    glow = glow.point(lambda p: min(255, int(p * 1.35)))
    white_rgba(glow).save(f"{ROOT}/assets/ui/nova_studio_glow_white.png")
    return ring, slash


def text_width(d, text, f, tracking):
    w = 0
    for i, ch in enumerate(text):
        w += d.textlength(ch, font=f)
        if i < len(text) - 1:
            w += tracking
    return w


def draw_tracked(d, cx, y_baseline, text, f, tracking, fill=WHITE):
    """Desenha texto centralizado em cx, alinhado pela baseline, com tracking (px)."""
    total = text_width(d, text, f, tracking)
    x = cx - total / 2
    for ch in text:
        d.text((x, y_baseline), ch, font=f, fill=fill, anchor="ls")
        x += d.textlength(ch, font=f) + tracking
    return total


def make_wordmark(path, parts=True):
    W, H = 1600 * SS, 320 * SS
    img = Image.new("RGBA", (W, H), (255, 255, 255, 0))
    d = ImageDraw.Draw(img)
    cx = W / 2
    f_nova = font(150 * SS, 700)
    f_studio = font(46 * SS, 300)
    # NOVA
    draw_tracked(d, cx + 0.20 * 150 * SS, 168 * SS, "NOVA", f_nova, 0.40 * 150 * SS)
    # linha fina divisoria
    lw = 560 * SS
    th = 2.2 * SS
    y = 204 * SS
    d.rectangle([cx - lw / 2, y - th / 2, cx + lw / 2, y + th / 2], fill=(255, 255, 255, 235))
    # STUDIO
    draw_tracked(d, cx + 0.36 * 46 * SS, 282 * SS, "STUDIO", f_studio, 0.72 * 46 * SS)
    img = img.resize((1600, 320), Image.LANCZOS)
    img.save(path)
    if parts:
        # camadas separadas (mesmo canvas 1600x320) para a animacao 2D: NOVA e STUDIO sem a linha
        for name, which in (("nova_studio_nova_white.png", "nova"), ("nova_studio_studio_white.png", "studio")):
            lay = Image.new("RGBA", (W, H), (255, 255, 255, 0))
            dl = ImageDraw.Draw(lay)
            if which == "nova":
                draw_tracked(dl, cx + 0.20 * 150 * SS, 168 * SS, "NOVA", f_nova, 0.40 * 150 * SS)
            else:
                draw_tracked(dl, cx + 0.36 * 46 * SS, 282 * SS, "STUDIO", f_studio, 0.72 * 46 * SS)
            lay.resize((1600, 320), Image.LANCZOS).save(f"{ROOT}/assets/ui/{name}")
    return img



def make_logo(ring, slash, word, path):
    W, H = 1600, 900
    img = Image.new("RGBA", (W, H), (255, 255, 255, 0))
    for layer in (ring, slash):
        img.alpha_composite(layer.resize((400, 400), Image.Resampling.LANCZOS), ((W - 400) // 2, 92))
    img.alpha_composite(word, (0, 500))
    img.save(path)
    return img


def make_preview(logo, path):
    bg = Image.new("RGBA", (1920, 1080), (0, 0, 0, 255))
    bg.alpha_composite(logo.resize((1920, 1080), Image.Resampling.LANCZOS))
    bg.convert("RGB").save(path)


if __name__ == "__main__":
    ring, slash = make_symbol()
    word = make_wordmark(f"{ROOT}/assets/ui/nova_studio_wordmark_white.png")
    logo = make_logo(ring, slash, word, f"{ROOT}/assets/ui/nova_studio_logo_white.png")
    make_preview(logo, f"{ROOT}/design/nova_studio_logo_preview.png")
    print("assets ok")
