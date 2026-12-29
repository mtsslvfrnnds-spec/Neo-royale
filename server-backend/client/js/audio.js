class AudioEngine {
  constructor() {
    this.ctx = null;
    this.sfxVolume = 0.7;
    this.musicVolume = 0.25;
    this.musicTimer = null;
    this.musicStep = 0;
    this.musicPlaying = false;
  }

  ensure() {
    if (!this.ctx && typeof window !== "undefined") {
      const AC = window.AudioContext || window.webkitAudioContext;
      if (AC) this.ctx = new AC();
    }
    if (this.ctx && this.ctx.state === "suspended") {
      this.ctx.resume().catch(() => {});
    }
    return this.ctx;
  }

  setVolumes(sfx, music) {
    this.sfxVolume = Math.max(0, Math.min(1, Number(sfx) || 0));
    this.musicVolume = Math.max(0, Math.min(1, Number(music) || 0));
  }

  playTone({ freq = 440, endFreq = 220, duration = 0.12, type = "triangle", gain = 0.25 }) {
    if (this.sfxVolume <= 0.01) return;
    const ctx = this.ensure();
    if (!ctx) return;
    const now = ctx.currentTime;
    const osc = ctx.createOscillator();
    const g = ctx.createGain();
    osc.type = type;
    osc.frequency.setValueAtTime(freq, now);
    osc.frequency.exponentialRampToValueAtTime(Math.max(30, endFreq), now + duration);
    g.gain.setValueAtTime(gain * this.sfxVolume, now);
    g.gain.exponentialRampToValueAtTime(0.001, now + duration);
    osc.connect(g);
    g.connect(ctx.destination);
    osc.start(now);
    osc.stop(now + duration + 0.01);
  }

  playShoot(weaponId) {
    if (weaponId === "sniper") {
      this.playTone({ freq: 520, endFreq: 70, duration: 0.22, type: "sawtooth", gain: 0.32 });
    } else if (weaponId === "escopeta") {
      this.playTone({ freq: 240, endFreq: 55, duration: 0.2, type: "square", gain: 0.3 });
    } else if (weaponId === "smg") {
      this.playTone({ freq: 620, endFreq: 180, duration: 0.07, type: "square", gain: 0.18 });
    } else if (weaponId === "pistola") {
      this.playTone({ freq: 520, endFreq: 150, duration: 0.1, type: "triangle", gain: 0.22 });
    } else {
      this.playTone({ freq: 440, endFreq: 120, duration: 0.11, type: "sawtooth", gain: 0.22 });
    }
  }

  playHit() {
    this.playTone({ freq: 980, endFreq: 1320, duration: 0.06, type: "sine", gain: 0.22 });
  }

  playElim() {
    this.playTone({ freq: 520, endFreq: 1040, duration: 0.18, type: "triangle", gain: 0.26 });
  }

  playReload() {
    this.playTone({ freq: 300, endFreq: 480, duration: 0.12, type: "sine", gain: 0.16 });
  }

  playJump() {
    this.playTone({ freq: 210, endFreq: 460, duration: 0.14, type: "sine", gain: 0.18 });
  }

  playLoot() {
    this.playTone({ freq: 660, endFreq: 990, duration: 0.15, type: "triangle", gain: 0.22 });
  }

  playHeal() {
    this.playTone({ freq: 420, endFreq: 840, duration: 0.25, type: "sine", gain: 0.22 });
  }

  playClick() {
    this.playTone({ freq: 720, endFreq: 520, duration: 0.05, type: "sine", gain: 0.14 });
  }

  playVictory() {
    const notes = [523, 659, 784, 1046];
    notes.forEach((n, i) => {
      setTimeout(() => this.playTone({ freq: n, endFreq: n * 1.02, duration: 0.22, type: "triangle", gain: 0.25 }), i * 110);
    });
  }

  startMusic() {
    if (this.musicPlaying) return;
    this.musicPlaying = true;
    const scale = [261.6, 329.6, 392.0, 440.0, 523.2, 440.0, 392.0, 329.6];
    this.musicTimer = setInterval(() => {
      if (this.musicVolume <= 0.01 || !this.ctx || this.ctx.state !== "running") return;
      const freq = scale[this.musicStep % scale.length];
      this.musicStep++;
      const now = this.ctx.currentTime;
      const osc = this.ctx.createOscillator();
      const g = this.ctx.createGain();
      osc.type = "triangle";
      osc.frequency.setValueAtTime(freq, now);
      g.gain.setValueAtTime(0.06 * this.musicVolume, now);
      g.gain.exponentialRampToValueAtTime(0.001, now + 0.28);
      osc.connect(g);
      g.connect(this.ctx.destination);
      osc.start(now);
      osc.stop(now + 0.3);
    }, 360);
  }

  stopMusic() {
    this.musicPlaying = false;
    if (this.musicTimer) {
      clearInterval(this.musicTimer);
      this.musicTimer = null;
    }
  }
}

export const audio = new AudioEngine();
