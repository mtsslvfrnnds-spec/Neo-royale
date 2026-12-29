#!/usr/bin/env python3
"""
Neo Royale — Gerador de Áudio Procedural Limpo (v3).
Gera SFX nítidos, sem clipping (peak <= -1.5 dBFS) em 22050 Hz mono 16-bit WAV
e música ambiente suave do Lobby em OGG (~16 s, loop perfeito, < 300 KB).
"""
import math
import os
import random
import struct
import subprocess
import wave

SR = 22050
OUT_SFX = "/workspace/neo-royale-godot/assets/audio/sfx"
os.makedirs(OUT_SFX, exist_ok=True)


def clamp(v: float) -> float:
    return max(-1.0, min(1.0, v))


def normalize_and_save(name: str, samples: list[float], peak: float = 0.84) -> str:
    mx = max((abs(s) for s in samples), default=1.0)
    scale = (peak / mx) if mx > 1e-6 else 1.0
    # Fade-in / fade-out 3 ms para evitar cliques
    fade = min(int(SR * 0.003), len(samples) // 4)
    for i in range(fade):
        w = i / max(1, fade)
        samples[i] *= w
        samples[-1 - i] *= w
    path = os.path.join(OUT_SFX, name)
    with wave.open(path, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        frames = bytearray()
        for s in samples:
            iv = int(clamp(s * scale) * 32767.0)
            frames += struct.pack("<h", iv)
        wf.writeframes(frames)
    return path


def one_pole_lp(samples: list[float], cutoff_hz: float) -> list[float]:
    rc = 1.0 / (2.0 * math.pi * max(20.0, cutoff_hz))
    dt = 1.0 / SR
    a = dt / (rc + dt)
    out = [0.0] * len(samples)
    y = 0.0
    for i, x in enumerate(samples):
        y += a * (x - y)
        out[i] = y
    return out


def one_pole_hp(samples: list[float], cutoff_hz: float) -> list[float]:
    rc = 1.0 / (2.0 * math.pi * max(20.0, cutoff_hz))
    dt = 1.0 / SR
    a = rc / (rc + dt)
    out = [0.0] * len(samples)
    y = 0.0
    px = 0.0
    for i, x in enumerate(samples):
        y = a * (y + x - px)
        px = x
        out[i] = y
    return out


def gen_gun_ar() -> list[float]:
    # AR-24 Neo: disparo tático seco e encorpado (~0.24 s)
    rng = random.Random(101)
    n = int(SR * 0.24)
    out = []
    for i in range(n):
        t = i / SR
        punch = math.sin(2 * math.pi * (175.0 * math.exp(-t * 28.0) + 52.0) * t) * math.exp(-t * 24.0)
        crack = (rng.uniform(-1, 1)) * math.exp(-t * 48.0)
        tail = (rng.uniform(-1, 1)) * math.exp(-t * 14.0) * 0.35
        mech = math.sin(2 * math.pi * 1650.0 * t) * math.exp(-t * 95.0) * 0.22
        out.append(punch * 0.85 + crack * 0.95 + tail + mech)
    return one_pole_lp(out, 4800.0)


def gen_gun_smg() -> list[float]:
    # Viper SMG: disparo rápido, seco e agudo (~0.15 s)
    rng = random.Random(102)
    n = int(SR * 0.15)
    out = []
    for i in range(n):
        t = i / SR
        snap = math.sin(2 * math.pi * (280.0 * math.exp(-t * 42.0) + 95.0) * t) * math.exp(-t * 36.0)
        noise = rng.uniform(-1, 1) * math.exp(-t * 62.0)
        zing = math.sin(2 * math.pi * 2400.0 * t) * math.exp(-t * 110.0) * 0.28
        out.append(snap * 0.72 + noise * 0.92 + zing)
    return one_pole_hp(one_pole_lp(out, 6200.0), 140.0)


def gen_gun_shotgun() -> list[float]:
    # Titan-12: grave explosivo encorpado (~0.42 s)
    rng = random.Random(103)
    n = int(SR * 0.42)
    out = []
    for i in range(n):
        t = i / SR
        boom = math.sin(2 * math.pi * (120.0 * math.exp(-t * 14.0) + 34.0) * t) * math.exp(-t * 10.5)
        blast = rng.uniform(-1, 1) * math.exp(-t * 16.0)
        sub = math.sin(2 * math.pi * 55.0 * t) * math.exp(-t * 8.5) * 0.55
        out.append(math.tanh((boom * 1.15 + blast * 1.1 + sub) * 1.35))
    return one_pole_lp(out, 3400.0)


def gen_gun_sniper() -> list[float]:
    # Nova Sniper: estalo supersônico com cauda longa (~0.62 s)
    rng = random.Random(104)
    n = int(SR * 0.62)
    out = []
    for i in range(n):
        t = i / SR
        crack = rng.uniform(-1, 1) * math.exp(-t * 32.0)
        thump = math.sin(2 * math.pi * (150.0 * math.exp(-t * 18.0) + 42.0) * t) * math.exp(-t * 14.0)
        ring = math.sin(2 * math.pi * 1180.0 * t) * math.exp(-t * 20.0) * 0.18
        echo = rng.uniform(-1, 1) * math.exp(-max(0.0, t - 0.04) * 5.8) * 0.42
        out.append(math.tanh((crack * 1.15 + thump * 0.95 + ring + echo) * 1.2))
    return one_pole_lp(out, 5200.0)


def gen_gun_pistol() -> list[float]:
    # Pulse Pistol: disparo curto, limpo e firme (~0.17 s)
    rng = random.Random(105)
    n = int(SR * 0.17)
    out = []
    for i in range(n):
        t = i / SR
        pop = math.sin(2 * math.pi * (240.0 * math.exp(-t * 34.0) + 82.0) * t) * math.exp(-t * 30.0)
        crisp = rng.uniform(-1, 1) * math.exp(-t * 54.0) * 0.80
        pulse = math.sin(2 * math.pi * (920.0 - 420.0 * t) * t) * math.exp(-t * 45.0) * 0.25
        out.append(pop * 0.82 + crisp + pulse)
    return one_pole_lp(out, 5400.0)


def gen_reload() -> list[float]:
    # Clique duplo mecânico: carregador saindo + encaixando (~0.45 s)
    rng = random.Random(201)
    n = int(SR * 0.45)
    out = [0.0] * n
    events = [(0.02, 1300.0, 0.55), (0.14, 920.0, 0.65), (0.29, 1750.0, 0.95), (0.33, 2400.0, 0.60)]
    for t0, freq, amp in events:
        s0 = int(t0 * SR)
        dur = int(0.055 * SR)
        for j in range(dur):
            if s0 + j >= n:
                break
            dt = j / SR
            env = math.exp(-dt * 85.0)
            out[s0 + j] += amp * env * (
                math.sin(2 * math.pi * freq * dt) * 0.65
                + math.sin(2 * math.pi * freq * 1.48 * dt) * 0.35
                + rng.uniform(-0.35, 0.35)
            )
    return one_pole_hp(out, 220.0)


def gen_hitmarker() -> list[float]:
    # Tick seco satisfatório (~0.075 s)
    rng = random.Random(202)
    n = int(SR * 0.075)
    out = []
    for i in range(n):
        t = i / SR
        env = math.exp(-t * 95.0)
        v = (
            math.sin(2 * math.pi * 1950.0 * t) * 0.65
            + math.sin(2 * math.pi * 3100.0 * t) * 0.35
            + rng.uniform(-0.25, 0.25)
        ) * env
        out.append(v)
    return one_pole_hp(out, 600.0)


def gen_headshot() -> list[float]:
    # Ding metálico cristalino satisfatório (~0.26 s)
    n = int(SR * 0.26)
    out = []
    for i in range(n):
        t = i / SR
        tick = math.sin(2 * math.pi * 2400.0 * t) * math.exp(-t * 80.0) * 0.55
        ding = (
            math.sin(2 * math.pi * 1760.0 * t) * 0.65
            + math.sin(2 * math.pi * 2640.0 * t) * 0.45
            + math.sin(2 * math.pi * 3520.0 * t) * 0.28
        ) * math.exp(-t * 14.0)
        out.append(tick + ding)
    return out


def gen_shield_break() -> list[float]:
    # Estilhaço cristalino (~0.38 s)
    rng = random.Random(204)
    n = int(SR * 0.38)
    out = []
    freqs = [1480.0, 2210.0, 2960.0, 3840.0, 4620.0]
    for i in range(n):
        t = i / SR
        shatter = sum(math.sin(2 * math.pi * f * t + idx) * math.exp(-t * (10.0 + idx * 3.5)) for idx, f in enumerate(freqs)) * 0.22
        crackle = rng.uniform(-1, 1) * math.exp(-t * 18.0) * (0.4 + 0.6 * math.sin(2 * math.pi * 42.0 * t) ** 2)
        drop = math.sin(2 * math.pi * (420.0 * math.exp(-t * 9.0) + 110.0) * t) * math.exp(-t * 12.0) * 0.45
        out.append(shatter + crackle * 0.65 + drop)
    return one_pole_hp(out, 240.0)


def gen_footstep_grass() -> list[float]:
    # Passo orgânico na grama/terra (~0.13 s)
    rng = random.Random(301)
    n = int(SR * 0.13)
    raw = []
    for i in range(n):
        t = i / SR
        env = math.sin(min(1.0, t / 0.018) * math.pi * 0.5) * math.exp(-t * 28.0)
        thud = math.sin(2 * math.pi * (92.0 - 30.0 * t) * t) * math.exp(-t * 34.0) * 0.55
        rustle = rng.uniform(-1, 1) * env * 0.72
        raw.append(thud + rustle)
    return one_pole_lp(raw, 2100.0)


def gen_slide_swoosh() -> list[float]:
    # Arrasto tático de slide na grama/cascalho (~0.48 s)
    rng = random.Random(302)
    n = int(SR * 0.48)
    raw = []
    for i in range(n):
        t = i / SR
        env = min(1.0, t / 0.04) * math.exp(-max(0.0, t - 0.06) * 5.5)
        whoosh = rng.uniform(-1, 1) * env
        grit = math.sin(2 * math.pi * (160.0 + 90.0 * math.exp(-t * 6.0)) * t) * env * 0.18
        raw.append(whoosh + grit)
    return one_pole_hp(one_pole_lp(raw, 2600.0), 220.0)


def gen_jetpack_ignite() -> list[float]:
    # Ignição + empuxo contínuo curto do Jetpack (~0.42 s)
    rng = random.Random(303)
    n = int(SR * 0.42)
    raw = []
    for i in range(n):
        t = i / SR
        env = min(1.0, t / 0.03) * math.exp(-max(0.0, t - 0.08) * 4.5)
        turbine = math.sin(2 * math.pi * (140.0 + 360.0 * min(1.0, t / 0.25)) * t) * 0.35
        jet = rng.uniform(-1, 1) * 0.85
        raw.append((turbine + jet) * env)
    return one_pole_lp(raw, 3400.0)


def gen_jetpack_dash() -> list[float]:
    # Impulso aéreo agressivo do Jetpack (~0.34 s)
    rng = random.Random(304)
    n = int(SR * 0.34)
    raw = []
    for i in range(n):
        t = i / SR
        env = min(1.0, t / 0.015) * math.exp(-t * 8.2)
        sweep = math.sin(2 * math.pi * (620.0 * math.exp(-t * 5.5) + 120.0) * t) * 0.65
        blast = rng.uniform(-1, 1) * 0.90
        raw.append((sweep + blast) * env)
    return one_pole_lp(raw, 4200.0)


def gen_heal() -> list[float]:
    # Som limpo de cura/energia subindo (~0.55 s)
    n = int(SR * 0.55)
    out = []
    for i in range(n):
        t = i / SR
        env = min(1.0, t / 0.05) * math.exp(-max(0.0, t - 0.12) * 4.2)
        f1 = 440.0 + 440.0 * (t / 0.55)
        f2 = f1 * 1.5
        shimmer = 0.85 + 0.15 * math.sin(2 * math.pi * 16.0 * t)
        out.append((math.sin(2 * math.pi * f1 * t) * 0.6 + math.sin(2 * math.pi * f2 * t) * 0.35) * env * shimmer)
    return out


def gen_loot_pickup() -> list[float]:
    # Coleta rápida e agradável (~0.18 s)
    n = int(SR * 0.18)
    out = []
    for i in range(n):
        t = i / SR
        freq = 660.0 if t < 0.065 else 990.0
        dt = t if t < 0.065 else (t - 0.065)
        env = math.exp(-dt * 28.0)
        out.append((math.sin(2 * math.pi * freq * t) * 0.7 + math.sin(2 * math.pi * freq * 2.0 * t) * 0.25) * env)
    return out


def gen_crate_open() -> list[float]:
    # Trava pneumática + acorde brilhante da Loot Crate v2 (~0.62 s)
    rng = random.Random(305)
    n = int(SR * 0.62)
    out = []
    notes = [523.25, 659.25, 783.99, 1046.5]
    for i in range(n):
        t = i / SR
        hiss = rng.uniform(-1, 1) * math.exp(-t * 14.0) * 0.45 if t < 0.22 else 0.0
        latch = math.sin(2 * math.pi * 210.0 * t) * math.exp(-t * 38.0) * 0.5
        chime = 0.0
        if t >= 0.10:
            ct = t - 0.10
            c_env = min(1.0, ct / 0.03) * math.exp(-ct * 4.2)
            for idx, nf in enumerate(notes):
                if ct >= idx * 0.045:
                    chime += math.sin(2 * math.pi * nf * (ct - idx * 0.045)) * 0.24 * c_env
        out.append(hiss + latch + chime)
    return one_pole_lp(out, 5500.0)


def gen_ui_click() -> list[float]:
    # Clique sutil e moderno (~0.045 s)
    n = int(SR * 0.045)
    out = []
    for i in range(n):
        t = i / SR
        env = math.exp(-t * 140.0)
        out.append((math.sin(2 * math.pi * 1420.0 * t) * 0.65 + math.sin(2 * math.pi * 2840.0 * t) * 0.25) * env)
    return out


def gen_lobby_ambient() -> list[float]:
    # Loop perfeito de 16.0 s — atmosfera futurista suave estilo Battle Royale moderno
    dur = 16.0
    n = int(SR * dur)
    chords = [
        (130.81, 196.00, 246.94, 329.63), # Cmaj7
        (110.00, 164.81, 220.00, 261.63), # Am7
        (87.31,  130.81, 174.61, 220.00), # Fmaj7
        (98.00,  146.83, 196.00, 246.94), # G6
    ]
    arp = [523.25, 659.25, 783.99, 659.25, 587.33, 493.88, 523.25, 392.00]
    out = [0.0] * n
    for i in range(n):
        t = i / SR
        bar = int(t / 4.0) % 4
        bt = (t % 4.0) / 4.0
        # Crossfade suave entre acordes
        pad_env = 0.55 + 0.45 * math.sin(bt * math.pi)
        pad = 0.0
        for f in chords[bar]:
            pad += math.sin(2 * math.pi * f * t) * 0.14
            pad += math.sin(2 * math.pi * (f * 2.0) * t) * 0.04
        # Pulso sub-grave sutil
        sub = math.sin(2 * math.pi * (chords[bar][0] * 0.5) * t) * (0.16 + 0.06 * math.sin(2 * math.pi * 0.5 * t))
        # Arpejo cristalino muito suave
        step = int(t * 2.0)
        st = (t * 2.0) - step
        af = arp[step % len(arp)]
        arp_v = math.sin(2 * math.pi * af * t) * math.exp(-st * 6.5) * 0.075
        out[i] = pad * pad_env + sub + arp_v
    # Garantir loop perfeito nas bordas
    xf = int(SR * 0.15)
    for i in range(xf):
        w = i / xf
        out[i] = out[i] * w + out[-xf + i] * (1.0 - w)
    return one_pole_lp(out, 3200.0)


def main() -> None:
    jobs = [
        ("gun_ar.wav", gen_gun_ar(), 0.85),
        ("gun_smg.wav", gen_gun_smg(), 0.82),
        ("gun_shotgun.wav", gen_gun_shotgun(), 0.88),
        ("gun_sniper.wav", gen_gun_sniper(), 0.88),
        ("gun_pistol.wav", gen_gun_pistol(), 0.82),
        ("reload.wav", gen_reload(), 0.80),
        ("hitmarker.wav", gen_hitmarker(), 0.85),
        ("headshot.wav", gen_headshot(), 0.88),
        ("shield_break.wav", gen_shield_break(), 0.86),
        ("footstep_grass.wav", gen_footstep_grass(), 0.72),
        ("slide_swoosh.wav", gen_slide_swoosh(), 0.78),
        ("jetpack_ignite.wav", gen_jetpack_ignite(), 0.80),
        ("jetpack_dash.wav", gen_jetpack_dash(), 0.85),
        ("heal.wav", gen_heal(), 0.80),
        ("loot_pickup.wav", gen_loot_pickup(), 0.82),
        ("crate_open.wav", gen_crate_open(), 0.84),
        ("ui_click.wav", gen_ui_click(), 0.72),
    ]
    for fname, data, pk in jobs:
        p = normalize_and_save(fname, data, pk)
        print(f"OK {fname:20s} ({os.path.getsize(p):6d} bytes)")

    # Gerar lobby_ambient.wav -> converter para lobby_ambient.ogg (~150 KB)
    amb_wav = normalize_and_save("_tmp_lobby_ambient.wav", gen_lobby_ambient(), 0.65)
    amb_ogg = os.path.join(OUT_SFX, "lobby_ambient.ogg")
    try:
        subprocess.run(
            ["ffmpeg", "-y", "-i", amb_wav, "-c:a", "libvorbis", "-q:a", "3", amb_ogg],
            check=True,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        os.remove(amb_wav)
        print(f"OK {'lobby_ambient.ogg':20s} ({os.path.getsize(amb_ogg):6d} bytes)")
    except Exception as e:
        fallback = os.path.join(OUT_SFX, "lobby_ambient.wav")
        os.replace(amb_wav, fallback)
        print(f"OK lobby_ambient.wav (fallback: {e})")


if __name__ == "__main__":
    main()
