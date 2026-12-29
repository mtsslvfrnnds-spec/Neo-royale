// Neo Royale — Ranqueada Temporada 05 (backend autoritativo)
// Fonte única de verdade das fórmulas: scripts/autoload/rank_system.gd (cliente Godot 4).
// Constantes, tabela de colocação, taxa de entrada e escudo replicados 1:1 desse arquivo.
// Regras exclusivas do servidor (não existem no cliente): abandono progressivo e perdão de perda de 50%.
// Tabelas e contrato: design/ranqueada_servidor_matchmaking.md.
import { loadStore, saveStore, sanitizeText } from "./store.js";

export const RANKED_SEASON = {
  id: "05",
  name: "Temporada 05",
  map: "Ilha Verde",
  playersPerMatch: 40,
  region: "SA",
};

// Mesmos limites de rank_system.gd: a patente vale a partir de minPts (inclusivo);
// maxPts é o início da próxima patente (exclusivo). Apex não tem teto.
export const RANKED_TIERS = [
  { id: "bronze", name: "Bronze", minPts: 0, maxPts: 100, color: "#CD7F4A", entryCost: 0, band: "bronze_prata" },
  { id: "prata", name: "Prata", minPts: 100, maxPts: 200, color: "#C0C8D4", entryCost: -8, band: "bronze_prata" },
  { id: "ouro", name: "Ouro", minPts: 200, maxPts: 400, color: "#F5C542", entryCost: -16, band: "ouro_diamante" },
  { id: "diamante", name: "Diamante", minPts: 400, maxPts: 700, color: "#5CE1E6", entryCost: -24, band: "ouro_diamante" },
  { id: "mitico", name: "Mítico", minPts: 700, maxPts: 1100, color: "#B86BFF", entryCost: -32, band: "mitico_radiante_apex" },
  { id: "radiante", name: "Radiante", minPts: 1100, maxPts: 1800, color: "#FFE082", entryCost: -40, band: "mitico_radiante_apex" },
  { id: "apex", name: "Apex", minPts: 1800, maxPts: -1, color: "#FF5A36", entryCost: -48, band: "mitico_radiante_apex" },
];

export const MATCHMAKING_BANDS = {
  bronze_prata: { id: "bronze_prata", label: "Bronze/Prata", tiers: ["bronze", "prata"] },
  ouro_diamante: { id: "ouro_diamante", label: "Ouro/Diamante", tiers: ["ouro", "diamante"] },
  mitico_radiante_apex: { id: "mitico_radiante_apex", label: "Mítico/Radiante/Apex", tiers: ["mitico", "radiante", "apex"] },
};

// Divisões: III (mais baixa) → I (mais alta). Apex é dividido em faixas fixas de 200 PTS.
const DIVISION_RANGES = {
  bronze: [[0, 34], [34, 67], [67, 100]],
  prata: [[100, 134], [134, 167], [167, 200]],
  ouro: [[200, 267], [267, 334], [334, 400]],
  diamante: [[400, 500], [500, 600], [600, 700]],
  mitico: [[700, 834], [834, 967], [967, 1100]],
  radiante: [[1100, 1334], [1334, 1567], [1567, 1800]],
  apex: [[1800, 2000], [2000, 2200], [2200, -1]],
};
const DIVISION_LABELS = ["III", "II", "I"];

// PLACEMENT_TABLE de rank_system.gd
export const PLACEMENT_TABLE = [
  { minPos: 1, maxPos: 1, rp: 65 },
  { minPos: 2, maxPos: 2, rp: 48 },
  { minPos: 3, maxPos: 3, rp: 38 },
  { minPos: 4, maxPos: 5, rp: 28 },
  { minPos: 6, maxPos: 10, rp: 18 },
  { minPos: 11, maxPos: 15, rp: 10 },
  { minPos: 16, maxPos: 25, rp: 4 },
  { minPos: 26, maxPos: 40, rp: 0 },
];

// Constantes de rank_system.gd
export const KILL_RP_EACH = 10;
export const KILL_RP_CAP = 10;
export const DAMAGE_PER_RP = 150;
export const DAMAGE_RP_CAP = 12;
export const SURVIVAL_SEC_PER_RP = 45;
export const SURVIVAL_RP_CAP = 15;
export const MVP_BONUS_RP = 12;
export const SHIELD_MAX = 3; // clampi(demotion_shields, 0, 3) em load_ranked_data()
export const SHIELD_INITIAL = 1; // var demotion_shields: int = 1
export const SHIELD_ON_PROMOTION = 1; // if promoted: demotion_shields = 1

export const RP_RULES = {
  abandonExtraPenalty: [15, 25, 40, 60],
  abandonCooldownMinutes: [5, 15, 30, 60, 120],
  abandonDecayMs: 7 * 24 * 3600 * 1000,
  lossForgivenessRatio: 0.5,
  reconnectWindowSec: 90,
  historyLimit: 20,
  maxSurvivalSeconds: 1800,
  maxDamage: 20000,
};

const MATCH_ID_RE = /^[A-Za-z0-9_.:-]{1,80}$/;
const PAYLOAD_HASH_RE = /^[a-fA-F0-9]{64}$/;

// ---------------------------------------------------------------- patentes

export function getRankedTier(pts) {
  const p = Math.max(0, Math.floor(Number(pts) || 0));
  let tier = RANKED_TIERS[0];
  for (const t of RANKED_TIERS) if (p >= t.minPts) tier = t;
  return tier;
}

export function getRankedTierIndex(pts) {
  const t = getRankedTier(pts);
  return RANKED_TIERS.findIndex((x) => x.id === t.id);
}

export function getDivision(pts) {
  const p = Math.max(0, Math.floor(Number(pts) || 0));
  const tier = getRankedTier(p);
  const ranges = DIVISION_RANGES[tier.id];
  let idx = 0;
  for (let i = 0; i < ranges.length; i++) if (p >= ranges[i][0]) idx = i;
  const [floor, ceil] = ranges[idx];
  return {
    tier,
    divisionIndex: idx,
    division: DIVISION_LABELS[idx],
    floor,
    ceil,
    label: tier.name + " " + DIVISION_LABELS[idx],
  };
}

export function describeRank(pts) {
  const p = Math.max(0, Math.floor(Number(pts) || 0));
  const d = getDivision(p);
  const tier = d.tier;
  const tierIdx = RANKED_TIERS.findIndex((x) => x.id === tier.id);
  const nextTier = RANKED_TIERS[tierIdx + 1] || null;
  const progress =
    tier.maxPts < 0 ? 1 : Math.max(0, Math.min(1, (p - tier.minPts) / (tier.maxPts - tier.minPts)));
  // Próxima divisão (dentro da patente ou a primeira da próxima)
  let nextDivision = null;
  if (d.ceil > 0) {
    const nd = getDivision(d.ceil);
    nextDivision = { label: nd.label, minPts: d.ceil, ptsNeeded: d.ceil - p };
  }
  return {
    tierId: tier.id,
    tier: tier.name,
    tierIndex: tierIdx,
    division: d.division,
    label: d.label,
    color: tier.color,
    tierMinPts: tier.minPts,
    tierMaxPts: tier.maxPts,
    divisionFloorPts: d.floor,
    nextDivision,
    nextTier: nextTier ? nextTier.name : null,
    ptsToNextTier: nextTier ? nextTier.minPts - p : 0,
    progressToNextTier: Math.round(progress * 1000) / 1000,
    badge: tier.name.toUpperCase() + " • " + p + " PTS",
    matchmakingBand: MATCHMAKING_BANDS[tier.band].label,
  };
}

// ---------------------------------------------------------------- fórmula

// get_placement_rp(): clampi(placement, 1, 40)
export function placementRp(placement) {
  const pos = Math.max(1, Math.min(40, Math.floor(Number(placement) || 1)));
  for (const row of PLACEMENT_TABLE) if (pos >= row.minPos && pos <= row.maxPos) return row.rp;
  return 0;
}

// kill_rp := mini(kills, KILL_RP_CAP) * KILL_RP_EACH
export function killsRp(kills) {
  const k = Math.max(0, Math.floor(Number(kills) || 0));
  return Math.min(k, KILL_RP_CAP) * KILL_RP_EACH;
}

// damage_rp := mini(int(floor(damage / DAMAGE_PER_RP)), DAMAGE_RP_CAP)
export function damageRp(damage) {
  const d = Math.max(0, Number(damage) || 0);
  return Math.min(DAMAGE_RP_CAP, Math.floor(d / DAMAGE_PER_RP));
}

// survival_rp := mini(int(floor(survival_sec / SURVIVAL_SEC_PER_RP)), SURVIVAL_RP_CAP)
export function survivalRp(seconds) {
  const s = Math.max(0, Number(seconds) || 0);
  return Math.min(SURVIVAL_RP_CAP, Math.floor(s / SURVIVAL_SEC_PER_RP));
}

// ---------------------------------------------------------------- persistência

function defaultRanked() {
  return { season: RANKED_SEASON.id, profiles: {}, processedMatches: {} };
}

function rankedState() {
  const s = loadStore();
  if (!s.ranked || typeof s.ranked !== "object") s.ranked = defaultRanked();
  if (!s.ranked.profiles) s.ranked.profiles = {};
  if (!s.ranked.processedMatches) s.ranked.processedMatches = {};
  return s.ranked;
}

function newProfile(id, name) {
  return {
    playerId: id,
    name: name || "Jogador",
    season: RANKED_SEASON.id,
    pts: 0,
    peakPts: 0,
    shield: { charges: SHIELD_INITIAL },
    abandon: { events: [] },
    stats: {
      matches: 0,
      wins: 0,
      top5: 0,
      top10: 0,
      kills: 0,
      deaths: 0,
      damage: 0,
      survivalSeconds: 0,
      mvps: 0,
      placementSum: 0,
      abandonments: 0,
      forgivenLosses: 0,
    },
    history: [],
    createdAt: new Date().toISOString(),
    updatedAt: null,
  };
}

function activeAbandonEvents(profile, now = Date.now()) {
  const ev = (profile.abandon && profile.abandon.events) || [];
  return ev.filter((t) => now - t < RP_RULES.abandonDecayMs);
}

function cooldownUntil(profile) {
  const ev = activeAbandonEvents(profile);
  if (!ev.length) return null;
  const last = Math.max(...ev);
  const idx = Math.min(ev.length, RP_RULES.abandonCooldownMinutes.length) - 1;
  const until = last + RP_RULES.abandonCooldownMinutes[idx] * 60_000;
  return until > Date.now() ? until : null;
}

function round2(n) {
  return Math.round(n * 100) / 100;
}

export function serializeRankedProfile(profile, { isNew = false } = {}) {
  const st = profile.stats;
  const rank = describeRank(profile.pts);
  const cd = cooldownUntil(profile);
  const active = activeAbandonEvents(profile);
  return {
    playerId: profile.playerId,
    name: profile.name,
    season: RANKED_SEASON.name,
    isNewProfile: isNew,
    pts: profile.pts,
    rp: profile.pts,
    peakPts: profile.peakPts,
    rank,
    demotionShield: {
      charges: profile.shield.charges,
      maxCharges: SHIELD_MAX,
      active: profile.shield.charges > 0 && rank.tierIndex > 0,
      protectsFloorOf: rank.tier,
      floorPts: rank.tierMinPts,
      grantedOnPromotion: SHIELD_ON_PROMOTION,
    },
    seasonStats: {
      season: RANKED_SEASON.name,
      matches: st.matches,
      wins: st.wins,
      top5: st.top5,
      top10: st.top10,
      kills: st.kills,
      deaths: st.deaths,
      damage: st.damage,
      survivalSeconds: st.survivalSeconds,
      avgSurvivalSeconds: st.matches ? Math.round(st.survivalSeconds / st.matches) : 0,
      mvps: st.mvps,
      winRate: st.matches ? round2((st.wins / st.matches) * 100) : 0,
      kd: round2(st.kills / Math.max(1, st.deaths)),
      avgPlacement: st.matches ? round2(st.placementSum / st.matches) : 0,
      abandonments: st.abandonments,
      forgivenLosses: st.forgivenLosses,
    },
    penalties: {
      activeAbandonments: active.length,
      queueCooldownUntil: cd ? new Date(cd).toISOString() : null,
      queueCooldownRemainingSec: cd ? Math.ceil((cd - Date.now()) / 1000) : 0,
    },
    history: profile.history,
    updatedAt: profile.updatedAt,
  };
}

export function getRankedProfile(playerId) {
  const id = sanitizeText(playerId, 64);
  if (!id) return { status: 400, body: { ok: false, error: "playerId inválido." } };
  const r = rankedState();
  const existing = Object.prototype.hasOwnProperty.call(r.profiles, id) ? r.profiles[id] : null;
  const profile = existing || newProfile(id);
  return {
    status: 200,
    body: { ok: true, season: RANKED_SEASON, profile: serializeRankedProfile(profile, { isNew: !existing }) },
  };
}

function isInt(v) {
  return typeof v === "number" && Number.isInteger(v);
}

function toNumber(v) {
  if (typeof v === "number") return v;
  if (typeof v === "string" && v.trim() !== "" && Number.isFinite(Number(v))) return Number(v);
  return NaN;
}

export function validateMatchResult(body) {
  const errors = [];
  const playerId = sanitizeText(body.playerId, 64);
  if (!playerId) errors.push("playerId é obrigatório.");
  const matchId = typeof body.matchId === "string" ? body.matchId.trim() : "";
  if (!matchId || !MATCH_ID_RE.test(matchId)) errors.push("matchId é obrigatório (1–80 caracteres: letras, números, _ . : -).");

  const totalPlayers = body.totalPlayers === undefined ? 40 : toNumber(body.totalPlayers);
  if (!isInt(totalPlayers) || totalPlayers < 2 || totalPlayers > 40) errors.push("totalPlayers deve ser inteiro entre 2 e 40.");

  const placement = toNumber(body.placement);
  if (!isInt(placement) || placement < 1 || placement > (Number.isFinite(totalPlayers) ? totalPlayers : 40)) {
    errors.push("placement deve ser inteiro entre 1 e totalPlayers.");
  }

  const kills = body.kills === undefined ? 0 : toNumber(body.kills);
  if (!isInt(kills) || kills < 0 || kills > (Number.isFinite(totalPlayers) ? totalPlayers - 1 : 39)) {
    errors.push("kills deve ser inteiro entre 0 e totalPlayers - 1.");
  }

  const damage = body.damage === undefined ? 0 : toNumber(body.damage);
  if (!Number.isFinite(damage) || damage < 0 || damage > RP_RULES.maxDamage) {
    errors.push("damage deve estar entre 0 e " + RP_RULES.maxDamage + ".");
  }
  if (Number.isFinite(damage) && Number.isFinite(kills) && damage > kills * 3000 + 3000) {
    errors.push("damage implausível para o número de abates.");
  }

  const survivalRaw = body.survivalSeconds !== undefined ? body.survivalSeconds : body.survival_sec;
  const survivalSeconds = survivalRaw === undefined ? 0 : toNumber(survivalRaw);
  if (!Number.isFinite(survivalSeconds) || survivalSeconds < 0 || survivalSeconds > RP_RULES.maxSurvivalSeconds) {
    errors.push("survivalSeconds deve estar entre 0 e " + RP_RULES.maxSurvivalSeconds + ".");
  }

  const teamSize = body.teamSize === undefined ? 1 : toNumber(body.teamSize);
  if (![1, 2, 4].includes(teamSize)) errors.push("teamSize deve ser 1, 2 ou 4.");

  for (const f of ["mvp", "is_mvp", "abandoned", "teammateAbandoned"]) {
    if (body[f] !== undefined && typeof body[f] !== "boolean") errors.push(f + " deve ser booleano.");
  }

  // payloadHash / payload_hash opcional: SHA-256 hex de 64 caracteres, normalizado para minúsculas.
  let payloadHash = null;
  const hashCamel = body.payloadHash;
  const hashSnake = body.payload_hash;
  if (hashCamel !== undefined && hashSnake !== undefined && String(hashCamel).toLowerCase() !== String(hashSnake).toLowerCase()) {
    errors.push("payloadHash e payload_hash foram enviados com valores diferentes.");
  }
  const hashRaw = hashCamel !== undefined ? hashCamel : hashSnake;
  if (hashRaw !== undefined && hashRaw !== null) {
    if (typeof hashRaw !== "string" || !PAYLOAD_HASH_RE.test(hashRaw.trim())) {
      errors.push("payloadHash deve ser um SHA-256 hexadecimal de exatamente 64 caracteres.");
    } else {
      payloadHash = hashRaw.trim().toLowerCase();
    }
  }

  return {
    errors,
    value: {
      playerId,
      matchId,
      name: body.name !== undefined ? sanitizeText(body.name, 18, "") : "",
      placement,
      totalPlayers,
      kills,
      damage: Math.round(damage),
      survivalSeconds: Math.round(survivalSeconds),
      teamSize,
      // rank_system.gd: is_mvp padrão = (placement == 1) quando o campo não é enviado.
      mvp: body.mvp !== undefined ? body.mvp === true : body.is_mvp !== undefined ? body.is_mvp === true : placement === 1,
      payloadHash,
      abandoned: body.abandoned === true,
      teammateAbandoned: body.teammateAbandoned === true,
    },
  };
}

export function applyRankedMatchResult(body) {
  const { errors, value: v } = validateMatchResult(body || {});
  if (errors.length) return { status: 400, body: { ok: false, error: "Dados da partida inválidos.", details: errors } };

  const r = rankedState();
  const dupKey = v.matchId + "::" + v.playerId;
  if (Object.prototype.hasOwnProperty.call(r.processedMatches, dupKey)) {
    const prev = r.processedMatches[dupKey];
    const profile = r.profiles[v.playerId];
    return {
      status: 409,
      body: {
        ok: false,
        duplicate: true,
        error: "Resultado já processado para este matchId e playerId. Nenhum PTS foi alterado.",
        matchId: v.matchId,
        playerId: v.playerId,
        originalResult: prev,
        profile: profile ? serializeRankedProfile(profile) : null,
      },
    };
  }

  const existing = Object.prototype.hasOwnProperty.call(r.profiles, v.playerId) ? r.profiles[v.playerId] : null;
  const profile = existing || newProfile(v.playerId, v.name);
  if (v.name) profile.name = v.name;

  const now = Date.now();
  const ptsBefore = profile.pts;
  const tierBefore = getRankedTier(ptsBefore);
  const divBefore = getDivision(ptsBefore);
  const ignoredClientFields = ["rpDelta", "ptsDelta", "rp", "pts", "newPts", "rpEarned"].filter((f) => body[f] !== undefined);

  const breakdown = {
    placement: placementRp(v.placement),
    kills: killsRp(v.kills),
    damage: damageRp(v.damage),
    survival: survivalRp(v.survivalSeconds),
    mvp: v.mvp && !v.abandoned ? MVP_BONUS_RP : 0,
    entryCost: tierBefore.entryCost,
    abandonPenalty: 0,
    lossForgiveness: 0,
  };

  let abandonInfo = null;
  if (v.abandoned) {
    profile.abandon.events = activeAbandonEvents(profile, now);
    profile.abandon.events.push(now);
    const n = profile.abandon.events.length;
    const extra = RP_RULES.abandonExtraPenalty[Math.min(n, RP_RULES.abandonExtraPenalty.length) - 1];
    breakdown.abandonPenalty = -extra;
    const cdMin = RP_RULES.abandonCooldownMinutes[Math.min(n, RP_RULES.abandonCooldownMinutes.length) - 1];
    abandonInfo = {
      offenseNumber: n,
      extraPenalty: extra,
      queueCooldownMinutes: cdMin,
      queueCooldownUntil: new Date(now + cdMin * 60_000).toISOString(),
      shieldBypassed: true,
    };
  }

  let raw =
    breakdown.placement + breakdown.kills + breakdown.damage + breakdown.survival + breakdown.mvp + breakdown.entryCost + breakdown.abandonPenalty;

  let forgiveness = null;
  if (!v.abandoned && v.teammateAbandoned && v.teamSize > 1 && raw < 0) {
    const forgiven = Math.ceil(-raw * RP_RULES.lossForgivenessRatio);
    breakdown.lossForgiveness = forgiven;
    forgiveness = { applied: true, forgivenPts: forgiven };
    raw += forgiven;
  }

  let ptsAfter = Math.max(0, ptsBefore + raw);
  let shield = { absorbed: false, chargesUsed: 0, absorbedPts: 0, chargesBefore: profile.shield.charges };

  // Escudo (apply_ranked_match de rank_system.gd): se o resultado ficar abaixo do piso da PATENTE
  // atual e a patente não for Bronze (índice > 0) e houver cargas, consome 1 e fixa no piso.
  // Regra do servidor: abandono ignora o escudo.
  if (profile.shield.charges === undefined) profile.shield.charges = SHIELD_INITIAL;
  profile.shield.charges = Math.max(0, Math.min(SHIELD_MAX, profile.shield.charges));
  delete profile.shield.matchesSinceRecharge;
  shield.chargesBefore = profile.shield.charges;
  const tierBeforeIdx = RANKED_TIERS.findIndex((t) => t.id === tierBefore.id);
  const tierFloor = tierBefore.minPts;
  if (!v.abandoned && ptsAfter < tierFloor && tierBeforeIdx > 0 && profile.shield.charges > 0) {
    shield.absorbed = true;
    shield.chargesUsed = 1;
    shield.absorbedPts = tierFloor - ptsAfter;
    ptsAfter = tierFloor;
    profile.shield.charges -= 1;
  }

  const divAfter = getDivision(ptsAfter);
  const tierAfterIdx = getRankedTierIndex(ptsAfter);
  // promoted := tier_after_idx > tier_before_idx ; ao subir de patente: demotion_shields = 1
  const promoted = tierAfterIdx > tierBeforeIdx;
  const demoted = tierAfterIdx < tierBeforeIdx;
  if (promoted) profile.shield.charges = SHIELD_ON_PROMOTION;
  shield.chargesAfter = profile.shield.charges;
  shield.maxCharges = SHIELD_MAX;
  shield.protectedFloorPts = tierFloor;

  const rpDelta = ptsAfter - ptsBefore;
  profile.pts = ptsAfter;
  profile.peakPts = Math.max(profile.peakPts || 0, ptsAfter);

  // Estatísticas da temporada
  const st = profile.stats;
  st.matches += 1;
  if (v.placement === 1 && !v.abandoned) st.wins += 1;
  if (v.placement <= 5) st.top5 += 1;
  if (v.placement <= 10) st.top10 += 1;
  st.kills += v.kills;
  if (v.placement !== 1 || v.abandoned) st.deaths += 1;
  st.damage += v.damage;
  st.survivalSeconds += v.survivalSeconds;
  if (v.mvp && !v.abandoned) st.mvps += 1;
  st.placementSum += v.placement;
  if (v.abandoned) st.abandonments += 1;
  if (forgiveness) st.forgivenLosses += 1;

  const processedAt = new Date(now).toISOString();
  const entry = {
    matchId: v.matchId,
    processedAt,
    placement: v.placement,
    totalPlayers: v.totalPlayers,
    teamSize: v.teamSize,
    kills: v.kills,
    damage: v.damage,
    survivalSeconds: v.survivalSeconds,
    mvp: v.mvp && !v.abandoned,
    abandoned: v.abandoned,
    teammateAbandoned: v.teammateAbandoned,
    ptsBefore,
    ptsAfter,
    rpDelta,
    rankBefore: divBefore.label,
    rankAfter: divAfter.label,
    breakdown,
    shieldAbsorbed: shield.absorbed,
    payloadHash: v.payloadHash,
  };
  profile.history.unshift(entry);
  if (profile.history.length > RP_RULES.historyLimit) profile.history.length = RP_RULES.historyLimit;
  profile.updatedAt = processedAt;

  r.profiles[v.playerId] = profile;
  r.processedMatches[dupKey] = {
    processedAt,
    ptsBefore,
    ptsAfter,
    rpDelta,
    payloadHash: v.payloadHash,
  };
  saveStore();

  return {
    status: 200,
    body: {
      ok: true,
      duplicate: false,
      season: RANKED_SEASON.name,
      matchId: v.matchId,
      playerId: v.playerId,
      authoritative: true,
      ignoredClientFields,
      ptsBefore,
      ptsAfter,
      rpDelta,
      rankBefore: describeRank(ptsBefore),
      rankAfter: describeRank(ptsAfter),
      promoted,
      demoted,
      payloadHash: v.payloadHash,
      breakdown,
      entryCostTier: tierBefore.name,
      demotionShield: shield,
      abandonment: abandonInfo,
      lossForgiveness: forgiveness,
      profile: serializeRankedProfile(profile),
    },
  };
}

export function getRankedLeaderboard(limitRaw) {
  let limit = Number.parseInt(limitRaw, 10);
  if (!Number.isFinite(limit) || limit <= 0) limit = 50;
  limit = Math.min(100, limit);
  const r = rankedState();
  const list = Object.values(r.profiles)
    .filter((p) => p.stats && p.stats.matches > 0)
    .sort(
      (a, b) =>
        b.pts - a.pts ||
        b.stats.wins - a.stats.wins ||
        b.stats.kills - a.stats.kills ||
        String(a.playerId).localeCompare(String(b.playerId))
    )
    .slice(0, limit)
    .map((p, i) => {
      const rank = describeRank(p.pts);
      return {
        position: i + 1,
        playerId: p.playerId,
        name: p.name,
        pts: p.pts,
        tier: rank.tier,
        division: rank.division,
        label: rank.label,
        badge: rank.badge,
        matches: p.stats.matches,
        wins: p.stats.wins,
        kills: p.stats.kills,
        mvps: p.stats.mvps,
      };
    });
  return {
    status: 200,
    body: {
      ok: true,
      season: RANKED_SEASON.name,
      limit,
      totalRankedPlayers: Object.values(r.profiles).filter((p) => p.stats && p.stats.matches > 0).length,
      tiers: RANKED_TIERS.map((t) => ({ id: t.id, name: t.name, minPts: t.minPts, maxPts: t.maxPts })),
      leaderboard: list,
    },
  };
}
