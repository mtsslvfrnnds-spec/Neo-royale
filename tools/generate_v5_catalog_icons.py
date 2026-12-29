#!/usr/bin/env python3
"""
Gera ícones estilizados em alta nitidez (4x supersampling) para o catálogo v5 do Neo Royale:
- 4 Retratos de Personagens (Ayla, Kira Neon, Sora Solar, Nyx Eclipse)
- 4 Skins 3D de Jetpack
- 4 Skins de Armas
- 4 Emblemas/Mochilas
- 7 Silhuetas brancas limpas para a HUD oficial (armas, medkit, mochila)
"""
import math
import os
from PIL import Image, ImageDraw, ImageFilter

OUT_DIR = "/workspace/neo-royale-godot/assets/ui/catalog"
os.makedirs(OUT_DIR, exist_ok=True)

RARITY_COLORS = {
    "comum": ((148, 163, 184), (71, 85, 105), (30, 41, 59)),
    "raro": ((56, 189, 248), (14, 116, 144), (12, 34, 58)),
    "epico": ((192, 132, 252), (126, 34, 206), (38, 18, 62)),
    "lendario": ((250, 204, 21), (217, 119, 6), (52, 36, 12)),
}


def make_radial_bg(size, primary, mid, dark):
    img = Image.new("RGBA", (size, size), (*dark, 255))
    draw = ImageDraw.Draw(img)
    cx, cy = size // 2, int(size * 0.46)
    max_r = int(size * 0.62)
    steps = 36
    for i in range(steps, 0, -1):
        t = i / steps
        r = int(max_r * t)
        if t > 0.55:
            k = (t - 0.55) / 0.45
            col = tuple(int(mid[c] * (1 - k) + dark[c] * k) for c in range(3))
        else:
            k = t / 0.55
            col = tuple(int(primary[c] * (1 - k) + mid[c] * k) for c in range(3))
        draw.ellipse((cx - r, cy - r, cx + r, cy + r), fill=(*col, 255))
    # Subtle sci-fi diagonal grid lines
    overlay = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    od = ImageDraw.Draw(overlay)
    step = size // 12
    for x in range(-size, size * 2, step):
        od.line([(x, 0), (x + size // 2, size)], fill=(*primary, 22), width=max(2, size // 256))
    # Outer circular tech ring
    pad = int(size * 0.06)
    od.ellipse((pad, pad, size - pad, size - pad), outline=(*primary, 115), width=max(4, size // 128))
    img = Image.alpha_composite(img, overlay)
    return img


def add_glow(base, layer, radius=18):
    blurred = layer.filter(ImageFilter.GaussianBlur(radius=radius))
    out = Image.alpha_composite(base, blurred)
    return Image.alpha_composite(out, layer)


def save_supersampled(img, path, final_size):
    resized = img.resize((final_size, final_size), Image.Resampling.LANCZOS)
    resized.save(path, "PNG")


def draw_character_portrait(filename, rarity, hair_main, hair_hi, suit_main, suit_accent, eye_col, emblem_eclipse=False):
    S = 1024
    pri, mid, dark = RARITY_COLORS[rarity]
    img = make_radial_bg(S, pri, mid, dark)
    cx = S // 2

    # Aura ring behind head
    aura = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    ad = ImageDraw.Draw(aura)
    ad.ellipse((cx - 310, 145, cx + 310, 765), outline=(*pri, 180), width=14)
    if emblem_eclipse:
        # Nova Studio Eclipse motif behind Nyx
        ad.ellipse((cx - 245, 200, cx + 245, 690), outline=(255, 248, 210, 210), width=18)
        ad.line([(cx - 340, 650), (cx + 340, 210)], fill=(255, 250, 220, 220), width=16)
    img = add_glow(img, aura, radius=24)

    d = ImageDraw.Draw(img)

    # Back hair silhouette (long flowing anime hair)
    d.polygon([
        (cx - 225, 360), (cx - 265, 760), (cx - 175, 920),
        (cx + 175, 920), (cx + 265, 760), (cx + 225, 360)
    ], fill=(*hair_main, 255))
    d.ellipse((cx - 235, 175, cx + 235, 645), fill=(*hair_main, 255))

    # Shoulders & tactical suit
    d.polygon([
        (cx - 340, 990), (cx - 270, 735), (cx - 105, 670),
        (cx + 105, 670), (cx + 270, 735), (cx + 340, 990)
    ], fill=(*suit_main, 255))
    # Suit collar & chest armor trim
    d.polygon([
        (cx - 135, 675), (cx, 810), (cx + 135, 675),
        (cx + 95, 665), (cx, 755), (cx - 95, 665)
    ], fill=(*suit_accent, 255))
    # Glowing chest core / V-line
    glow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.line([(cx - 190, 760), (cx - 75, 860), (cx + 75, 860), (cx + 190, 760)], fill=(*pri, 240), width=12)
    gd.polygon([(cx, 820), (cx + 26, 865), (cx, 910), (cx - 26, 865)], fill=(*pri, 255))
    img = add_glow(img, glow, radius=14)
    d = ImageDraw.Draw(img)

    # Neck
    skin = (248, 224, 206, 255)
    skin_shadow = (224, 190, 170, 255)
    d.rectangle((cx - 46, 590, cx + 46, 705), fill=skin)
    d.polygon([(cx - 46, 595), (cx + 46, 595), (cx, 650)], fill=skin_shadow)

    # Face (stylized anime proportions)
    d.polygon([
        (cx - 142, 370), (cx - 134, 510), (cx - 75, 598),
        (cx, 622), (cx + 75, 598), (cx + 134, 510), (cx + 142, 370)
    ], fill=skin)
    d.ellipse((cx - 142, 260, cx + 142, 535), fill=skin)

    # Eyes (expressive stylized)
    for side in (-1, 1):
        ex = cx + side * 60
        ey = 472
        # Eye white
        d.ellipse((ex - 36, ey - 24, ex + 36, ey + 24), fill=(252, 254, 255, 255))
        # Iris
        d.ellipse((ex - 23, ey - 22, ex + 23, ey + 22), fill=(*eye_col, 255))
        # Pupil
        d.ellipse((ex - 11, ey - 11, ex + 11, ey + 11), fill=(18, 24, 38, 255))
        # Highlight
        d.ellipse((ex - 15, ey - 16, ex - 3, ey - 4), fill=(255, 255, 255, 255))
        d.ellipse((ex + 6, ey + 5, ex + 13, ey + 12), fill=(255, 255, 255, 230))
        # Eyelash arc
        d.arc((ex - 40, ey - 30, ex + 40, ey + 24), start=190, end=350, fill=(24, 28, 42, 255), width=9)

    # Nose & subtle confident smile
    d.line([(cx, 512), (cx - 4, 526)], fill=(195, 155, 138, 255), width=4)
    d.arc((cx - 28, 540, cx + 28, 574), start=18, end=162, fill=(195, 118, 118, 255), width=6)

    # Front bangs & side locks
    d.polygon([
        (cx - 190, 290), (cx - 130, 210), (cx, 190), (cx + 130, 210), (cx + 190, 290),
        (cx + 165, 435), (cx + 110, 355), (cx + 75, 445), (cx + 35, 345),
        (cx, 455), (cx - 35, 345), (cx - 75, 445), (cx - 110, 355), (cx - 165, 435)
    ], fill=(*hair_main, 255))
    # Side locks framing cheeks
    d.polygon([(cx - 185, 350), (cx - 130, 350), (cx - 118, 635), (cx - 168, 580)], fill=(*hair_main, 255))
    d.polygon([(cx + 185, 350), (cx + 130, 350), (cx + 118, 635), (cx + 168, 580)], fill=(*hair_main, 255))

    # Hair highlight sheen arc
    d.arc((cx - 145, 235, cx + 145, 365), start=205, end=335, fill=(*hair_hi, 215), width=16)

    # Tactical headset / visor accent
    d.rounded_rectangle((cx - 198, 410, cx - 156, 505), radius=16, fill=(*suit_main, 255), outline=(*pri, 255), width=5)
    d.rounded_rectangle((cx + 156, 410, cx + 198, 505), radius=16, fill=(*suit_main, 255), outline=(*pri, 255), width=5)

    # Bottom vignette bar
    save_supersampled(img, os.path.join(OUT_DIR, filename), 256)


def draw_jetpack_icon(filename, rarity, body_col, trim_col, glow_col):
    S = 1024
    pri, mid, dark = RARITY_COLORS[rarity]
    img = make_radial_bg(S, pri, mid, dark)
    cx, cy = S // 2, S // 2 - 20

    # Thruster exhaust glow
    glow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    for sx in (-150, -65, 65, 150):
        flame_len = 220 if abs(sx) > 100 else 160
        w = 34 if abs(sx) > 100 else 24
        gd.polygon([
            (cx + sx - w, cy + 165), (cx + sx + w, cy + 165),
            (cx + sx, cy + 165 + flame_len)
        ], fill=(*glow_col, 240))
    img = add_glow(img, glow, radius=26)

    d = ImageDraw.Draw(img)
    # Retractable wings
    d.polygon([(cx - 180, cy - 60), (cx - 390, cy - 160), (cx - 350, cy + 35), (cx - 170, cy + 60)], fill=(*trim_col, 255), outline=(*pri, 255), width=8)
    d.polygon([(cx + 180, cy - 60), (cx + 390, cy - 160), (cx + 350, cy + 35), (cx + 170, cy + 60)], fill=(*trim_col, 255), outline=(*pri, 255), width=8)

    # Twin side thruster pods
    for sx in (-150, 150):
        d.rounded_rectangle((cx + sx - 58, cy - 165, cx + sx + 58, cy + 150), radius=42, fill=(*body_col, 255), outline=(*trim_col, 255), width=10)
        d.rectangle((cx + sx - 42, cy + 135, cx + sx + 42, cy + 175), fill=(30, 41, 59, 255))
        d.rounded_rectangle((cx + sx - 26, cy - 90, cx + sx + 26, cy + 40), radius=12, fill=(*glow_col, 255))

    # Central core unit
    d.rounded_rectangle((cx - 110, cy - 190, cx + 110, cy + 145), radius=34, fill=(*body_col, 255), outline=(*pri, 255), width=10)
    d.polygon([(cx, cy - 95), (cx + 52, cy - 15), (cx, cy + 65), (cx - 52, cy - 15)], fill=(*trim_col, 255), outline=(*glow_col, 255), width=8)
    d.ellipse((cx - 24, cy - 39, cx + 24, cy + 9), fill=(*glow_col, 255))

    save_supersampled(img, os.path.join(OUT_DIR, filename), 256)


def draw_weapon_skin_icon(filename, rarity, body_col, accent_col, glow_col):
    S = 1024
    pri, mid, dark = RARITY_COLORS[rarity]
    img = make_radial_bg(S, pri, mid, dark)

    # Draw stylized sci-fi assault rifle rotated slightly diagonally
    layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    # Stock
    d.polygon([(120, 560), (290, 500), (310, 590), (140, 645)], fill=(*body_col, 255), outline=(*accent_col, 255), width=8)
    # Receiver
    d.rounded_rectangle((280, 455, 690, 590), radius=24, fill=(*body_col, 255), outline=(*accent_col, 255), width=9)
    # Barrel & muzzle
    d.rounded_rectangle((680, 480, 885, 536), radius=12, fill=(*accent_col, 255))
    d.rounded_rectangle((875, 470, 920, 546), radius=8, fill=(*glow_col, 255))
    # Scope / holographic sight
    d.rounded_rectangle((400, 392, 575, 455), radius=14, fill=(*accent_col, 255), outline=(*glow_col, 255), width=7)
    # Magazine
    d.polygon([(475, 590), (545, 590), (580, 745), (508, 755)], fill=(*accent_col, 255), outline=(*glow_col, 255), width=6)
    # Grip
    d.polygon([(330, 590), (392, 590), (362, 725), (305, 715)], fill=(*accent_col, 255))
    # Glowing energy rail along receiver
    glow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.rounded_rectangle((325, 505, 655, 532), radius=10, fill=(*glow_col, 255))
    gd.line([(425, 422), (550, 422)], fill=(*glow_col, 255), width=12)
    layer = add_glow(layer, glow, radius=16)

    # Rotate 22 degrees for dynamic card pose
    rotated = layer.rotate(22, resample=Image.Resampling.BICUBIC)
    img = Image.alpha_composite(img, rotated)
    save_supersampled(img, os.path.join(OUT_DIR, filename), 256)


def draw_badge_icon(filename, rarity, shield_col, accent_col, motif):
    S = 1024
    pri, mid, dark = RARITY_COLORS[rarity]
    img = make_radial_bg(S, pri, mid, dark)
    cx, cy = S // 2, S // 2

    glow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    pts = [
        (cx, cy - 310), (cx + 265, cy - 190), (cx + 225, cy + 120),
        (cx, cy + 325), (cx - 225, cy + 120), (cx - 265, cy - 190)
    ]
    gd.polygon(pts, outline=(*pri, 255), width=18)
    img = add_glow(img, glow, radius=22)

    d = ImageDraw.Draw(img)
    d.polygon(pts, fill=(*shield_col, 255), outline=(*pri, 255), width=16)
    inner = [
        (cx, cy - 245), (cx + 205, cy - 145), (cx + 172, cy + 92),
        (cx, cy + 255), (cx - 172, cy + 92), (cx - 205, cy - 145)
    ]
    d.polygon(inner, fill=(*dark, 255), outline=(*accent_col, 220), width=8)

    if motif == "chevron":
        for dy in (-45, 45):
            d.line([(cx - 110, cy + dy + 40), (cx, cy + dy - 50), (cx + 110, cy + dy + 40)], fill=(*accent_col, 255), width=30)
    elif motif == "crosshair":
        d.ellipse((cx - 105, cy - 105, cx + 105, cy + 105), outline=(*pri, 255), width=18)
        d.line([(cx - 145, cy), (cx + 145, cy)], fill=(*accent_col, 255), width=14)
        d.line([(cx, cy - 145), (cx, cy + 145)], fill=(*accent_col, 255), width=14)
        d.ellipse((cx - 26, cy - 26, cx + 26, cy + 26), fill=(*pri, 255))
    elif motif == "wings":
        d.polygon([(cx - 20, cy + 40), (cx - 155, cy - 90), (cx - 135, cy + 10), (cx - 50, cy + 95)], fill=(*pri, 255))
        d.polygon([(cx + 20, cy + 40), (cx + 155, cy - 90), (cx + 135, cy + 10), (cx + 50, cy + 95)], fill=(*pri, 255))
        d.polygon([(cx, cy - 135), (cx + 38, cy - 15), (cx, cy + 115), (cx - 38, cy - 15)], fill=(*accent_col, 255))
    elif motif == "eclipse":
        d.ellipse((cx - 115, cy - 115, cx + 115, cy + 115), outline=(255, 250, 225, 255), width=26)
        d.line([(cx - 155, cy + 115), (cx + 155, cy - 115)], fill=(*pri, 255), width=24)

    save_supersampled(img, os.path.join(OUT_DIR, filename), 256)


def draw_hud_silhouettes():
    W_SIZE = 512
    white = (248, 250, 252, 255)
    soft = (226, 232, 240, 220)

    def save_sil(img, name, size=(128, 64)):
        img.resize(size, Image.Resampling.LANCZOS).save(os.path.join(OUT_DIR, name), "PNG")

    # 1. AR silhouette (2:1)
    im = Image.new("RGBA", (512, 256), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.polygon([(26, 120), (112, 92), (120, 145), (34, 165)], fill=white)
    d.rounded_rectangle((110, 82, 345, 142), radius=10, fill=white)
    d.rectangle((345, 96, 482, 118), fill=white)
    d.rectangle((180, 56, 275, 82), fill=soft)
    d.polygon([(235, 142), (275, 142), (295, 220), (255, 224)], fill=white)
    d.polygon([(142, 142), (176, 142), (156, 208), (126, 202)], fill=white)
    save_sil(im, "hud_ar.png", (128, 64))

    # 2. SMG silhouette
    im = Image.new("RGBA", (512, 256), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rectangle((65, 102, 130, 138), fill=soft)
    d.rounded_rectangle((128, 86, 335, 148), radius=12, fill=white)
    d.rectangle((335, 100, 425, 122), fill=white)
    d.polygon([(245, 148), (278, 148), (268, 232), (235, 232)], fill=white)
    d.polygon([(156, 148), (192, 148), (175, 214), (144, 210)], fill=white)
    save_sil(im, "hud_smg.png", (128, 64))

    # 3. Shotgun silhouette
    im = Image.new("RGBA", (512, 256), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.polygon([(26, 138), (132, 96), (145, 138), (44, 185)], fill=white)
    d.rounded_rectangle((135, 88, 320, 138), radius=8, fill=white)
    d.rectangle((318, 92, 488, 112), fill=white)
    d.rectangle((318, 116, 440, 134), fill=soft)
    d.rounded_rectangle((280, 126, 385, 152), radius=8, fill=white)
    save_sil(im, "hud_shotgun.png", (128, 64))

    # 4. Sniper silhouette
    im = Image.new("RGBA", (512, 256), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.polygon([(18, 128), (125, 100), (130, 146), (26, 166)], fill=white)
    d.rounded_rectangle((125, 96, 310, 138), radius=8, fill=white)
    d.rectangle((308, 104, 496, 120), fill=white)
    d.rounded_rectangle((165, 56, 315, 84), radius=10, fill=white)
    d.rectangle((205, 84, 220, 96), fill=soft)
    d.rectangle((265, 84, 280, 96), fill=soft)
    d.polygon([(215, 138), (255, 138), (250, 195), (218, 195)], fill=soft)
    d.polygon([(146, 138), (178, 138), (160, 200), (132, 194)], fill=white)
    save_sil(im, "hud_sniper.png", (128, 64))

    # 5. Pistol silhouette
    im = Image.new("RGBA", (512, 256), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle((135, 72, 375, 134), radius=10, fill=white)
    d.polygon([(150, 134), (216, 134), (190, 226), (128, 220)], fill=white)
    d.arc((200, 130, 268, 186), start=0, end=180, fill=soft, width=10)
    save_sil(im, "hud_pistol.png", (128, 64))

    # 6. Medkit silhouette (1:1)
    im = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle((36, 68, 220, 212), radius=24, fill=white)
    d.rounded_rectangle((90, 36, 166, 74), radius=12, outline=white, width=16)
    # Cross cutout in dark slate
    d.rectangle((112, 96, 144, 184), fill=(15, 28, 46, 255))
    d.rectangle((84, 124, 172, 156), fill=(15, 28, 46, 255))
    save_sil(im, "hud_medkit.png", (96, 96))

    # 7. Backpack silhouette (1:1)
    im = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle((92, 28, 164, 72), radius=16, outline=white, width=14)
    d.rounded_rectangle((52, 62, 204, 220), radius=34, fill=white)
    d.rounded_rectangle((74, 132, 182, 198), radius=16, fill=(15, 28, 46, 220), outline=white, width=6)
    d.line([(84, 156), (172, 156)], fill=white, width=8)
    save_sil(im, "hud_backpack.png", (96, 96))


if __name__ == "__main__":
    # 4 Characters
    draw_character_portrait("char_ayla.png", "comum", (42, 86, 175), (125, 180, 255), (24, 38, 62), (56, 189, 248), (56, 165, 248))
    draw_character_portrait("char_kira.png", "raro", (195, 215, 232), (240, 252, 255), (18, 28, 48), (22, 211, 201), (45, 240, 235))
    draw_character_portrait("char_sora.png", "epico", (215, 92, 42), (255, 196, 92), (240, 244, 250), (245, 185, 45), (245, 158, 11))
    draw_character_portrait("char_nyx.png", "lendario", (236, 240, 248), (255, 255, 255), (18, 22, 32), (212, 218, 230), (250, 204, 21), emblem_eclipse=True)

    # 4 Jetpack Skins
    draw_jetpack_icon("jetpack_padrao.png", "comum", (226, 232, 240), (51, 65, 85), (56, 189, 248))
    draw_jetpack_icon("jetpack_onda_ciano.png", "raro", (20, 42, 72), (14, 165, 233), (70, 244, 234))
    draw_jetpack_icon("jetpack_valkiria.png", "epico", (245, 243, 255), (147, 51, 234), (232, 121, 249))
    draw_jetpack_icon("jetpack_eclipse_nova.png", "lendario", (20, 24, 34), (217, 150, 20), (250, 204, 21))

    # 4 Weapon Skins
    draw_weapon_skin_icon("weapon_carbono.png", "comum", (51, 65, 85), (148, 163, 184), (203, 213, 225))
    draw_weapon_skin_icon("weapon_pulso_ciano.png", "raro", (15, 34, 58), (56, 189, 248), (70, 244, 234))
    draw_weapon_skin_icon("weapon_ambar_solar.png", "epico", (48, 22, 76), (192, 132, 252), (251, 191, 36))
    draw_weapon_skin_icon("weapon_supernova.png", "lendario", (22, 26, 38), (250, 204, 21), (255, 244, 180))

    # 4 Badges / Emblems
    draw_badge_icon("badge_recruta.png", "comum", (45, 58, 78), (203, 213, 225), "chevron")
    draw_badge_icon("badge_tatico.png", "raro", (18, 46, 78), (70, 244, 234), "crosshair")
    draw_badge_icon("badge_valkiria.png", "epico", (54, 22, 88), (232, 121, 249), "wings")
    draw_badge_icon("badge_eclipse.png", "lendario", (24, 26, 36), (250, 204, 21), "eclipse")

    # 7 HUD Silhouettes
    draw_hud_silhouettes()

    print("Generated", len(os.listdir(OUT_DIR)), "catalog icons in", OUT_DIR)
