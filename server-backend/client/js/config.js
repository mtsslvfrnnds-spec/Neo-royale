export const SKINS = [
  {
    id: "recruta",
    name: "Recruta Salsicha",
    rarity: "Comum",
    rarityColor: "#4ade80",
    desc: "Capacete tático verde, mochila militar e muita coragem.",
    bodyColor: "#ff9e7d",
    suitColor: "#2563eb",
    accentColor: "#facc15",
    bootColor: "#1e293b",
    hatType: "helmet",
    hatColor: "#16a34a",
    packColor: "#15803d",
  },
  {
    id: "ninja",
    name: "Ninja Neon",
    rarity: "Épica",
    rarityColor: "#22d3ee",
    desc: "Faixa luminosa ciano, máscara furtiva e katana nas costas.",
    bodyColor: "#ffad8f",
    suitColor: "#0f172a",
    accentColor: "#22d3ee",
    bootColor: "#06b6d4",
    hatType: "ninja",
    hatColor: "#0f172a",
    packColor: "#1e293b",
  },
  {
    id: "astronauta",
    name: "Astronauta",
    rarity: "Épica",
    rarityColor: "#38bdf8",
    desc: "Capacete bolha espacial e jetpack com propulsores duplos.",
    bodyColor: "#ffd0b8",
    suitColor: "#f8fafc",
    accentColor: "#f97316",
    bootColor: "#334155",
    hatType: "astronaut",
    hatColor: "#e2e8f0",
    packColor: "#cbd5e1",
  },
  {
    id: "samurai",
    name: "Samurai Dourado",
    rarity: "Lendária",
    rarityColor: "#fbbf24",
    desc: "Elmo kabuto com chifres de ouro e armadura real.",
    bodyColor: "#ff9e7d",
    suitColor: "#991b1b",
    accentColor: "#fbbf24",
    bootColor: "#78350f",
    hatType: "samurai",
    hatColor: "#f59e0b",
    packColor: "#b45309",
  },
  {
    id: "ciberpunk",
    name: "Ciber Punk",
    rarity: "Épica",
    rarityColor: "#f472b6",
    desc: "Moicano neon magenta, óculos cyber e bateria futurista.",
    bodyColor: "#ff9878",
    suitColor: "#3b0764",
    accentColor: "#f43f5e",
    bootColor: "#ec4899",
    hatType: "cyberpunk",
    hatColor: "#ec4899",
    packColor: "#701a75",
  },
  {
    id: "pirata",
    name: "Pirata Espacial",
    rarity: "Rara",
    rarityColor: "#a855f7",
    desc: "Chapéu tricórnio, tapa-olho estiloso e baú turbo.",
    bodyColor: "#ff9e7d",
    suitColor: "#7c2d12",
    accentColor: "#fbbf24",
    bootColor: "#451a03",
    hatType: "pirate",
    hatColor: "#1e1b4b",
    packColor: "#92400e",
  },
];

export const WEAPONS = [
  {
    id: "pistola",
    slot: 1,
    name: "Pistola",
    shortName: "Pistola",
    damage: 20,
    fireRate: 0.28,
    magSize: 15,
    reloadTime: 1.1,
    range: 75,
    spread: 0.018,
    pellets: 1,
    auto: false,
    color: "#94a3b8",
    accent: "#38bdf8",
    tracerColor: 0xfff08a,
  },
  {
    id: "smg",
    slot: 2,
    name: "SMG",
    shortName: "SMG",
    damage: 14,
    fireRate: 0.095,
    magSize: 32,
    reloadTime: 1.4,
    range: 68,
    spread: 0.036,
    pellets: 1,
    auto: true,
    color: "#f97316",
    accent: "#fde047",
    tracerColor: 0xffb74d,
  },
  {
    id: "rifle",
    slot: 3,
    name: "Rifle de Assalto",
    shortName: "Rifle",
    damage: 24,
    fireRate: 0.145,
    magSize: 28,
    reloadTime: 1.65,
    range: 110,
    spread: 0.016,
    pellets: 1,
    auto: true,
    color: "#22d3ee",
    accent: "#0ea5e9",
    tracerColor: 0x38f9ff,
  },
  {
    id: "escopeta",
    slot: 4,
    name: "Escopeta",
    shortName: "Escopeta",
    damage: 16,
    fireRate: 0.72,
    magSize: 6,
    reloadTime: 1.9,
    range: 36,
    spread: 0.085,
    pellets: 5,
    auto: false,
    color: "#ef4444",
    accent: "#fca5a5",
    tracerColor: 0xff7043,
  },
  {
    id: "sniper",
    slot: 5,
    name: "Sniper",
    shortName: "Sniper",
    damage: 78,
    fireRate: 1.15,
    magSize: 5,
    reloadTime: 2.1,
    range: 175,
    spread: 0.003,
    pellets: 1,
    auto: false,
    color: "#a855f7",
    accent: "#e879f9",
    tracerColor: 0xe879f9,
  },
];

export const RANK_TIERS = [
  { id: "bronze", name: "Bronze", minRp: 0, color: "#cd7f32", icon: "🥉" },
  { id: "prata", name: "Prata", minRp: 400, color: "#cbd5e1", icon: "🥈" },
  { id: "ouro", name: "Ouro", minRp: 900, color: "#fbbf24", icon: "🥇" },
  { id: "platina", name: "Platina", minRp: 1500, color: "#38bdf8", icon: "💎" },
  { id: "diamante", name: "Diamante", minRp: 2200, color: "#818cf8", icon: "💠" },
  { id: "mestre", name: "Mestre", minRp: 3000, color: "#f472b6", icon: "👑" },
  { id: "neo_lendario", name: "Neo Lendário", minRp: 4000, color: "#22d3ee", icon: "⚡" },
];

export function getTierInfo(rp) {
  let current = RANK_TIERS[0];
  let next = RANK_TIERS[1];
  for (let i = 0; i < RANK_TIERS.length; i++) {
    if (rp >= RANK_TIERS[i].minRp) {
      current = RANK_TIERS[i];
      next = RANK_TIERS[i + 1] || null;
    }
  }
  const progress = next
    ? Math.min(1, Math.max(0, (rp - current.minRp) / (next.minRp - current.minRp)))
    : 1;
  return { current, next, progress };
}

export function getSkinById(id) {
  return SKINS.find((s) => s.id === id) || SKINS[0];
}

export function getWeaponById(id) {
  return WEAPONS.find((w) => w.id === id) || WEAPONS[2];
}

const STORAGE_KEY = "neo_royale_v01_state";

export function loadLocalState() {
  const defaultServerUrl =
    typeof window !== "undefined" && window.location.protocol.startsWith("http")
      ? window.location.origin
      : "http://localhost:3080";

  const defaults = {
    playerId: "nr-" + Math.random().toString(36).slice(2, 10),
    name: "Salsicha" + Math.floor(100 + Math.random() * 899),
    skin: "recruta",
    rp: 250,
    wins: 0,
    kills: 0,
    matches: 0,
    settings: {
      quality: "medio", // baixo | medio | alto
      sensitivity: 1.0,
      fov: 70,
      sfxVolume: 0.7,
      musicVolume: 0.25,
      controlMode: "auto", // auto | mobile | pc
      serverUrl: defaultServerUrl,
    },
  };
  try {
    const raw = localStorage.getItem(STORAGE_KEY);
    if (!raw) return defaults;
    const parsed = JSON.parse(raw);
    return {
      ...defaults,
      ...parsed,
      settings: {
        ...defaults.settings,
        ...(parsed.settings || {}),
        serverUrl: parsed.settings?.serverUrl || defaultServerUrl,
      },
    };
  } catch {
    return defaults;
  }
}

export function saveLocalState(st) {
  try {
    localStorage.setItem(STORAGE_KEY, JSON.stringify(st));
  } catch {
    // ignore storage quota
  }
}
