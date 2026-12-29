#!/usr/bin/env python3
"""
Gera 13 icones taticos vetoriais limpos (128x128 RGBA PNG, fundo transparente)
em res://assets/ui/hud_icons/ para a HUD Mobile e o Editor de HUD do Neo Royale.
Estilo Farlight 84 / CODM: traco branco nitido + leve brilho externo ciano/branco.
"""
import math
import os
from PIL import Image, ImageDraw, ImageFilter

OUT_DIR = "/workspace/neo-royale-godot/assets/ui/hud_icons"
os.makedirs(OUT_DIR, exist_ok=True)

# Renderiza em 256x256 (2x supersampling) e reduz para 128x128 com LANCZOS para antialiasing perfeito
S = 256
OUT = 128
W = (255, 255, 255, 255)
W_SOFT = (230, 245, 255, 210)
W_DIM = (200, 230, 255, 130)
GLOW_COL = (110, 235, 255, 130)


def make_canvas():
    return Image.new("RGBA", (S, S), (0, 0, 0, 0))


def finalize(img: Image.Image, name: str):
    # Subtle outer glow
    alpha = img.split()[3]
    glow = Image.new("RGBA", (S, S), GLOW_COL)
    glow.putalpha(alpha.filter(ImageFilter.GaussianBlur(radius=6)))
    comp = Image.alpha_composite(glow, img)
    small = comp.resize((OUT, OUT), Image.Resampling.LANCZOS)
    path = os.path.join(OUT_DIR, f"{name}.png")
    small.save(path, "PNG")
    return path


def icon_fire():
    # Bala/disparo tatico + reticulo de impacto
    img = make_canvas()
    d = ImageDraw.Draw(img)
    cx, cy = 128, 128
    # Outer tactical reticle arcs
    for a0, a1 in [(20, 70), (110, 160), (200, 250), (290, 340)]:
        d.arc([36, 36, 220, 220], a0, a1, fill=W_SOFT, width=10)
    # Stylized tactical bullet angled 45 deg (pointing up-right)
    # Bullet body polygon
    pts = [(74, 182), (114, 142), (168, 88), (192, 64), (186, 98), (142, 142), (102, 182)]
    d.polygon([(78, 152), (138, 92), (176, 80), (164, 118), (104, 178)], fill=W)
    # Casing ring
    d.line([(72, 158), (98, 184)], fill=W, width=10)
    d.line([(62, 168), (88, 194)], fill=W_SOFT, width=10)
    # Muzzle flash lines
    d.line([(182, 74), (208, 48)], fill=W, width=9)
    d.line([(164, 58), (178, 36)], fill=W_SOFT, width=7)
    d.line([(198, 92), (220, 78)], fill=W_SOFT, width=7)
    return finalize(img, "icon_fire")


def icon_ads():
    # Reticula de mira / scope limpa
    img = make_canvas()
    d = ImageDraw.Draw(img)
    cx, cy = 128, 128
    d.ellipse([48, 48, 208, 208], outline=W, width=12)
    d.ellipse([86, 86, 170, 170], outline=W_SOFT, width=6)
    # 4 ticks crossing outer ring
    d.line([(cx, 24), (cx, 74)], fill=W, width=12)
    d.line([(cx, 182), (cx, 232)], fill=W, width=12)
    d.line([(24, cy), (74, cy)], fill=W, width=12)
    d.line([(182, cy), (232, cy)], fill=W, width=12)
    # Center dot
    d.ellipse([cx - 10, cy - 10, cx + 10, cy + 10], fill=W)
    return finalize(img, "icon_ads")


def icon_jump():
    # Silhueta tatica saltando + chevron para cima
    img = make_canvas()
    d = ImageDraw.Draw(img)
    # Top upward chevrons
    d.line([(84, 72), (128, 32), (172, 72)], fill=W, width=12, joint="curve")
    d.line([(98, 98), (128, 70), (158, 98)], fill=W_SOFT, width=9, joint="curve")
    # Jumping figure
    d.ellipse([112, 104, 144, 136], fill=W)  # head
    # torso
    d.line([(128, 138), (124, 178)], fill=W, width=18)
    # arms up
    d.line([(126, 146), (92, 122)], fill=W, width=13)
    d.line([(128, 146), (166, 124)], fill=W, width=13)
    # legs bent in jump
    d.line([(124, 176), (96, 202), (82, 224)], fill=W, width=14, joint="curve")
    d.line([(124, 176), (156, 194), (172, 222)], fill=W, width=14, joint="curve")
    return finalize(img, "icon_jump")


def icon_crouch():
    # Silhueta agachada / slide + seta para baixo
    img = make_canvas()
    d = ImageDraw.Draw(img)
    # Downward chevron at top
    d.line([(92, 46), (128, 78), (164, 46)], fill=W_SOFT, width=10, joint="curve")
    # Crouched figure
    d.ellipse([134, 92, 166, 124], fill=W)  # head leaning forward
    # angled torso
    d.line([(146, 128), (112, 166)], fill=W, width=18)
    # arm forward
    d.line([(136, 138), (180, 150)], fill=W, width=12)
    # bent legs / slide stance
    d.line([(112, 166), (78, 188), (110, 212)], fill=W, width=14, joint="curve")
    d.line([(112, 166), (156, 196), (198, 206)], fill=W, width=14, joint="curve")
    # ground motion line
    d.line([(46, 220), (208, 220)], fill=W_SOFT, width=8)
    return finalize(img, "icon_crouch")


def icon_jetpack():
    # Propulsores duplos de jetpack + chamas taticas
    img = make_canvas()
    d = ImageDraw.Draw(img)
    # Twin cylinders
    d.rounded_rectangle([62, 54, 114, 156], radius=24, fill=W)
    d.rounded_rectangle([142, 54, 194, 156], radius=24, fill=W)
    # Connecting bridge
    d.rounded_rectangle([106, 86, 150, 126], radius=8, fill=W_SOFT)
    # Top nozzles
    d.rounded_rectangle([74, 38, 102, 58], radius=8, fill=W_SOFT)
    d.rounded_rectangle([154, 38, 182, 58], radius=8, fill=W_SOFT)
    # Thruster flames (double)
    d.polygon([(72, 164), (104, 164), (88, 224)], fill=W)
    d.polygon([(152, 164), (184, 164), (168, 224)], fill=W)
    # Inner flame streaks
    d.line([(88, 168), (88, 236)], fill=W_SOFT, width=6)
    d.line([(168, 168), (168, 236)], fill=W_SOFT, width=6)
    return finalize(img, "icon_jetpack")


def icon_reload():
    # Setas circulares de recarga limpas
    img = make_canvas()
    d = ImageDraw.Draw(img)
    box = [46, 46, 210, 210]
    d.arc(box, 20, 160, fill=W, width=16)
    d.arc(box, 200, 340, fill=W, width=16)
    # Arrowhead top-right
    d.polygon([(204, 108), (228, 66), (178, 72)], fill=W)
    # Arrowhead bottom-left
    d.polygon([(52, 148), (28, 190), (78, 184)], fill=W)
    # Small bullet silhouette in center
    d.rounded_rectangle([118, 96, 138, 160], radius=8, fill=W_SOFT)
    return finalize(img, "icon_reload")


def icon_heal():
    # Cruz medica tatica com moldura octogonal sutil
    img = make_canvas()
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([40, 40, 216, 216], radius=34, outline=W_SOFT, width=10)
    # Bold cross
    d.rounded_rectangle([106, 66, 150, 190], radius=10, fill=W)
    d.rounded_rectangle([66, 106, 190, 150], radius=10, fill=W)
    return finalize(img, "icon_heal")


def icon_dodge():
    # Silhueta de esquiva/dash com linhas de velocidade
    img = make_canvas()
    d = ImageDraw.Draw(img)
    # Speed lines on left
    d.line([(32, 92), (96, 92)], fill=W_SOFT, width=10)
    d.line([(24, 128), (88, 128)], fill=W, width=12)
    d.line([(38, 164), (96, 164)], fill=W_SOFT, width=10)
    # Forward dashing figure
    d.ellipse([148, 68, 182, 102], fill=W)
    d.line([(160, 106), (126, 154)], fill=W, width=18)
    d.line([(152, 118), (206, 118)], fill=W, width=13)
    d.line([(126, 154), (180, 174), (210, 206)], fill=W, width=14, joint="curve")
    d.line([(126, 154), (94, 192), (68, 214)], fill=W, width=14, joint="curve")
    return finalize(img, "icon_dodge")


def icon_ability():
    # Raio / estrela tatica de habilidade unica
    img = make_canvas()
    d = ImageDraw.Draw(img)
    # Outer diamond ring
    d.polygon([(128, 28), (228, 128), (128, 228), (28, 128)], outline=W_SOFT, width=10)
    # Lightning bolt inside
    bolt = [(142, 54), (86, 134), (126, 134), (112, 202), (172, 116), (132, 116)]
    d.polygon(bolt, fill=W)
    return finalize(img, "icon_ability")


def icon_backpack():
    # Mochila tatica
    img = make_canvas()
    d = ImageDraw.Draw(img)
    # Top handle
    d.arc([94, 34, 162, 86], 180, 360, fill=W, width=12)
    # Main body
    d.rounded_rectangle([62, 64, 194, 214], radius=28, outline=W, width=14)
    # Top flap line
    d.line([(66, 116), (190, 116)], fill=W, width=10)
    # Front pocket
    d.rounded_rectangle([86, 138, 170, 194], radius=14, fill=W_SOFT)
    # Side straps
    d.rounded_rectangle([42, 100, 62, 186], radius=8, fill=W_SOFT)
    d.rounded_rectangle([194, 100, 214, 186], radius=8, fill=W_SOFT)
    return finalize(img, "icon_backpack")


def icon_pause():
    # Engrenagem limpa (configuracoes / pausa)
    img = make_canvas()
    d = ImageDraw.Draw(img)
    cx, cy = 128, 128
    # 8 gear teeth
    for i in range(8):
        ang = math.radians(i * 45)
        x1 = cx + math.cos(ang) * 66
        y1 = cy + math.sin(ang) * 66
        x2 = cx + math.cos(ang) * 96
        y2 = cy + math.sin(ang) * 96
        d.line([(x1, y1), (x2, y2)], fill=W, width=26)
    d.ellipse([54, 54, 202, 202], fill=W)
    # Inner cutout
    d.ellipse([90, 90, 166, 166], fill=(0, 0, 0, 0))
    return finalize(img, "icon_pause")


def icon_revive():
    # Coracao tatico com cruz medica dentro
    img = make_canvas()
    d = ImageDraw.Draw(img)
    # Heart made from two circles + triangle
    d.ellipse([44, 56, 132, 144], fill=W)
    d.ellipse([124, 56, 212, 144], fill=W)
    d.polygon([(50, 112), (206, 112), (128, 216)], fill=W)
    # Cutout cross inside heart
    d.rounded_rectangle([116, 94, 140, 166], radius=5, fill=(0, 0, 0, 0))
    d.rounded_rectangle([92, 118, 164, 142], radius=5, fill=(0, 0, 0, 0))
    return finalize(img, "icon_revive")


def icon_pickup():
    # Caixa de loot aberta com seta/brilho
    img = make_canvas()
    d = ImageDraw.Draw(img)
    # Crate base
    d.rounded_rectangle([54, 110, 202, 212], radius=16, outline=W, width=14)
    # Crate latch
    d.rounded_rectangle([112, 134, 144, 164], radius=6, fill=W)
    # Lid angled open
    d.line([(54, 108), (110, 62), (202, 92)], fill=W, width=12, joint="curve")
    # Down/grab arrow above
    d.line([(128, 34), (128, 92)], fill=W_SOFT, width=10)
    d.line([(106, 70), (128, 94), (150, 70)], fill=W_SOFT, width=10, joint="curve")
    return finalize(img, "icon_pickup")


def make_contact_sheet(paths):
    cols = 5
    rows = math.ceil(len(paths) / cols)
    cell = 148
    sheet = Image.new("RGBA", (cols * cell, rows * cell), (14, 22, 36, 255))
    draw = ImageDraw.Draw(sheet)
    for idx, p in enumerate(paths):
        r, c = divmod(idx, cols)
        ic = Image.open(p).convert("RGBA")
        x0, y0 = c * cell + 10, r * cell + 6
        draw.rounded_rectangle([x0 - 4, y0 - 2, x0 + 132, y0 + 132], radius=18, fill=(24, 40, 64, 255), outline=(56, 189, 248, 160), width=2)
        sheet.alpha_composite(ic, (x0, y0))
    out_sheet = "/workspace/neo-royale-godot/previews/v10_hud_icons_sheet.png"
    os.makedirs(os.path.dirname(out_sheet), exist_ok=True)
    sheet.save(out_sheet, "PNG")
    return out_sheet


if __name__ == "__main__":
    fns = [
        icon_fire, icon_ads, icon_jump, icon_crouch, icon_jetpack,
        icon_reload, icon_heal, icon_dodge, icon_ability, icon_backpack,
        icon_pause, icon_revive, icon_pickup,
    ]
    paths = [fn() for fn in fns]
    sheet = make_contact_sheet(paths)
    print(f"Generated {len(paths)} HUD icons + sheet: {sheet}")
