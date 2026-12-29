#!/usr/bin/env python3
"""Gera o SFX minimalista da abertura 2D da NOVA STUDIO.

Linha do tempo (sincronizada com scenes/intro/nova_studio_splash.gd):
  0.00-0.30  silencio
  0.30-0.85  pad grave espacial sutil subindo com o anel do eclipse
  0.85-1.35  whoosh limpo + brilho cristalino (chime harmonico) no corte do feixe
  1.35-3.40  cauda reverberada elegante em fade-out total
Saida: assets/audio/sfx/nova_studio_intro.wav (44.1 kHz, estereo, 16-bit, 3.6 s)
"""
import os
import wave
import numpy as np

SR = 44100
DUR = 3.6
N = int(round(SR * DUR))
T = np.arange(N) / SR
rng = np.random.default_rng(20261228)

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio", "sfx", "nova_studio_intro.wav")


def smooth(x):
    x = np.clip(x, 0.0, 1.0)
    return x * x * (3.0 - 2.0 * x)


def fft_filter(x, gain_fn):
    spec = np.fft.rfft(x)
    freqs = np.fft.rfftfreq(len(x), 1.0 / SR)
    return np.fft.irfft(spec * gain_fn(freqs), n=len(x))


def bandpass(x, lo, hi, order=2.0):
    def g(f):
        f = np.maximum(f, 1e-6)
        hp = 1.0 / np.sqrt(1.0 + (lo / f) ** (2 * order))
        lp = 1.0 / np.sqrt(1.0 + (f / hi) ** (2 * order))
        return hp * lp
    return fft_filter(x, g)


def pan(mono, p):
    """p em [-1, 1]; lei de potencia constante."""
    ang = (p + 1.0) * 0.25 * np.pi
    return np.stack([mono * np.cos(ang), mono * np.sin(ang)], axis=1)


# ── 1. Pad grave espacial (0.30 -> cresce ate ~0.95, depois sustenta sob a cauda) ──
pad_env = smooth((T - 0.30) / 0.62)
pad_env *= 1.0 - smooth((T - 1.30) / 1.95)
pad = np.zeros((N, 2))
partials = [
    (55.00, 1.00, -0.15, 0.00),
    (55.35, 0.70, 0.25, 0.40),
    (82.41, 0.42, 0.35, 1.10),
    (110.00, 0.30, -0.35, 2.00),
    (164.81, 0.10, 0.10, 0.70),
]
for f, amp, p, ph in partials:
    trem = 1.0 + 0.06 * np.sin(2 * np.pi * 0.45 * T + ph)
    pad += pan(np.sin(2 * np.pi * f * T + ph) * amp * trem, p)
# brilho harmonico muito leve que abre junto com o pad
pad += pan(np.sin(2 * np.pi * 220.0 * T) * 0.05 * smooth((T - 0.55) / 0.4), 0.0)
pad *= pad_env[:, None] * 0.20

# ── 2. Whoosh limpo (0.85-1.35): ruido filtrado com banda subindo e varrendo o estereo ──
noise = rng.standard_normal(N)
whoosh = np.zeros((N, 2))
# soma de bandas com centros que sobem no tempo (feito por janelas curtas sobrepostas)
centers = [(0.80, 500.0), (0.92, 1100.0), (1.02, 2200.0), (1.12, 3400.0), (1.24, 4200.0)]
for tc, fc in centers:
    w = np.exp(-0.5 * ((T - tc) / 0.085) ** 2)
    b = bandpass(noise, fc * 0.62, fc * 1.55, order=2.0)
    b /= max(np.max(np.abs(b)), 1e-9)
    p = np.clip((tc - 1.02) / 0.25, -1.0, 1.0) * 0.7  # varre da esquerda para a direita como o feixe
    whoosh += pan(b * w, p)
whoosh_env = smooth((T - 0.80) / 0.12) * (1.0 - smooth((T - 1.06) / 0.34))
whoosh *= whoosh_env[:, None] * 0.42

# ── 3. Chime cristalino harmonico no corte (ataque em ~0.88, pico ~0.96) ──
chime = np.zeros((N, 2))
t0 = 0.88
tc_ = np.maximum(T - t0, 0.0)
attack = smooth((T - t0) / 0.07)
bell = [
    (1318.51, 1.00, 1.30, -0.20),   # E6
    (1975.53, 0.55, 1.05, 0.25),    # B6
    (2637.02, 0.42, 0.85, 0.10),    # E7
    (3135.96, 0.22, 0.65, -0.30),   # G7
    (3951.07, 0.16, 0.50, 0.35),    # B7
    (5274.04, 0.08, 0.36, 0.00),    # E8
    (659.26, 0.30, 1.60, 0.00),     # E5 corpo
]
for f, amp, decay, p in bell:
    shimmer = 1.0 + 0.004 * np.sin(2 * np.pi * 5.2 * tc_)
    tone = np.sin(2 * np.pi * f * shimmer * tc_) * np.exp(-tc_ / decay)
    chime += pan(tone * amp, p)
chime *= attack[:, None] * (T >= t0)[:, None] * 0.30

# ── 4. Reverb sintetico (resposta ao impulso de ruidos decorrelacionados com decaimento) ──
def make_ir(seed, length_s=2.2, decay=0.62):
    r = np.random.default_rng(seed)
    n = int(SR * length_s)
    t = np.arange(n) / SR
    ir = r.standard_normal(n) * np.exp(-t / decay)
    ir = bandpass(ir, 180.0, 7500.0, order=1.5)
    # pequenas reflexoes iniciais
    for d, a in [(0.023, 0.5), (0.041, 0.4), (0.067, 0.3)]:
        ir[int(d * SR)] += a
    ir[: int(0.008 * SR)] *= np.linspace(0.0, 1.0, int(0.008 * SR))
    return ir / np.sqrt(np.sum(ir ** 2))


def conv(x, ir):
    n = len(x) + len(ir) - 1
    nfft = 1 << (n - 1).bit_length()
    y = np.fft.irfft(np.fft.rfft(x, nfft) * np.fft.rfft(ir, nfft), nfft)[:n]
    return y[: len(x)]


dry_fx = whoosh + chime
wet = np.stack([conv(dry_fx[:, 0], make_ir(1)), conv(dry_fx[:, 1], make_ir(2))], axis=1)
wet_pad = np.stack([conv(pad[:, 0], make_ir(3, 2.4, 0.8)), conv(pad[:, 1], make_ir(4, 2.4, 0.8))], axis=1)

mix = pad + dry_fx + wet * 0.55 + wet_pad * 0.35

# ── 5. Fade-out total ate 3.40 s e silencio final ──
fade = 1.0 - smooth((T - 1.60) / 1.80)
fade[T >= 3.40] = 0.0
mix *= fade[:, None]
mix[T < 0.30] = 0.0

# Normaliza para pico ~ -3 dBFS (sem clipping)
peak = np.max(np.abs(mix))
mix *= (10 ** (-3.0 / 20.0)) / max(peak, 1e-9)

pcm = np.round(np.clip(mix, -1.0, 1.0) * 32767.0).astype("<i2")
os.makedirs(os.path.dirname(OUT), exist_ok=True)
with wave.open(OUT, "wb") as w:
    w.setnchannels(2)
    w.setsampwidth(2)
    w.setframerate(SR)
    w.writeframes(pcm.tobytes())

# Relatorio rapido
def rms_db(a, b):
    seg = mix[int(a * SR): int(b * SR)]
    return 20 * np.log10(max(np.sqrt(np.mean(seg ** 2)), 1e-12))

print("WROTE", os.path.normpath(OUT))
print("peak_dbfs=%.2f" % (20 * np.log10(np.max(np.abs(mix)))))
for a, b in [(0.0, 0.30), (0.30, 0.85), (0.85, 1.35), (1.35, 2.40), (2.40, 3.40), (3.40, 3.60)]:
    print("rms %.2f-%.2f: %.1f dBFS" % (a, b, rms_db(a, b)))
