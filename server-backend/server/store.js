import fs from "node:fs";
import path from "node:path";
import crypto from "node:crypto";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const DATA_DIR = path.join(__dirname, "data");
const STORE_PATH = process.env.STORE_PATH || path.join(DATA_DIR, "store.json");
const ADMIN_KEY_PATH = process.env.ADMIN_KEY_PATH || path.join(DATA_DIR, "admin-key.txt");
// A Ranqueada (Temporada 05) é persistida neste mesmo store.json, na chave "ranked" (ver ranked.js).

export const RANK_TIERS = [
  { id: "bronze", name: "Bronze", minRp: 0, color: "#cd7f32" },
  { id: "prata", name: "Prata", minRp: 400, color: "#cbd5e1" },
  { id: "ouro", name: "Ouro", minRp: 900, color: "#fbbf24" },
  { id: "platina", name: "Platina", minRp: 1500, color: "#38bdf8" },
  { id: "diamante", name: "Diamante", minRp: 2200, color: "#818cf8" },
  { id: "mestre", name: "Mestre", minRp: 3000, color: "#f472b6" },
  { id: "neo_lendario", name: "Neo Lendário", minRp: 4000, color: "#22d3ee" },
];

export function sanitizeText(val, maxLen = 32, fallback = "") {
  const cleaned = String(val ?? "")
    .replace(/[\u0000-\u001F\u007F<>]/g, "")
    .trim()
    .slice(0, maxLen);
  return cleaned || fallback;
}

export function getTierForRp(rp) {
  let tier = RANK_TIERS[0];
  for (const t of RANK_TIERS) {
    if (rp >= t.minRp) tier = t;
  }
  return tier;
}

function defaultMaintenance() {
  return {
    active: false,
    title: "Jogo em Manutenção",
    message: "Estamos aplicando uma atualização no Neo Royale. Voltamos já!",
    estimatedReturn: "",
    updatedAt: null,
  };
}

function defaultData() {
  return {
    maintenance: defaultMaintenance(),
    players: {
      "seed-1": { id: "seed-1", name: "SalsichaProBR", skin: "samurai", rp: 4320, wins: 28, kills: 194, matches: 62 },
      "seed-2": { id: "seed-2", name: "NinjaNeon_SP", skin: "ninja", rp: 3480, wins: 19, kills: 141, matches: 51 },
      "seed-3": { id: "seed-3", name: "CapitaoNeo", skin: "pirata", rp: 2690, wins: 14, kills: 109, matches: 44 },
      "seed-4": { id: "seed-4", name: "AstroLina", skin: "astronauta", rp: 2150, wins: 11, kills: 88, matches: 39 },
      "seed-5": { id: "seed-5", name: "CiberKauan", skin: "ciberpunk", rp: 1680, wins: 8, kills: 72, matches: 33 },
      "seed-6": { id: "seed-6", name: "BalaDeGoma", skin: "recruta", rp: 1120, wins: 5, kills: 51, matches: 27 },
      "seed-7": { id: "seed-7", name: "Salsichao99", skin: "recruta", rp: 680, wins: 2, kills: 29, matches: 19 },
    },
    friendships: [],
    friendRequests: [],
    tournaments: [
      {
        id: "torneio-copa-neo-01",
        name: "Copa Ilha Neo — Temporada 1",
        status: "aberto",
        prizeRp: 600,
        maxPlayers: 16,
        creatorName: "Liga Neo Royale",
        createdAt: Date.now() - 3600_000,
        participants: [
          { id: "seed-1", name: "SalsichaProBR", skin: "samurai", points: 145, kills: 12, wins: 1 },
          { id: "seed-2", name: "NinjaNeon_SP", skin: "ninja", points: 118, kills: 9, wins: 0 },
          { id: "seed-3", name: "CapitaoNeo", skin: "pirata", points: 92, kills: 7, wins: 0 },
          { id: "seed-4", name: "AstroLina", skin: "astronauta", points: 74, kills: 5, wins: 0 },
        ],
      },
      {
        id: "torneio-salsicha-cup",
        name: "Campeonato Salsicha Relâmpago",
        status: "aberto",
        prizeRp: 350,
        maxPlayers: 12,
        creatorName: "Arena BR",
        createdAt: Date.now() - 1800_000,
        participants: [
          { id: "seed-5", name: "CiberKauan", skin: "ciberpunk", points: 80, kills: 6, wins: 1 },
          { id: "seed-6", name: "BalaDeGoma", skin: "recruta", points: 55, kills: 4, wins: 0 },
        ],
      },
    ],
  };
}

let state = null;
let cachedAdminKey = null;

export function getAdminKey() {
  if (process.env.NEO_ADMIN_KEY && process.env.NEO_ADMIN_KEY.trim()) {
    return process.env.NEO_ADMIN_KEY.trim();
  }
  if (cachedAdminKey) return cachedAdminKey;
  fs.mkdirSync(DATA_DIR, { recursive: true });
  if (fs.existsSync(ADMIN_KEY_PATH)) {
    const existing = fs.readFileSync(ADMIN_KEY_PATH, "utf8").trim();
    if (existing.length >= 12) {
      cachedAdminKey = existing;
      return cachedAdminKey;
    }
  }
  cachedAdminKey = "neo_adm_" + crypto.randomBytes(16).toString("hex");
  fs.writeFileSync(ADMIN_KEY_PATH, cachedAdminKey + "\n", { encoding: "utf8", mode: 0o600 });
  return cachedAdminKey;
}

export function verifyAdminKey(provided) {
  const expected = getAdminKey();
  if (!provided || typeof provided !== "string") return false;
  const a = Buffer.from(provided.trim());
  const b = Buffer.from(expected);
  if (a.length !== b.length) return false;
  return crypto.timingSafeEqual(a, b);
}

export function loadStore() {
  if (state) return state;
  fs.mkdirSync(DATA_DIR, { recursive: true });
  if (fs.existsSync(STORE_PATH)) {
    try {
      state = JSON.parse(fs.readFileSync(STORE_PATH, "utf8"));
      if (!state.players) state.players = defaultData().players;
      if (!Array.isArray(state.tournaments)) state.tournaments = defaultData().tournaments;
      if (!state.maintenance) state.maintenance = defaultMaintenance();
      if (!Array.isArray(state.friendships)) state.friendships = [];
      if (!Array.isArray(state.friendRequests)) state.friendRequests = [];
      return state;
    } catch {
      // fall through to seed
    }
  }
  state = defaultData();
  saveStore();
  return state;
}

export function saveStore() {
  if (!state) return;
  fs.mkdirSync(DATA_DIR, { recursive: true });
  fs.writeFileSync(STORE_PATH, JSON.stringify(state, null, 2), "utf8");
}

export function getMaintenance() {
  const s = loadStore();
  return { ...defaultMaintenance(), ...(s.maintenance || {}) };
}

export function setMaintenance({ active, title, message, estimatedReturn }) {
  const s = loadStore();
  const prev = getMaintenance();
  s.maintenance = {
    active: typeof active === "boolean" ? active : prev.active,
    title: title !== undefined ? sanitizeText(title, 60, "Jogo em Manutenção") : prev.title,
    message:
      message !== undefined
        ? sanitizeText(message, 260, "Estamos aplicando uma atualização no Neo Royale. Voltamos já!")
        : prev.message,
    estimatedReturn: estimatedReturn !== undefined ? sanitizeText(estimatedReturn, 80, "") : prev.estimatedReturn,
    updatedAt: new Date().toISOString(),
  };
  saveStore();
  return s.maintenance;
}

export function upsertPlayer({ id, name, skin }) {
  const s = loadStore();
  const safeId = sanitizeText(id, 64, "p-" + Math.random().toString(36).slice(2, 10));
  const safeName = sanitizeText(name, 18, "Jogador");
  const safeSkin = sanitizeText(skin, 24, "recruta");
  if (!s.players[safeId]) {
    s.players[safeId] = {
      id: safeId,
      name: safeName,
      skin: safeSkin,
      rp: 0,
      wins: 0,
      kills: 0,
      matches: 0,
    };
  } else {
    s.players[safeId].name = safeName;
    s.players[safeId].skin = safeSkin;
  }
  saveStore();
  return enrichPlayer(s.players[safeId]);
}

export function enrichPlayer(p) {
  const tier = getTierForRp(p.rp || 0);
  return { ...p, tier };
}

export function getLeaderboard(limit = 30) {
  const s = loadStore();
  return Object.values(s.players)
    .sort((a, b) => (b.rp - a.rp) || (b.wins - a.wins) || (b.kills - a.kills))
    .slice(0, limit)
    .map((p, idx) => ({ ...enrichPlayer(p), position: idx + 1 }));
}

export function recordMatchResult({ playerId, name, skin, placement, totalPlayers, kills, damage, mode, tournamentId }) {
  const s = loadStore();
  const p = upsertPlayer({ id: playerId, name, skin });
  const stored = s.players[p.id];

  const place = Math.max(1, Math.min(64, Number(placement) || 10));
  const total = Math.max(2, Math.min(64, Number(totalPlayers) || 16));
  const k = Math.max(0, Math.min(total, Number(kills) || 0));

  let rpDelta = 0;
  if (place === 1) rpDelta = 95;
  else if (place === 2) rpDelta = 65;
  else if (place === 3) rpDelta = 48;
  else if (place <= Math.ceil(total * 0.35)) rpDelta = 28;
  else if (place <= Math.ceil(total * 0.65)) rpDelta = 10;
  else rpDelta = mode === "ranked" ? -18 : 4;

  rpDelta += k * 14;
  if (mode === "tournament") rpDelta = Math.max(15, Math.round(rpDelta * 1.25));

  stored.rp = Math.max(0, (stored.rp || 0) + rpDelta);
  stored.kills = (stored.kills || 0) + k;
  stored.matches = (stored.matches || 0) + 1;
  if (place === 1) stored.wins = (stored.wins || 0) + 1;

  let tournamentUpdate = null;
  if (tournamentId) {
    const t = s.tournaments.find((item) => item.id === tournamentId);
    if (t) {
      let entry = t.participants.find((pt) => pt.id === stored.id);
      if (!entry) {
        entry = { id: stored.id, name: stored.name, skin: stored.skin, points: 0, kills: 0, wins: 0 };
        t.participants.push(entry);
      }
      const tourneyPts = Math.max(10, (total - place + 1) * 6 + k * 12 + (place === 1 ? 40 : 0));
      entry.name = stored.name;
      entry.skin = stored.skin;
      entry.points += tourneyPts;
      entry.kills += k;
      if (place === 1) entry.wins += 1;
      t.participants.sort((a, b) => b.points - a.points || b.kills - a.kills);
      tournamentUpdate = { tournamentId: t.id, pointsEarned: tourneyPts, standing: t.participants.findIndex((pt) => pt.id === stored.id) + 1 };
    }
  }

  saveStore();
  return {
    player: enrichPlayer(stored),
    rpDelta,
    damage: Math.max(0, Math.min(20000, Number(damage) || 0)),
    tournamentUpdate,
  };
}

export function listTournaments() {
  const s = loadStore();
  return s.tournaments.map((t) => ({
    ...t,
    participants: [...t.participants].sort((a, b) => b.points - a.points || b.kills - a.kills),
  }));
}

export function createTournament({ name, prizeRp, maxPlayers, creatorId, creatorName, creatorSkin }) {
  const s = loadStore();
  const id = "torneio-" + Math.random().toString(36).slice(2, 9);
  const t = {
    id,
    name: sanitizeText(name, 40, "Campeonato Neo"),
    status: "aberto",
    prizeRp: Math.min(2000, Math.max(100, Number(prizeRp) || 400)),
    maxPlayers: Math.min(32, Math.max(4, Number(maxPlayers) || 16)),
    creatorName: sanitizeText(creatorName, 18, "Organizador"),
    createdAt: Date.now(),
    participants: [],
  };
  if (creatorId) {
    t.participants.push({
      id: sanitizeText(creatorId, 64),
      name: t.creatorName,
      skin: sanitizeText(creatorSkin, 24, "recruta"),
      points: 0,
      kills: 0,
      wins: 0,
    });
  }
  s.tournaments.unshift(t);
  if (s.tournaments.length > 20) s.tournaments.length = 20;
  saveStore();
  return t;
}

export function registerInTournament(tournamentId, { playerId, name, skin }) {
  const s = loadStore();
  const t = s.tournaments.find((item) => item.id === tournamentId);
  if (!t) return { error: "Torneio não encontrado." };
  const safeId = sanitizeText(playerId, 64);
  const safeName = sanitizeText(name, 18, "Jogador");
  const safeSkin = sanitizeText(skin, 24, "recruta");
  const existing = t.participants.find((p) => p.id === safeId);
  if (existing) {
    existing.name = safeName || existing.name;
    existing.skin = safeSkin || existing.skin;
    saveStore();
    return { tournament: t, alreadyRegistered: true };
  }
  if (t.participants.length >= t.maxPlayers) {
    return { error: "Torneio lotado." };
  }
  t.participants.push({
    id: safeId,
    name: safeName,
    skin: safeSkin,
    points: 0,
    kills: 0,
    wins: 0,
  });
  saveStore();
  return { tournament: t, alreadyRegistered: false };
}

// ---------------------------------------------------------------------------
// Friends System (v0.11 — Friend Code NR-XXXX, Requests, Persistent Friends)
// ---------------------------------------------------------------------------
const FRIEND_CODE_CHARS = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";

function generateUniqueFriendCode(players) {
  const used = new Set(
    Object.values(players)
      .map((p) => p && p.friendCode)
      .filter(Boolean)
  );
  for (let attempt = 0; attempt < 200; attempt++) {
    let code = "NR-";
    for (let i = 0; i < 4; i++) {
      code += FRIEND_CODE_CHARS[Math.floor(Math.random() * FRIEND_CODE_CHARS.length)];
    }
    if (!used.has(code)) return code;
  }
  return "NR-" + crypto.randomBytes(2).toString("hex").toUpperCase();
}

export function ensurePlayerProfile({ id, name, skin, char_id, friendCode }) {
  const s = loadStore();
  const safeId = sanitizeText(id, 64, "p-" + Math.random().toString(36).slice(2, 10));
  const safeName = sanitizeText(name, 20, "Jogador");
  const safeChar = sanitizeText(char_id || skin, 32, "char_ayla");
  const safeSkin = sanitizeText(skin || safeChar, 32, safeChar);
  const safeCode = friendCode ? sanitizeText(friendCode, 16, "").toUpperCase() : "";
  if (!s.players[safeId]) {
    s.players[safeId] = {
      id: safeId,
      name: safeName,
      skin: safeSkin,
      char_id: safeChar,
      friendCode: safeCode || generateUniqueFriendCode(s.players),
      rp: 0,
      wins: 0,
      kills: 0,
      matches: 0,
    };
  } else {
    if (name) s.players[safeId].name = safeName;
    if (char_id) s.players[safeId].char_id = safeChar;
    if (skin) s.players[safeId].skin = safeSkin;
    else if (char_id && !s.players[safeId].skin) s.players[safeId].skin = safeChar;
    if (safeCode) {
      s.players[safeId].friendCode = safeCode;
    } else if (!s.players[safeId].friendCode) {
      s.players[safeId].friendCode = generateUniqueFriendCode(s.players);
    }
  }
  saveStore();
  return enrichPlayer(s.players[safeId]);
}

export function findPlayerByCodeOrName(query) {
  const s = loadStore();
  const raw = sanitizeText(query, 40, "");
  if (!raw) return null;
  const upper = raw.toUpperCase();
  const withPrefix = upper.startsWith("NR-") ? upper : "NR-" + upper;

  // 1. Exact friendCode match
  for (const p of Object.values(s.players)) {
    if (!p) continue;
    if (!p.friendCode) p.friendCode = generateUniqueFriendCode(s.players);
    if (p.friendCode.toUpperCase() === upper || p.friendCode.toUpperCase() === withPrefix) {
      return p;
    }
  }
  // 2. Exact id match
  if (s.players[raw]) return s.players[raw];
  // 3. Case-insensitive name match
  const lower = raw.toLowerCase();
  for (const p of Object.values(s.players)) {
    if (p && String(p.name || "").toLowerCase() === lower) return p;
  }
  return null;
}

function areFriendsInternal(s, idA, idB) {
  return s.friendships.some(
    (pair) => (pair[0] === idA && pair[1] === idB) || (pair[0] === idB && pair[1] === idA)
  );
}

export function sendFriendRequest(fromPlayerInput, targetQuery) {
  const s = loadStore();
  const fromProfile = ensurePlayerProfile(fromPlayerInput);
  const target = findPlayerByCodeOrName(targetQuery);
  if (!target) {
    return { ok: false, error: "Jogador não encontrado. Verifique o Código NR ou Nick." };
  }
  if (target.id === fromProfile.id) {
    return { ok: false, error: "Você não pode adicionar a si mesmo." };
  }
  if (areFriendsInternal(s, fromProfile.id, target.id)) {
    return { ok: false, error: "Vocês já são amigos!" };
  }

  // Check if target already sent us a request -> auto-accept!
  const reverseIdx = s.friendRequests.findIndex(
    (r) => r.fromId === target.id && r.toId === fromProfile.id
  );
  if (reverseIdx !== -1) {
    s.friendRequests.splice(reverseIdx, 1);
    s.friendships.push([fromProfile.id, target.id]);
    saveStore();
    return { ok: true, autoAccepted: true, targetId: target.id, targetName: target.name };
  }

  // Duplicate check
  const dup = s.friendRequests.find(
    (r) => r.fromId === fromProfile.id && r.toId === target.id
  );
  if (dup) {
    return { ok: false, error: "Pedido de amizade já enviado para " + target.name + "." };
  }

  const reqObj = {
    id: "fr-" + crypto.randomBytes(4).toString("hex"),
    fromId: fromProfile.id,
    fromName: fromProfile.name,
    fromCode: fromProfile.friendCode,
    fromChar: fromProfile.char_id || fromProfile.skin || "char_ayla",
    toId: target.id,
    toName: target.name,
    toCode: target.friendCode,
    createdAt: Date.now(),
  };
  s.friendRequests.push(reqObj);
  saveStore();
  return { ok: true, request: reqObj, targetId: target.id, targetName: target.name };
}

export function respondFriendRequest(playerId, requestId, accept) {
  const s = loadStore();
  const idx = s.friendRequests.findIndex((r) => r.id === requestId && r.toId === playerId);
  if (idx === -1) {
    return { ok: false, error: "Pedido de amizade não encontrado." };
  }
  const reqObj = s.friendRequests[idx];
  s.friendRequests.splice(idx, 1);
  if (accept && !areFriendsInternal(s, reqObj.fromId, reqObj.toId)) {
    s.friendships.push([reqObj.fromId, reqObj.toId]);
  }
  saveStore();
  return { ok: true, accepted: Boolean(accept), otherId: reqObj.fromId, request: reqObj };
}

export function removeFriend(playerId, friendId) {
  const s = loadStore();
  const before = s.friendships.length;
  s.friendships = s.friendships.filter(
    (pair) => !((pair[0] === playerId && pair[1] === friendId) || (pair[0] === friendId && pair[1] === playerId))
  );
  if (s.friendships.length !== before) saveStore();
  return { ok: true, removed: s.friendships.length !== before };
}

export function getFriendsState(playerInput, statusResolver = null) {
  const s = loadStore();
  const profile = ensurePlayerProfile(playerInput);
  const friendIds = new Set();
  for (const pair of s.friendships) {
    if (pair[0] === profile.id) friendIds.add(pair[1]);
    else if (pair[1] === profile.id) friendIds.add(pair[0]);
  }
  const friends = [];
  for (const fid of friendIds) {
    const fp = s.players[fid];
    if (!fp) continue;
    if (!fp.friendCode) fp.friendCode = generateUniqueFriendCode(s.players);
    const live = statusResolver ? statusResolver(fid) : { status: "offline" };
    const liveStatus = live.status || "offline";
    friends.push({
      id: fp.id,
      playerId: fp.id,
      name: fp.name,
      nick: fp.name,
      friendCode: fp.friendCode,
      char_id: fp.char_id || fp.skin || "char_ayla",
      character: fp.char_id || fp.skin || "char_ayla",
      skin: fp.skin || fp.char_id || "char_ayla",
      rp: fp.rp || 0,
      tier: getTierForRp(fp.rp || 0),
      status: liveStatus,
      online: liveStatus !== "offline",
      partyCode: live.partyCode || "",
    });
  }
  // Sort online friends first, then alphabetically
  const statusWeight = { online: 0, in_lobby: 1, in_match: 2, offline: 3 };
  friends.sort((a, b) => (statusWeight[a.status] ?? 3) - (statusWeight[b.status] ?? 3) || a.name.localeCompare(b.name));

  const incomingRequests = s.friendRequests.filter((r) => r.toId === profile.id);
  const outgoingRequests = s.friendRequests.filter((r) => r.fromId === profile.id);
  return { profile, friends, incomingRequests, outgoingRequests };
}
