import http from "node:http";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { WebSocketServer } from "ws";
import {
  loadStore,
  getAdminKey,
  verifyAdminKey,
  getMaintenance,
  setMaintenance,
  sanitizeText,
  upsertPlayer,
  getLeaderboard,
  recordMatchResult,
  listTournaments,
  createTournament,
  registerInTournament,
  RANK_TIERS,
  ensurePlayerProfile,
  findPlayerByCodeOrName,
  sendFriendRequest,
  respondFriendRequest,
  removeFriend,
  getFriendsState,
} from "./store.js";
import { getRankedProfile, applyRankedMatchResult, getRankedLeaderboard } from "./ranked.js";
import {
  loadAccounts,
  registerAccount,
  loginAccount,
  getSessionAccount,
  logoutSession,
  updateAccountProfile,
  getAccountByPlayerId,
} from "./accounts.js";
import { buildAtualizarResponse, getLatestRelease, compareSemver } from "./atualizar.js";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const ROOT_DIR = path.resolve(__dirname, "..");
const CLIENT_DIR = path.join(ROOT_DIR, "client");
const THREE_BUILD_DIR = path.join(ROOT_DIR, "node_modules", "three", "build");
const PORT = Number(process.env.PORT) || 3000;

loadStore();
loadAccounts();
getAdminKey(); // ensure admin-key.txt is initialized on boot if env var not set

const VALID_MAPS = ["ilha_verde", "arena_x1"];
const VALID_ROOM_ROLES = ["player", "spectator"];
const ONLINE_TTL_MS = 45_000;
const httpPresence = new Map(); // playerId -> { lastSeenAt }

function touchHttpPresence(playerId) {
  if (!playerId) return;
  httpPresence.set(String(playerId), { lastSeenAt: Date.now() });
}

function normalizeMap(raw) {
  if (raw === undefined || raw === null || raw === "") return { ok: true, map: "ilha_verde" };
  const clean = String(raw).trim().toLowerCase();
  if (!VALID_MAPS.includes(clean)) {
    return { ok: false, error: `Mapa inválido "${raw}". Mapas suportados: ${VALID_MAPS.join(", ")}.` };
  }
  return { ok: true, map: clean };
}

function normalizeRoomRole(raw) {
  if (raw === undefined || raw === null || raw === "") return { ok: true, role: "player" };
  const clean = String(raw).trim().toLowerCase();
  if (!VALID_ROOM_ROLES.includes(clean)) {
    return { ok: false, error: `Papel inválido "${raw}". Valores permitidos: ${VALID_ROOM_ROLES.join(", ")}.` };
  }
  return { ok: true, role: clean };
}

function getAppVersionInfo() {
  const defaultApkUrl = "https://github.com/mtsslvfrnnds-spec/neo-royale/releases/latest/download/NeoRoyale-TestBuild-v13.apk";
  const apkUrl = process.env.APK_DOWNLOAD_URL || defaultApkUrl;
  const changelogEnv = process.env.APP_CHANGELOG;
  const changelog = changelogEnv
    ? changelogEnv.split("|").map((item) => item.trim()).filter(Boolean)
    : [
        "Sistema de contas persistentes com login seguro, ID permanente NR-XXXX e auto-login por token.",
        "Amigos por ID com status online em tempo real e convite sincronizado para o Lobby Ranqueado Duo.",
        "Salas Personalizadas com seletor de mapa (Ilha Verde e Arena X1) e modo Espectador com câmera flutuante.",
        "Verificação de versão in-app via /api/version com link direto do APK no GitHub Releases.",
        "v0.13.0: rolagem por toque nas Configurações, botões da partida na Ilha Verde corrigidos e otimizações mobile.",
      ];
  return {
    ok: true,
    appName: "Neo Royale",
    version: process.env.APP_VERSION || "0.13.0",
    versionCode: Number(process.env.APP_VERSION_CODE) || 13,
    minSupportedVersion: process.env.MIN_SUPPORTED_VERSION || "0.10.0",
    forceUpdate: String(process.env.FORCE_UPDATE || "false").toLowerCase() === "true",
    releaseChannel: process.env.RELEASE_CHANNEL || "stable",
    changelog,
    downloadUrl: apkUrl,
    apkUrl,
    releasePageUrl: process.env.RELEASE_PAGE_URL || "https://github.com/mtsslvfrnnds-spec/neo-royale/releases/latest",
    updatedAt: process.env.APP_RELEASE_UPDATED_AT || "2026-12-29T15:00:00.000Z",
  };
}

const MIME_TYPES = {
  ".html": "text/html; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".js": "application/javascript; charset=utf-8",
  ".mjs": "application/javascript; charset=utf-8",
  ".json": "application/json; charset=utf-8",
  ".png": "image/png",
  ".jpg": "image/jpeg",
  ".svg": "image/svg+xml",
  ".ico": "image/x-icon",
};

const SECURITY_HEADERS = {
  "X-Content-Type-Options": "nosniff",
  "X-Frame-Options": "DENY",
  "Referrer-Policy": "no-referrer",
};

// Per-IP HTTP rate limiter (sliding 60s window)
const ipHits = new Map();
function checkHttpRateLimit(req, maxPerMin = 240) {
  const ip = (req.headers["x-forwarded-for"] || req.socket.remoteAddress || "unknown").toString().split(",")[0].trim();
  const now = Date.now();
  let rec = ipHits.get(ip);
  if (!rec || now - rec.start > 60_000) {
    rec = { start: now, count: 1 };
    ipHits.set(ip, rec);
    return true;
  }
  rec.count++;
  return rec.count <= maxPerMin;
}

// Weapon damage caps for server-side combat sanity checks
const MAX_WEAPON_DAMAGE = {
  pistola: 40,
  pistol: 40,
  smg: 32,
  rifle: 45,
  ar: 45,
  escopeta: 110,
  shotgun: 110,
  sniper: 145,
};

// In-memory custom rooms and live matches
const rooms = new Map();
const matches = new Map(); // matchId -> { id, roomId, mode, fillBots, seed, players: Map<playerId, state>, winnerDeclared, createdAt }
const duoParties = new Map(); // partyId -> { id, code, leaderId, mode, members: [], invites: Map<targetId, invite>, createdAt }

function makeDuoCode() {
  const chars = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
  for (let attempt = 0; attempt < 50; attempt++) {
    let out = "DUO-";
    for (let i = 0; i < 4; i++) out += chars[Math.floor(Math.random() * chars.length)];
    let clash = false;
    for (const p of duoParties.values()) {
      if (p.code === out) { clash = true; break; }
    }
    if (!clash) return out;
  }
  return "DUO-" + Math.floor(1000 + Math.random() * 9000);
}

function findWsByPlayerId(playerId) {
  for (const [ws, cInfo] of clients.entries()) {
    if (cInfo.playerId === playerId && ws.readyState === 1) return { ws, info: cInfo };
  }
  return null;
}

function getPlayerDuoParty(playerId) {
  for (const party of duoParties.values()) {
    if (party.members.some((m) => m.id === playerId)) return party;
  }
  return null;
}

function serializeDuoParty(party) {
  if (!party) return null;
  return {
    id: party.id,
    partyId: party.id,
    groupId: party.id,
    code: party.code,
    leaderId: party.leaderId,
    mode: party.mode || "Ranqueada Duo",
    maxMembers: 2,
    members: party.members.map((m) => {
      const charId = m.char_id || m.character || "char_ayla";
      const skinId = m.skin || charId;
      return {
        id: m.id,
        playerId: m.id,
        nickname: m.nickname,
        nick: m.nickname,
        char_id: charId,
        character: charId,
        skin: skinId,
        jetpack_skin: m.jetpack_skin || "jp_default",
        weapon_skin: m.weapon_skin || "wpn_default",
        ready: Boolean(m.ready),
        isLeader: m.id === party.leaderId,
      };
    }),
  };
}

function getPendingDuoInvites(playerId) {
  const out = [];
  for (const party of duoParties.values()) {
    const inv = party.invites && party.invites.get(playerId);
    if (inv) out.push(inv);
  }
  return out;
}

function serializeMatchState(m) {
  if (!m) return null;
  const players = [...m.players.values()];
  const spectators = m.spectators ? [...m.spectators.values()] : [];
  const aliveCount = players.filter((p) => p.alive).length;
  return {
    matchId: m.id,
    match_id: m.id,
    roomId: m.roomId || null,
    roomCode: m.roomCode || "",
    map: m.map || "ilha_verde",
    mode: m.mode || "Solo",
    fillBots: m.fillBots !== false,
    seed: m.seed,
    aliveCount,
    alive_count: aliveCount,
    winnerDeclared: Boolean(m.winnerDeclared),
    winner: m.winner || null,
    players,
    spectators,
    createdAt: m.createdAt,
  };
}

function broadcastDuoParty(party, payload) {
  if (!party) return;
  for (const member of party.members) {
    const found = findWsByPlayerId(member.id);
    if (found) sendJson(found.ws, payload);
  }
}

function leaveDuoParty(playerId) {
  const party = getPlayerDuoParty(playerId);
  if (!party) return;
  party.members = party.members.filter((m) => m.id !== playerId);
  if (party.members.length === 0) {
    duoParties.delete(party.id);
    return;
  }
  if (party.leaderId === playerId) {
    party.leaderId = party.members[0].id;
  }
  broadcastDuoParty(party, { type: "duo_party_updated", party: serializeDuoParty(party) });
}

function getPlayerLiveStatus(playerId) {
  const found = findWsByPlayerId(playerId);
  const party = getPlayerDuoParty(playerId);
  if (found) {
    if (found.info.matchId) return { status: "in_match", partyCode: party ? party.code : "" };
    if (found.info.roomId || party) return { status: "in_lobby", partyCode: party ? party.code : "" };
    return { status: "online", partyCode: "" };
  }
  const hp = httpPresence.get(playerId);
  if (hp && Date.now() - hp.lastSeenAt <= ONLINE_TTL_MS) {
    if (party) return { status: "in_lobby", partyCode: party.code };
    return { status: "online", partyCode: "" };
  }
  return { status: "offline", partyCode: "" };
}

function pushFriendsStateToPlayer(playerId) {
  const found = findWsByPlayerId(playerId);
  if (!found) return;
  const fState = getFriendsState(
    { id: found.info.playerId, name: found.info.name, char_id: found.info.char_id },
    getPlayerLiveStatus
  );
  const party = getPlayerDuoParty(playerId);
  sendJson(found.ws, {
    type: "friends_state",
    ...fState,
    party: serializeDuoParty(party),
  });
}

// Periodic cleanup of stale matches (>2h) and empty parties
setInterval(() => {
  const cutoff = Date.now() - 2 * 60 * 60 * 1000;
  for (const [mid, m] of matches.entries()) {
    if (m.createdAt < cutoff && m.players.size === 0) matches.delete(mid);
  }
  for (const [pid, p] of duoParties.entries()) {
    if (p.members.length === 0 || p.createdAt < cutoff * 2) duoParties.delete(pid);
  }
}, 5 * 60 * 1000).unref();
const clients = new Map(); // ws -> player metadata + rate/sanity state

function normalizeRoomCode(raw) {
  return String(raw || "")
    .trim()
    .toUpperCase()
    .replace(/[^A-Z0-9]/g, "");
}

function makeCode() {
  const chars = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
  let suffix = "";
  for (let i = 0; i < 4; i++) suffix += chars[Math.floor(Math.random() * chars.length)];
  return "NR" + suffix;
}

function serializeRoom(r) {
  const spectators = Array.isArray(r.spectators) ? r.spectators : [];
  const hostPlayer =
    r.players.find((p) => p.id === r.hostId) ||
    spectators.find((sp) => sp.id === r.hostId) ||
    r.players[0] ||
    spectators[0];
  return {
    id: r.id,
    code: r.code,
    name: r.name,
    mode: r.mode || "Solo",
    map: r.map || "ilha_verde",
    max_players: r.maxPlayers,
    maxPlayers: r.maxPlayers,
    is_public: !r.isPrivate,
    isPrivate: r.isPrivate,
    fill_bots: r.fillBots !== false,
    status: r.status,
    match_id: r.matchId || null,
    matchId: r.matchId || null,
    host_id: r.hostId,
    hostId: r.hostId,
    host_name: hostPlayer ? hostPlayer.nickname : "Host",
    player_count: r.players.length,
    spectator_count: spectators.length,
    spectatorCount: spectators.length,
    createdAt: r.createdAt,
    players: r.players.map((p) => ({
      id: p.id,
      playerId: p.id,
      nickname: p.nickname,
      name: p.nickname,
      char_id: p.char_id,
      character: p.char_id,
      skin: p.skin || p.char_id,
      jetpack_skin: p.jetpack_skin,
      weapon_skin: p.weapon_skin,
      role: "player",
      ready: Boolean(p.ready),
      is_host: p.id === r.hostId,
    })),
    spectators: spectators.map((sp) => ({
      id: sp.id,
      playerId: sp.id,
      nickname: sp.nickname,
      name: sp.nickname,
      role: "spectator",
      is_host: sp.id === r.hostId,
      joinedAt: sp.joinedAt || r.createdAt,
    })),
  };
}

function publicRoomsList() {
  const list = [];
  for (const r of rooms.values()) {
    if (!r.isPrivate && r.status === "waiting") {
      list.push(serializeRoom(r));
    }
  }
  return list.sort((a, b) => b.createdAt - a.createdAt);
}

function createRoomRecord({
  name,
  mode,
  map,
  role,
  maxPlayers,
  max_players,
  isPrivate,
  is_public,
  fill_bots,
  fillBots,
  hostId,
  hostName,
  hostCharId,
  hostSkin,
  hostJetpackSkin,
  hostWeaponSkin,
}) {
  const id = "sala-" + Math.random().toString(36).slice(2, 9);
  let code = makeCode();
  while ([...rooms.values()].some((r) => r.code === code)) code = makeCode();

  const validModes = ["Solo", "Duo", "Squad", "X1"];
  const cleanMode = validModes.includes(mode) ? mode : "Solo";
  const mapCheck = normalizeMap(map);
  const cleanMap = mapCheck.ok ? mapCheck.map : "ilha_verde";
  const roleCheck = normalizeRoomRole(role);
  const cleanRole = roleCheck.ok ? roleCheck.role : "player";
  const cap = Math.min(16, Math.max(2, Number(max_players ?? maxPlayers) || (cleanMap === "arena_x1" ? 2 : 8)));
  const priv = typeof is_public === "boolean" ? !is_public : Boolean(isPrivate);
  const bots = fill_bots !== undefined ? Boolean(fill_bots) : fillBots !== undefined ? Boolean(fillBots) : true;
  const hId = sanitizeText(hostId, 64, "host-" + Math.random().toString(36).slice(2, 8));
  const hNick = sanitizeText(hostName, 20, "Host");
  const hChar = sanitizeText(hostCharId || hostSkin, 32, "char_ayla");
  const hSkin = sanitizeText(hostSkin || hChar, 32, hChar);
  const hJp = sanitizeText(hostJetpackSkin, 32, "jp_default");
  const hWpn = sanitizeText(hostWeaponSkin, 32, "wpn_default");
  const createdAt = Date.now();

  const room = {
    id,
    code,
    name: sanitizeText(name, 32, "Sala de " + hNick),
    mode: cleanMode,
    map: cleanMap,
    maxPlayers: cap,
    isPrivate: priv,
    fillBots: bots,
    status: "waiting",
    matchId: null,
    hostId: hId,
    createdAt,
    players:
      cleanRole === "spectator"
        ? []
        : [
            {
              id: hId,
              nickname: hNick,
              char_id: hChar,
              skin: hSkin,
              jetpack_skin: hJp,
              weapon_skin: hWpn,
              role: "player",
              ready: true,
            },
          ],
    spectators:
      cleanRole === "spectator"
        ? [
            {
              id: hId,
              nickname: hNick,
              role: "spectator",
              joinedAt: createdAt,
            },
          ]
        : [],
  };
  rooms.set(id, room);
  return room;
}

function findRoomByCodeOrId(codeOrId) {
  if (!codeOrId) return null;
  const key = sanitizeText(codeOrId, 32);
  if (rooms.has(key)) return rooms.get(key);
  const norm = normalizeRoomCode(key);
  if (!norm) return null;
  for (const r of rooms.values()) {
    if (normalizeRoomCode(r.code) === norm) return r;
  }
  return null;
}

function sendJson(ws, payload) {
  if (ws && ws.readyState === 1) {
    ws.send(JSON.stringify(payload));
  }
}

function broadcastAll(payload) {
  const str = JSON.stringify(payload);
  for (const ws of clients.keys()) {
    if (ws.readyState === 1) ws.send(str);
  }
}

function broadcastRoom(roomId, payload, excludeWs = null) {
  const str = JSON.stringify(payload);
  for (const [ws, info] of clients.entries()) {
    if (info.roomId === roomId && ws !== excludeWs && ws.readyState === 1) ws.send(str);
  }
}

function broadcastMatch(matchId, payload, excludeWs = null) {
  const str = JSON.stringify(payload);
  for (const [ws, info] of clients.entries()) {
    if (info.matchId === matchId && ws !== excludeWs && ws.readyState === 1) ws.send(str);
  }
}

function removeParticipantFromRoom(room, playerId) {
  if (!room) return;
  room.players = room.players.filter((p) => p.id !== playerId);
  room.spectators = (room.spectators || []).filter((sp) => sp.id !== playerId);
  if (room.players.length === 0 && room.spectators.length === 0) {
    rooms.delete(room.id);
    return;
  }
  if (room.hostId === playerId) {
    if (room.players.length > 0) {
      room.hostId = room.players[0].id;
      room.players[0].ready = true;
    } else if (room.spectators.length > 0) {
      room.hostId = room.spectators[0].id;
    }
  }
  const serialized = serializeRoom(room);
  broadcastRoom(room.id, { type: "room_state", room: serialized });
  broadcastRoom(room.id, { type: "room_update", room: serialized });
}

function leaveCurrentRoom(ws) {
  const info = clients.get(ws);
  if (!info || !info.roomId) return;
  const room = rooms.get(info.roomId);
  info.roomId = null;
  info.roomRole = "player";
  if (!room) return;
  removeParticipantFromRoom(room, info.playerId);
  const pubList = publicRoomsList();
  broadcastAll({ type: "rooms_list", rooms: pubList });
  broadcastAll({ type: "room_list", rooms: pubList });
}

function leaveCurrentMatch(ws) {
  const info = clients.get(ws);
  if (!info || !info.matchId) return;
  const matchId = info.matchId;
  const wasSpectator = info.matchRole === "spectator";
  info.matchId = null;
  info.matchRole = "player";
  const m = matches.get(matchId);
  if (m) {
    if (wasSpectator || (m.spectators && m.spectators.has(info.playerId) && !m.players.has(info.playerId))) {
      if (m.spectators) m.spectators.delete(info.playerId);
      broadcastMatch(
        matchId,
        { type: "spectator_left", player_id: info.playerId, playerId: info.playerId, role: "spectator" },
        ws
      );
    } else {
      const p = m.players.get(info.playerId);
      if (p) p.alive = false;
      m.players.delete(info.playerId);
      broadcastMatch(matchId, { type: "remote_player_left", player_id: info.playerId, playerId: info.playerId }, ws);
      broadcastMatch(matchId, { type: "player_left", playerId: info.playerId, player_id: info.playerId }, ws);
    }
    const specCount = m.spectators ? m.spectators.size : 0;
    if (m.players.size === 0 && specCount === 0) {
      matches.delete(matchId);
      if (m.roomId && rooms.has(m.roomId)) {
        const room = rooms.get(m.roomId);
        if (room.players.length === 0 && (!room.spectators || room.spectators.length === 0)) {
          rooms.delete(m.roomId);
        }
      }
    }
  }
}

function readBody(req) {
  return new Promise((resolve, reject) => {
    let raw = "";
    req.on("data", (chunk) => {
      raw += chunk;
      if (raw.length > 128 * 1024) {
        req.destroy();
        reject(new Error("Payload muito grande"));
      }
    });
    req.on("end", () => {
      if (!raw) return resolve({});
      try {
        resolve(JSON.parse(raw));
      } catch {
        resolve({});
      }
    });
    req.on("error", reject);
  });
}

function writeJson(res, status, data) {
  res.writeHead(status, {
    ...SECURITY_HEADERS,
    "Content-Type": "application/json; charset=utf-8",
    "Access-Control-Allow-Origin": "*",
    "Access-Control-Allow-Methods": "GET,POST,OPTIONS",
    "Access-Control-Allow-Headers": "Content-Type, x-admin-key",
    "Cache-Control": "no-store",
  });
  res.end(JSON.stringify(data));
}

function serveStaticFile(res, filePath) {
  fs.readFile(filePath, (err, content) => {
    if (err) {
      res.writeHead(404, { ...SECURITY_HEADERS, "Content-Type": "text/plain; charset=utf-8" });
      res.end("404 Not Found");
      return;
    }
    const ext = path.extname(filePath).toLowerCase();
    res.writeHead(200, {
      ...SECURITY_HEADERS,
      "Content-Type": MIME_TYPES[ext] || "application/octet-stream",
      "Cache-Control": ext === ".html" ? "no-cache" : "public, max-age=3600",
    });
    res.end(content);
  });
}

// ---- Fila de Pareamento Ranqueado (v12 — suporta 5+ jogadores simultâneos) ----
const MATCHMAKING_WINDOW_MS = Math.max(200, Number(process.env.MATCHMAKING_WINDOW_MS || 8000));
const MATCHMAKING_EARLY_START_COUNT = Math.max(2, Number(process.env.MATCHMAKING_EARLY_START_COUNT || 5));
const matchmakingQueues = new Map(); // mode -> { mode, entries: Map<pid, entry>, startedAt, timer }
const recentMatchedByPlayer = new Map(); // pid -> { payload, expiresAt }

function normalizeMatchmakingMode(raw) {
  const s = String(raw || "solo_ranked").toLowerCase();
  return s.includes("duo") ? "duo_ranked" : "solo_ranked";
}

function getOrCreateMmQueue(mode) {
  const m = normalizeMatchmakingMode(mode);
  let q = matchmakingQueues.get(m);
  if (!q) {
    q = { mode: m, entries: new Map(), startedAt: 0, timer: null };
    matchmakingQueues.set(m, q);
  }
  return q;
}

function broadcastMmQueueStatus(q) {
  const now = Date.now();
  const elapsedSec = q.startedAt > 0 ? Math.max(0, Math.floor((now - q.startedAt) / 1000)) : 0;
  const remainingSec = q.startedAt > 0 ? Math.max(0, Math.ceil((q.startedAt + MATCHMAKING_WINDOW_MS - now) / 1000)) : 0;
  const payload = {
    type: "matchmaking_status",
    mode: q.mode,
    count: q.entries.size,
    elapsedSec,
    remainingSec,
    inQueue: true,
  };
  for (const pid of q.entries.keys()) {
    const conn = findWsByPlayerId(pid);
    if (conn && conn.ws) sendJson(conn.ws, payload);
  }
}

function flushMatchmakingQueue(mode) {
  const q = matchmakingQueues.get(normalizeMatchmakingMode(mode));
  if (!q) return null;
  if (q.timer) {
    clearTimeout(q.timer);
    q.timer = null;
  }
  const entries = [...q.entries.values()];
  q.entries.clear();
  q.startedAt = 0;
  if (entries.length === 0) return null;

  const now = Date.now();
  const matchSeed = Math.floor(Math.random() * 900000) + 100000;
  const roomCode = "RK" + Math.random().toString(36).slice(2, 6).toUpperCase();
  const matchId = "ranked-" + roomCode + "-" + now.toString(36);
  const modeLabel = q.mode === "duo_ranked" ? "Ranqueada Duo" : "Solo Ranqueada";

  const matchObj = {
    id: matchId,
    roomId: "mm-" + roomCode,
    roomCode,
    map: "ilha_verde",
    mode: modeLabel,
    fillBots: true,
    seed: matchSeed,
    players: new Map(),
    spectators: new Map(),
    winnerDeclared: false,
    winner: null,
    createdAt: now,
  };

  const playerEntries = [];
  entries.forEach((ent, idx) => {
    const pState = {
      player_id: ent.playerId,
      playerId: ent.playerId,
      nickname: ent.nickname,
      char_id: ent.char_id,
      jetpack_skin: ent.jetpack_skin,
      weapon_skin: ent.weapon_skin,
      team_id: ent.team_id || "",
      role: "player",
      spawn_index: idx,
      pos: [0, 35, 0],
      yaw: 0,
      anim: "Idle",
      weapon_id: "ar",
      holstered: false,
      hp: 100,
      shield: 50,
      is_flying: false,
      alive: true,
      kills: 0,
      lastPvpHitAt: 0,
    };
    matchObj.players.set(ent.playerId, pState);
    playerEntries.push(pState);
  });
  matches.set(matchId, matchObj);

  const matchPayload = {
    match_id: matchId,
    matchId,
    room_id: matchObj.roomId,
    room_code: roomCode,
    roomCode,
    map: "ilha_verde",
    mode: modeLabel,
    match_seed: matchSeed,
    seed: matchSeed,
    fill_bots: true,
    role: "player",
    spectator: false,
    players: playerEntries,
    human_count: playerEntries.length,
  };

  const exp = now + 30000;
  for (const ent of entries) {
    recentMatchedByPlayer.set(ent.playerId, { payload: matchPayload, expiresAt: exp });
    const conn = findWsByPlayerId(ent.playerId);
    if (conn && conn.ws) {
      if (conn.info) {
        conn.info.matchId = matchId;
        conn.info.role = "player";
      }
      sendJson(conn.ws, { type: "matchmaking_found", ...matchPayload });
      sendJson(conn.ws, { type: "match_start", ...matchPayload });
    }
  }
  return matchPayload;
}

function cancelMatchmakingQueue(playerId) {
  if (!playerId) return { ok: true, cancelled: false };
  let removed = false;
  for (const q of matchmakingQueues.values()) {
    if (q.entries.delete(playerId)) {
      removed = true;
      if (q.entries.size === 0) {
        if (q.timer) {
          clearTimeout(q.timer);
          q.timer = null;
        }
        q.startedAt = 0;
      } else {
        broadcastMmQueueStatus(q);
      }
    }
  }
  return { ok: true, cancelled: removed };
}

function joinMatchmakingQueue(entry) {
  const mode = normalizeMatchmakingMode(entry.mode);
  cancelMatchmakingQueue(entry.playerId);
  recentMatchedByPlayer.delete(entry.playerId);

  const q = getOrCreateMmQueue(mode);
  if (q.entries.size === 0) {
    q.startedAt = Date.now();
  }
  q.entries.set(entry.playerId, {
    playerId: entry.playerId,
    nickname: sanitizeText(entry.nickname || entry.name || "Jogador", 20, "Jogador"),
    char_id: sanitizeText(entry.char_id || "char_ayla", 32, "char_ayla"),
    jetpack_skin: sanitizeText(entry.jetpack_skin || "jp_default", 32, "jp_default"),
    weapon_skin: sanitizeText(entry.weapon_skin || "w_default", 32, "w_default"),
    team_id: sanitizeText(entry.team_id || "", 48, ""),
    joinedAt: Date.now(),
  });

  if (q.entries.size >= MATCHMAKING_EARLY_START_COUNT) {
    const match = flushMatchmakingQueue(mode);
    return { ok: true, matched: true, mode, count: match ? match.human_count : 1, match };
  }

  if (!q.timer) {
    q.timer = setTimeout(() => {
      flushMatchmakingQueue(mode);
    }, MATCHMAKING_WINDOW_MS);
  }
  broadcastMmQueueStatus(q);
  const now = Date.now();
  return {
    ok: true,
    matched: false,
    inQueue: true,
    mode,
    count: q.entries.size,
    elapsedSec: Math.max(0, Math.floor((now - q.startedAt) / 1000)),
    remainingSec: Math.max(0, Math.ceil((q.startedAt + MATCHMAKING_WINDOW_MS - now) / 1000)),
  };
}

function getMatchmakingStatus(playerId, modeHint) {
  const now = Date.now();
  if (playerId) {
    const rec = recentMatchedByPlayer.get(playerId);
    if (rec && rec.expiresAt > now) {
      return { ok: true, inQueue: false, matched: true, match: rec.payload };
    }
    if (rec) recentMatchedByPlayer.delete(playerId);
    for (const q of matchmakingQueues.values()) {
      if (q.entries.has(playerId)) {
        return {
          ok: true,
          inQueue: true,
          matched: false,
          mode: q.mode,
          count: q.entries.size,
          elapsedSec: Math.max(0, Math.floor((now - q.startedAt) / 1000)),
          remainingSec: Math.max(0, Math.ceil((q.startedAt + MATCHMAKING_WINDOW_MS - now) / 1000)),
        };
      }
    }
  }
  const q = matchmakingQueues.get(normalizeMatchmakingMode(modeHint || "solo_ranked"));
  return {
    ok: true,
    inQueue: false,
    matched: false,
    mode: normalizeMatchmakingMode(modeHint || "solo_ranked"),
    count: q ? q.entries.size : 0,
    elapsedSec: 0,
    remainingSec: 0,
  };
}

const server = http.createServer(async (req, res) => {
  const urlObj = new URL(req.url || "/", "http://localhost");
  const pathname = urlObj.pathname;

  if (req.method === "OPTIONS") {
    res.writeHead(204, {
      ...SECURITY_HEADERS,
      "Access-Control-Allow-Origin": "*",
      "Access-Control-Allow-Methods": "GET,POST,PATCH,OPTIONS",
      "Access-Control-Allow-Headers": "Content-Type, Authorization, x-admin-key",
    });
    res.end();
    return;
  }

  // REST API
  if (pathname.startsWith("/api/")) {
    if (!checkHttpRateLimit(req, 240)) {
      return writeJson(res, 429, { error: "Muitas requisições. Tente novamente em instantes." });
    }

    try {
      const maint = getMaintenance();

      const extractBearerToken = (bodyObj = null) => {
        const authHdr = typeof req.headers.authorization === "string" ? req.headers.authorization.trim() : "";
        if (authHdr.toLowerCase().startsWith("bearer ")) return authHdr.slice(7).trim();
        const qTok = urlObj.searchParams.get("token");
        if (qTok) return qTok.trim();
        if (bodyObj && typeof bodyObj.token === "string") return bodyObj.token.trim();
        return "";
      };

      const resolveHttpActor = (bodyObj = {}) => {
        const tok = extractBearerToken(bodyObj);
        const sess = tok ? getSessionAccount(tok) : null;
        if (sess && sess.account) {
          touchHttpPresence(sess.account.playerId);
          return {
            authenticated: true,
            playerId: sess.account.playerId,
            nick: sanitizeText(bodyObj.nick || bodyObj.nickname || bodyObj.name || sess.account.nick, 20, sess.account.nick),
            character: sanitizeText(bodyObj.character || bodyObj.char_id || sess.account.character, 32, sess.account.character),
            skin: sanitizeText(bodyObj.skin || sess.account.skin || sess.account.character, 32, sess.account.skin || sess.account.character),
            jetpack_skin: sanitizeText(bodyObj.jetpack_skin || sess.account.jetpack_skin, 32, sess.account.jetpack_skin),
            weapon_skin: sanitizeText(bodyObj.weapon_skin || sess.account.weapon_skin, 32, sess.account.weapon_skin),
          };
        }
        const pid = sanitizeText(
          bodyObj.playerId || bodyObj.player_id || urlObj.searchParams.get("playerId") || "",
          64,
          ""
        );
        if (pid) touchHttpPresence(pid);
        const acc = pid ? getAccountByPlayerId(pid) : null;
        const charId = sanitizeText(
          bodyObj.character || bodyObj.char_id || urlObj.searchParams.get("char_id") || (acc && acc.character),
          32,
          "char_ayla"
        );
        return {
          authenticated: false,
          playerId: pid,
          nick: sanitizeText(
            bodyObj.nick || bodyObj.nickname || bodyObj.name || urlObj.searchParams.get("name") || (acc && acc.nick),
            20,
            "Jogador"
          ),
          character: charId,
          skin: sanitizeText(bodyObj.skin || (acc && acc.skin) || charId, 32, charId),
          jetpack_skin: sanitizeText(bodyObj.jetpack_skin || (acc && acc.jetpack_skin), 32, "jp_default"),
          weapon_skin: sanitizeText(bodyObj.weapon_skin || (acc && acc.weapon_skin), 32, "wpn_default"),
        };
      };

      // Disponível mesmo com Modo Manutenção ativo (para atualizador in-app)
      if (req.method === "GET" && (pathname === "/api/version" || pathname === "/api/atualizar")) {
        const currentVersion =
          urlObj.searchParams.get("currentVersion") ||
          urlObj.searchParams.get("current_version") ||
          urlObj.searchParams.get("version") ||
          "";
        let upd;
        try {
          upd = await buildAtualizarResponse(currentVersion);
        } catch (err) {
          upd = { ...getAppVersionInfo(), latestVersion: getAppVersionInfo().version, hasUpdate: false, currentVersion, source: "local_default" };
        }
        const local = getAppVersionInfo();
        return writeJson(res, 200, {
          ...local,
          ...upd,
          // /api/version legado: mantém minSupportedVersion/forceUpdate/releaseChannel locais
          minSupportedVersion: local.minSupportedVersion,
          forceUpdate: local.forceUpdate || Boolean(currentVersion && compareSemver(currentVersion, local.minSupportedVersion) < 0),
          releaseChannel: local.releaseChannel,
          maintenance: maint,
        });
      }

      if (req.method === "GET" && pathname === "/api/status") {
        return writeJson(res, 200, {
          ok: true,
          version: "0.11.0",
          maintenance: maint,
        });
      }

      if (req.method === "GET" && pathname === "/api/health") {
        return writeJson(res, 200, {
          ok: true,
          name: "Neo Royale Online Server",
          version: "0.11.0",
          maintenance: maint,
          onlinePlayers: clients.size,
          activeRooms: rooms.size,
          activeMatches: matches.size,
          activeTournaments: listTournaments().length,
          uptimeSec: Math.round(process.uptime()),
        });
      }

      // ---- Sistema de Contas Persistentes (accounts.json) ----
      if (req.method === "POST" && pathname === "/api/auth/register") {
        const body = await readBody(req);
        const out = registerAccount(body);
        if (!out.ok) return writeJson(res, out.status || 400, { ok: false, error: out.error });
        touchHttpPresence(out.account.playerId);
        return writeJson(res, out.status || 201, {
          ok: true,
          token: out.token,
          expiresAt: out.expiresAt,
          account: out.account,
        });
      }

      if (req.method === "POST" && pathname === "/api/auth/login") {
        const body = await readBody(req);
        const out = loginAccount(body);
        if (!out.ok) return writeJson(res, out.status || 401, { ok: false, error: out.error });
        touchHttpPresence(out.account.playerId);
        return writeJson(res, out.status || 200, {
          ok: true,
          token: out.token,
          expiresAt: out.expiresAt,
          account: out.account,
        });
      }

      if ((req.method === "GET" && pathname === "/api/auth/me") || (req.method === "POST" && pathname === "/api/auth/session")) {
        const body = req.method === "POST" ? await readBody(req) : {};
        const token = extractBearerToken(body);
        const sess = getSessionAccount(token);
        if (!sess) return writeJson(res, 401, { ok: false, error: "Sessão inválida ou expirada." });
        touchHttpPresence(sess.account.playerId);
        return writeJson(res, 200, {
          ok: true,
          expiresAt: sess.expiresAt,
          account: sess.account,
        });
      }

      if (req.method === "POST" && pathname === "/api/auth/logout") {
        const body = await readBody(req);
        const token = extractBearerToken(body);
        const out = logoutSession(token);
        if (!out.ok) return writeJson(res, out.status || 400, { ok: false, error: out.error });
        return writeJson(res, 200, { ok: true, loggedOut: true, revoked: out.revoked });
      }

      if ((req.method === "POST" || req.method === "PATCH") && pathname === "/api/auth/profile") {
        const body = await readBody(req);
        const token = extractBearerToken(body);
        const out = updateAccountProfile(token, body);
        if (!out.ok) return writeJson(res, out.status || 401, { ok: false, error: out.error });
        const acc = out.account;
        touchHttpPresence(acc.playerId);
        // Sincroniza membro caso esteja em um grupo Duo ativo
        const party = getPlayerDuoParty(acc.playerId);
        if (party) {
          const member = party.members.find((m) => m.id === acc.playerId);
          if (member) {
            member.nickname = acc.nick;
            member.char_id = acc.character;
            member.skin = acc.skin;
            member.jetpack_skin = acc.jetpack_skin;
            member.weapon_skin = acc.weapon_skin;
            broadcastDuoParty(party, { type: "duo_party_updated", party: serializeDuoParty(party) });
          }
        }
        return writeJson(res, 200, { ok: true, account: acc });
      }

      if (req.method === "POST" && pathname === "/api/admin/maintenance") {
        const keyHeader = req.headers["x-admin-key"];
        if (!verifyAdminKey(typeof keyHeader === "string" ? keyHeader : "")) {
          return writeJson(res, 401, { error: "Chave de administrador inválida ou ausente." });
        }
        const body = await readBody(req);
        const updated = setMaintenance({
          active: typeof body.active === "boolean" ? body.active : undefined,
          title: body.title,
          message: body.message,
          estimatedReturn: body.estimatedReturn,
        });
        broadcastAll({ type: "maintenance", maintenance: updated });
        return writeJson(res, 200, { ok: true, maintenance: updated });
      }

      if (req.method === "GET" && pathname === "/api/leaderboard") {
        return writeJson(res, 200, {
          tiers: RANK_TIERS,
          leaderboard: getLeaderboard(30),
        });
      }

      if (req.method === "POST" && pathname === "/api/profile") {
        const body = await readBody(req);
        const player = upsertPlayer(body);
        return writeJson(res, 200, { player });
      }

      if (req.method === "POST" && pathname === "/api/match/result") {
        const body = await readBody(req);
        const result = recordMatchResult(body);
        broadcastAll({ type: "leaderboard_update", leaderboard: getLeaderboard(30) });
        if (result.tournamentUpdate) {
          broadcastAll({ type: "tournaments_update", tournaments: listTournaments() });
        }
        return writeJson(res, 200, result);
      }

      if (req.method === "POST" && pathname === "/api/friends/heartbeat") {
        const body = await readBody(req);
        const actor = resolveHttpActor(body);
        if (!actor.playerId) return writeJson(res, 400, { ok: false, error: "playerId ou token obrigatório." });
        touchHttpPresence(actor.playerId);
        const live = getPlayerLiveStatus(actor.playerId);
        return writeJson(res, 200, { ok: true, playerId: actor.playerId, status: live.status, online: live.status !== "offline" });
      }

      if (req.method === "GET" && pathname === "/api/friends") {
        const actor = resolveHttpActor({});
        if (!actor.playerId) return writeJson(res, 400, { error: "playerId obrigatório." });
        const fState = getFriendsState(
          { id: actor.playerId, name: actor.nick, char_id: actor.character, skin: actor.skin },
          getPlayerLiveStatus
        );
        const party = getPlayerDuoParty(actor.playerId);
        return writeJson(res, 200, {
          ok: true,
          ...fState,
          party: serializeDuoParty(party),
          pendingDuoInvites: getPendingDuoInvites(actor.playerId),
        });
      }

      if (req.method === "POST" && pathname === "/api/friends/request") {
        const body = await readBody(req);
        const actor = resolveHttpActor(body);
        if (!actor.playerId) return writeJson(res, 400, { ok: false, error: "playerId ou token obrigatório." });
        const targetQuery = body.target || body.targetId || body.friendId || body.code;
        const result = sendFriendRequest(
          { id: actor.playerId, name: actor.nick, char_id: actor.character, skin: actor.skin },
          targetQuery
        );
        if (!result.ok) return writeJson(res, 400, result);
        if (result.targetId) {
          const targetConn = findWsByPlayerId(result.targetId);
          if (targetConn && result.request) {
            sendJson(targetConn.ws, { type: "friend_request_received", request: result.request });
          }
          pushFriendsStateToPlayer(result.targetId);
        }
        pushFriendsStateToPlayer(actor.playerId);
        return writeJson(res, 200, result);
      }

      if (req.method === "POST" && pathname === "/api/friends/respond") {
        const body = await readBody(req);
        const actor = resolveHttpActor(body);
        if (!actor.playerId) return writeJson(res, 400, { ok: false, error: "playerId ou token obrigatório." });
        const result = respondFriendRequest(actor.playerId, body.requestId || body.request_id, Boolean(body.accept));
        if (!result.ok) return writeJson(res, 400, result);
        pushFriendsStateToPlayer(actor.playerId);
        if (result.otherId) pushFriendsStateToPlayer(result.otherId);
        return writeJson(res, 200, result);
      }

      if (req.method === "POST" && pathname === "/api/friends/remove") {
        const body = await readBody(req);
        const actor = resolveHttpActor(body);
        if (!actor.playerId) return writeJson(res, 400, { ok: false, error: "playerId ou token obrigatório." });
        const result = removeFriend(actor.playerId, body.friendId || body.friend_id);
        pushFriendsStateToPlayer(actor.playerId);
        if (body.friendId || body.friend_id) pushFriendsStateToPlayer(body.friendId || body.friend_id);
        return writeJson(res, 200, result);
      }

      // ---- Lobby Ranqueado Duo (HTTP + sincronização WS) ----
      if (req.method === "GET" && pathname === "/api/duo/state") {
        const actor = resolveHttpActor({});
        if (!actor.playerId) return writeJson(res, 400, { ok: false, error: "playerId ou token obrigatório." });
        const party = getPlayerDuoParty(actor.playerId);
        return writeJson(res, 200, {
          ok: true,
          party: serializeDuoParty(party),
          pendingInvites: getPendingDuoInvites(actor.playerId),
        });
      }

      if (req.method === "POST" && pathname === "/api/duo/invite") {
        if (maint.active) return writeJson(res, 503, { ok: false, error: maint.title, maintenance: maint });
        const body = await readBody(req);
        const actor = resolveHttpActor(body);
        if (!actor.playerId) return writeJson(res, 400, { ok: false, error: "playerId ou token obrigatório." });
        const rawTarget = sanitizeText(body.targetId || body.target_id || body.friendId || body.target, 64, "");
        if (!rawTarget) return writeJson(res, 400, { ok: false, error: "targetId obrigatório." });
        const resolvedTarget = findPlayerByCodeOrName(rawTarget);
        const targetId = resolvedTarget ? resolvedTarget.id : rawTarget;
        if (targetId === actor.playerId) {
          return writeJson(res, 400, { ok: false, error: "Você não pode convidar a si mesmo." });
        }

        let party = getPlayerDuoParty(actor.playerId);
        if (!party) {
          const partyId = "duo-" + Math.random().toString(36).slice(2, 10);
          party = {
            id: partyId,
            code: makeDuoCode(),
            leaderId: actor.playerId,
            mode: "Ranqueada Duo",
            members: [
              {
                id: actor.playerId,
                nickname: actor.nick,
                char_id: actor.character,
                skin: actor.skin,
                jetpack_skin: actor.jetpack_skin,
                weapon_skin: actor.weapon_skin,
                ready: true,
              },
            ],
            invites: new Map(),
            createdAt: Date.now(),
          };
          duoParties.set(partyId, party);
        }
        if (party.members.length >= 2) {
          return writeJson(res, 400, { ok: false, error: "Seu Duo já está completo (2/2)." });
        }
        const invite = {
          partyId: party.id,
          partyCode: party.code,
          fromId: actor.playerId,
          fromName: actor.nick,
          fromChar: actor.character,
          fromSkin: actor.skin,
          toId: targetId,
          mode: "Ranqueada Duo",
          createdAt: Date.now(),
        };
        party.invites.set(targetId, invite);
        const targetConn = findWsByPlayerId(targetId);
        if (targetConn) {
          sendJson(targetConn.ws, { type: "duo_invite_received", invite });
        }
        broadcastDuoParty(party, { type: "duo_party_updated", party: serializeDuoParty(party) });
        return writeJson(res, 200, { ok: true, invite, party: serializeDuoParty(party) });
      }

      if (req.method === "POST" && pathname === "/api/duo/respond") {
        if (maint.active) return writeJson(res, 503, { ok: false, error: maint.title, maintenance: maint });
        const body = await readBody(req);
        const actor = resolveHttpActor(body);
        if (!actor.playerId) return writeJson(res, 400, { ok: false, error: "playerId ou token obrigatório." });
        const partyId = sanitizeText(body.partyId || body.party_id, 64, "");
        const accept = Boolean(body.accept);
        const party = duoParties.get(partyId);
        if (!party) return writeJson(res, 404, { ok: false, error: "Convite Duo expirou ou grupo não encontrado." });
        party.invites.delete(actor.playerId);
        if (!accept) {
          const leaderConn = findWsByPlayerId(party.leaderId);
          if (leaderConn) sendJson(leaderConn.ws, { type: "duo_invite_declined", byName: actor.nick });
          return writeJson(res, 200, { ok: true, accepted: false, party: null });
        }
        if (party.members.some((m) => m.id === actor.playerId)) {
          return writeJson(res, 200, { ok: true, accepted: true, party: serializeDuoParty(party) });
        }
        if (party.members.length >= 2) {
          return writeJson(res, 400, { ok: false, error: "Grupo Duo já está cheio (2/2)." });
        }
        leaveDuoParty(actor.playerId);
        party.members.push({
          id: actor.playerId,
          nickname: actor.nick,
          char_id: actor.character,
          skin: actor.skin,
          jetpack_skin: actor.jetpack_skin,
          weapon_skin: actor.weapon_skin,
          ready: body.ready !== undefined ? Boolean(body.ready) : false,
        });
        const serialized = serializeDuoParty(party);
        broadcastDuoParty(party, { type: "duo_party_updated", party: serialized });
        return writeJson(res, 200, { ok: true, accepted: true, party: serialized });
      }

      if (req.method === "POST" && (pathname === "/api/duo/ready" || pathname === "/api/duo/update")) {
        const body = await readBody(req);
        const actor = resolveHttpActor(body);
        if (!actor.playerId) return writeJson(res, 400, { ok: false, error: "playerId ou token obrigatório." });
        const party = getPlayerDuoParty(actor.playerId);
        if (!party) return writeJson(res, 404, { ok: false, error: "Jogador não está em um grupo Duo." });
        const member = party.members.find((m) => m.id === actor.playerId);
        if (!member) return writeJson(res, 404, { ok: false, error: "Membro não encontrado no grupo Duo." });
        if (typeof body.ready === "boolean") member.ready = body.ready;
        if (body.nick || body.nickname) member.nickname = sanitizeText(body.nick || body.nickname, 20, member.nickname);
        if (body.character || body.char_id) member.char_id = sanitizeText(body.character || body.char_id, 32, member.char_id);
        if (body.skin) member.skin = sanitizeText(body.skin, 32, member.skin);
        if (body.jetpack_skin) member.jetpack_skin = sanitizeText(body.jetpack_skin, 32, member.jetpack_skin);
        if (body.weapon_skin) member.weapon_skin = sanitizeText(body.weapon_skin, 32, member.weapon_skin);
        const serialized = serializeDuoParty(party);
        broadcastDuoParty(party, { type: "duo_party_updated", party: serialized });
        return writeJson(res, 200, { ok: true, party: serialized });
      }

      if (req.method === "POST" && pathname === "/api/duo/leave") {
        const body = await readBody(req);
        const actor = resolveHttpActor(body);
        if (!actor.playerId) return writeJson(res, 400, { ok: false, error: "playerId ou token obrigatório." });
        leaveDuoParty(actor.playerId);
        const conn = findWsByPlayerId(actor.playerId);
        if (conn) sendJson(conn.ws, { type: "duo_party_updated", party: null });
        return writeJson(res, 200, { ok: true, left: true, party: null });
      }

      if (req.method === "GET" && pathname === "/api/rooms") {
        return writeJson(res, 200, { ok: true, rooms: publicRoomsList() });
      }

      if (req.method === "POST" && pathname === "/api/rooms") {
        if (maint.active) return writeJson(res, 503, { error: maint.title, maintenance: maint });
        const body = await readBody(req);
        const mapCheck = normalizeMap(body.map);
        if (!mapCheck.ok) return writeJson(res, 400, { ok: false, error: mapCheck.error });
        const roleCheck = normalizeRoomRole(body.role);
        if (!roleCheck.ok) return writeJson(res, 400, { ok: false, error: roleCheck.error });
        const room = createRoomRecord({ ...body, map: mapCheck.map, role: roleCheck.role });
        const pubList = publicRoomsList();
        broadcastAll({ type: "rooms_list", rooms: pubList });
        broadcastAll({ type: "room_list", rooms: pubList });
        return writeJson(res, 201, { ok: true, room: serializeRoom(room) });
      }

      if (req.method === "POST" && pathname === "/api/rooms/join") {
        if (maint.active) return writeJson(res, 503, { error: maint.title, maintenance: maint });
        const body = await readBody(req);
        const room = findRoomByCodeOrId(body.code || body.roomId);
        if (!room) return writeJson(res, 404, { error: "Sala não encontrada. Confira o código." });
        const roleCheck = normalizeRoomRole(body.role);
        if (!roleCheck.ok) return writeJson(res, 400, { ok: false, error: roleCheck.error });
        const role = roleCheck.role;
        const actor = resolveHttpActor(body);
        const pid = sanitizeText(body.player_id || body.playerId || actor.playerId, 64, "p-" + Math.random().toString(36).slice(2, 8));
        const nick = sanitizeText(body.nickname || body.name || actor.nick, 20, "Jogador");

        if (role === "spectator") {
          room.players = room.players.filter((p) => p.id !== pid);
          if (!room.spectators) room.spectators = [];
          if (!room.spectators.some((sp) => sp.id === pid)) {
            room.spectators.push({ id: pid, nickname: nick, role: "spectator", joinedAt: Date.now() });
          }
          if (room.status === "in_match" && room.matchId && matches.has(room.matchId)) {
            const m = matches.get(room.matchId);
            if (!m.spectators) m.spectators = new Map();
            m.spectators.set(pid, { player_id: pid, playerId: pid, nickname: nick, role: "spectator", joinedAt: Date.now() });
          }
        } else {
          if (room.status !== "waiting") return writeJson(res, 400, { error: "Essa sala já iniciou a partida." });
          if (room.players.length >= room.maxPlayers && !room.players.some((p) => p.id === pid)) {
            return writeJson(res, 400, { error: "Sala lotada." });
          }
          if (room.spectators) room.spectators = room.spectators.filter((sp) => sp.id !== pid);
          if (!room.players.some((p) => p.id === pid)) {
            room.players.push({
              id: pid,
              nickname: nick,
              char_id: sanitizeText(body.char_id || body.character || body.skin || actor.character, 32, "char_ayla"),
              skin: sanitizeText(body.skin || body.char_id || actor.skin, 32, "char_ayla"),
              jetpack_skin: sanitizeText(body.jetpack_skin || actor.jetpack_skin, 32, "jp_default"),
              weapon_skin: sanitizeText(body.weapon_skin || actor.weapon_skin, 32, "wpn_default"),
              role: "player",
              ready: false,
            });
          }
        }
        const serialized = serializeRoom(room);
        broadcastRoom(room.id, { type: "room_state", room: serialized });
        broadcastRoom(room.id, { type: "room_update", room: serialized });
        const pubList = publicRoomsList();
        broadcastAll({ type: "rooms_list", rooms: pubList });
        broadcastAll({ type: "room_list", rooms: pubList });
        const matchState = room.matchId && matches.has(room.matchId) ? serializeMatchState(matches.get(room.matchId)) : null;
        return writeJson(res, 200, { ok: true, role, room: serialized, matchState });
      }

      if (req.method === "POST" && pathname === "/api/rooms/leave") {
        const body = await readBody(req);
        const room = findRoomByCodeOrId(body.code || body.roomId);
        if (!room) return writeJson(res, 404, { ok: false, error: "Sala não encontrada." });
        const actor = resolveHttpActor(body);
        const pid = sanitizeText(body.player_id || body.playerId || actor.playerId, 64, "");
        if (!pid) return writeJson(res, 400, { ok: false, error: "playerId obrigatório." });
        removeParticipantFromRoom(room, pid);
        const pubList = publicRoomsList();
        broadcastAll({ type: "rooms_list", rooms: pubList });
        broadcastAll({ type: "room_list", rooms: pubList });
        return writeJson(res, 200, { ok: true, left: true });
      }

      const roomDetailMatch = pathname.match(new RegExp("^/api/rooms/([^/]+)$"));
      if (req.method === "GET" && roomDetailMatch) {
        const room = findRoomByCodeOrId(decodeURIComponent(roomDetailMatch[1]));
        if (!room) return writeJson(res, 404, { ok: false, error: "Sala não encontrada." });
        const matchState = room.matchId && matches.has(room.matchId) ? serializeMatchState(matches.get(room.matchId)) : null;
        return writeJson(res, 200, { ok: true, room: serializeRoom(room), matchState });
      }

      const matchStateMatch = pathname.match(new RegExp("^/api/matches/([^/]+)/state$"));
      if (req.method === "GET" && matchStateMatch) {
        const m = matches.get(decodeURIComponent(matchStateMatch[1]));
        if (!m) return writeJson(res, 404, { ok: false, error: "Partida não encontrada." });
        return writeJson(res, 200, { ok: true, match: serializeMatchState(m) });
      }

      if (req.method === "GET" && pathname === "/api/tournaments") {
        return writeJson(res, 200, { tournaments: listTournaments() });
      }

      if (req.method === "POST" && pathname === "/api/tournaments") {
        if (maint.active) return writeJson(res, 503, { error: maint.title, maintenance: maint });
        const body = await readBody(req);
        const tournament = createTournament(body);
        broadcastAll({ type: "tournaments_update", tournaments: listTournaments() });
        return writeJson(res, 201, { tournament });
      }

      // ---- Ranqueada (Temporada 05) — cálculo de RP autoritativo no servidor ----
      const rankedProfileMatch = pathname.match(/^\/api\/ranked\/profile\/([^/]+)$/);
      if (req.method === "GET" && rankedProfileMatch) {
        let rankedPlayerId = rankedProfileMatch[1];
        try {
          rankedPlayerId = decodeURIComponent(rankedPlayerId);
        } catch {
          return writeJson(res, 400, { ok: false, error: "playerId inválido." });
        }
        const out = getRankedProfile(rankedPlayerId);
        return writeJson(res, out.status, { ...out.body, maintenance: maint });
      }

      if (req.method === "POST" && pathname === "/api/ranked/match-result") {
        if (maint.active) return writeJson(res, 503, { error: maint.title, maintenance: maint });
        const body = await readBody(req);
        const out = applyRankedMatchResult(body);
        return writeJson(res, out.status, out.body);
      }

      if (req.method === "GET" && pathname === "/api/ranked/leaderboard") {
        const out = getRankedLeaderboard(urlObj.searchParams.get("limit"));
        return writeJson(res, out.status, { ...out.body, maintenance: maint });
      }

      const regMatch = pathname.match(new RegExp("^/api/tournaments/([^/]+)/register$"));
      if (req.method === "POST" && regMatch) {
        if (maint.active) return writeJson(res, 503, { error: maint.title, maintenance: maint });
        const body = await readBody(req);
        const out = registerInTournament(decodeURIComponent(regMatch[1]), body);
        if (out.error) return writeJson(res, 400, out);
        broadcastAll({ type: "tournaments_update", tournaments: listTournaments() });
        return writeJson(res, 200, out);
      }

      // ---- Pareamento Ranqueado (v12) ----
      if (req.method === "POST" && pathname === "/api/matchmaking/join") {
        if (maint.active) return writeJson(res, 503, { error: maint.title, maintenance: maint });
        const body = await readBody(req);
        const _mmSess = getSessionAccount(extractBearerToken(body));
        const authAcc = _mmSess ? _mmSess.account : null;
        const pid = sanitizeText((authAcc && authAcc.playerId) || body.playerId || body.player_id || "", 64);
        if (!pid) return writeJson(res, 400, { ok: false, error: "playerId obrigatório." });
        const out = joinMatchmakingQueue({
          playerId: pid,
          nickname: (authAcc && authAcc.nick) || body.nickname || body.name || "Jogador",
          char_id: (authAcc && authAcc.char_id) || body.char_id || "char_ayla",
          jetpack_skin: (authAcc && authAcc.jetpack_skin) || body.jetpack_skin || "jp_default",
          weapon_skin: (authAcc && authAcc.weapon_skin) || body.weapon_skin || "w_default",
          team_id: body.team_id || "",
          mode: body.mode || "solo_ranked",
        });
        return writeJson(res, 200, out);
      }

      if (req.method === "POST" && pathname === "/api/matchmaking/cancel") {
        const body = await readBody(req);
        const _mmSess = getSessionAccount(extractBearerToken(body));
        const authAcc = _mmSess ? _mmSess.account : null;
        const pid = sanitizeText((authAcc && authAcc.playerId) || body.playerId || body.player_id || "", 64);
        return writeJson(res, 200, cancelMatchmakingQueue(pid));
      }

      if (req.method === "GET" && pathname === "/api/matchmaking/status") {
        const _mmSess = getSessionAccount(extractBearerToken({}));
        const authAcc = _mmSess ? _mmSess.account : null;
        const pid = sanitizeText((authAcc && authAcc.playerId) || urlObj.searchParams.get("playerId") || "", 64);
        const modeHint = urlObj.searchParams.get("mode") || "solo_ranked";
        return writeJson(res, 200, getMatchmakingStatus(pid, modeHint));
      }

      return writeJson(res, 404, { error: "Endpoint não encontrado" });
    } catch (err) {
      return writeJson(res, 500, { error: err.message || "Erro interno do servidor" });
    }
  }

  // Owner Admin Panel shortcut
  if (pathname === "/admin" || pathname === "/admin/") {
    return serveStaticFile(res, path.join(CLIENT_DIR, "admin.html"));
  }

  // Vendor Three.js static files
  if (pathname.startsWith("/vendor/three/")) {
    const rel = pathname.slice("/vendor/three/".length);
    const resolved = path.resolve(THREE_BUILD_DIR, rel);
    if (!resolved.startsWith(THREE_BUILD_DIR)) {
      res.writeHead(403, SECURITY_HEADERS);
      res.end("Forbidden");
      return;
    }
    return serveStaticFile(res, resolved);
  }

  // Static Client files
  const cleanPath = pathname === "/" ? "/index.html" : pathname;
  const resolved = path.resolve(CLIENT_DIR, "." + cleanPath);
  if (!resolved.startsWith(CLIENT_DIR)) {
    res.writeHead(403, SECURITY_HEADERS);
    res.end("Forbidden");
    return;
  }
  if (fs.existsSync(resolved) && fs.statSync(resolved).isFile()) {
    return serveStaticFile(res, resolved);
  }
  return serveStaticFile(res, path.join(CLIENT_DIR, "index.html"));
});

const wss = new WebSocketServer({ server, path: "/ws", maxPayload: 32 * 1024 });

wss.on("connection", (ws) => {
  clients.set(ws, {
    playerId: "p-" + Math.random().toString(36).slice(2, 10),
    name: "Jogador",
    char_id: "char_ayla",
    jetpack_skin: "jp_default",
    weapon_skin: "wpn_default",
    roomId: null,
    matchId: null,
    msgWindowStart: Date.now(),
    msgCount: 0,
    lastShootAt: 0,
  });

  broadcastAll({ type: "online_count", onlinePlayers: clients.size });

  ws.on("message", (raw) => {
    const info = clients.get(ws);
    if (!info) return;

    // Per-socket rate limit (max 90 msgs / second to allow 20Hz state + shooting + chat)
    const now = Date.now();
    if (now - info.msgWindowStart > 1000) {
      info.msgWindowStart = now;
      info.msgCount = 1;
    } else {
      info.msgCount++;
      if (info.msgCount > 90) return;
    }

    let msg;
    try {
      msg = JSON.parse(String(raw));
    } catch {
      return;
    }

    const maint = getMaintenance();

    switch (msg.type) {
      case "ping": {
        sendJson(ws, { type: "pong", ts: now });
        break;
      }

      case "hello":
      case "auth": {
        const pid = msg.player_id || msg.playerId;
        const nick = msg.nickname || msg.name;
        const cid = msg.char_id || msg.skin;
        if (pid) info.playerId = sanitizeText(pid, 64, info.playerId);
        if (nick) info.name = sanitizeText(nick, 20, "Jogador");
        if (cid) info.char_id = sanitizeText(cid, 32, "char_ayla");
        if (msg.jetpack_skin) info.jetpack_skin = sanitizeText(msg.jetpack_skin, 32, "jp_default");
        if (msg.weapon_skin) info.weapon_skin = sanitizeText(msg.weapon_skin, 32, "wpn_default");
        const profile = upsertPlayer({ id: info.playerId, name: info.name, skin: info.char_id });
        const regProfile = ensurePlayerProfile({ id: info.playerId, name: info.name, char_id: info.char_id });
        sendJson(ws, {
          type: "welcome",
          friendCode: regProfile.friendCode,
          friend_code: regProfile.friendCode,
          player_id: info.playerId,
          profile,
          maintenance: maint,
          onlinePlayers: clients.size,
          rooms: publicRoomsList(),
          tournaments: listTournaments(),
          leaderboard: getLeaderboard(30),
        });
        break;
      }

      case "list_rooms": {
        sendJson(ws, { type: "rooms_list", rooms: publicRoomsList() });
        break;
      }

      case "create_room":
      case "room_create": {
        if (maint.active) {
          sendJson(ws, { type: "maintenance", maintenance: maint });
          sendJson(ws, { type: "error", message: maint.title });
          break;
        }
        leaveCurrentRoom(ws);
        leaveCurrentMatch(ws);
    const closingInfo = clients.get(ws);
    if (closingInfo) leaveDuoParty(closingInfo.playerId);
        const mapCheck = normalizeMap(msg.map);
        if (!mapCheck.ok) {
          sendJson(ws, { type: "error", message: mapCheck.error });
          break;
        }
        const roleCheck = normalizeRoomRole(msg.role);
        if (!roleCheck.ok) {
          sendJson(ws, { type: "error", message: roleCheck.error });
          break;
        }
        const room = createRoomRecord({
          name: msg.name,
          mode: msg.mode,
          map: mapCheck.map,
          role: roleCheck.role,
          maxPlayers: msg.maxPlayers,
          max_players: msg.max_players,
          isPrivate: msg.isPrivate,
          is_public: msg.is_public,
          fill_bots: msg.fill_bots,
          fillBots: msg.fillBots,
          hostId: info.playerId,
          hostName: msg.nickname || msg.hostName || info.name,
          hostCharId: msg.char_id || msg.hostSkin || info.char_id,
          hostSkin: msg.skin || msg.char_id || info.char_id,
          hostJetpackSkin: msg.jetpack_skin || info.jetpack_skin,
          hostWeaponSkin: msg.weapon_skin || info.weapon_skin,
        });
        info.roomId = room.id;
        info.roomRole = roleCheck.role;
        const serialized = serializeRoom(room);
        sendJson(ws, { type: "room_state", room: serialized });
        sendJson(ws, { type: "room_joined", room: serialized });
        const pubList = publicRoomsList();
        broadcastAll({ type: "rooms_list", rooms: pubList });
        broadcastAll({ type: "room_list", rooms: pubList });
        break;
      }

      case "join_room":
      case "room_join": {
        if (maint.active) {
          sendJson(ws, { type: "maintenance", maintenance: maint });
          sendJson(ws, { type: "error", message: maint.title });
          break;
        }
        const room = findRoomByCodeOrId(msg.code || msg.room_id || msg.roomId);
        if (!room) {
          sendJson(ws, { type: "error", message: "Sala não encontrada. Confira o código." });
          break;
        }
        const roleCheck = normalizeRoomRole(msg.role);
        if (!roleCheck.ok) {
          sendJson(ws, { type: "error", message: roleCheck.error });
          break;
        }
        const joinRole = roleCheck.role;
        if (joinRole === "player") {
          if (room.status !== "waiting") {
            sendJson(ws, { type: "error", message: "Essa sala já está em partida." });
            break;
          }
          if (room.players.length >= room.maxPlayers && !room.players.some((p) => p.id === info.playerId)) {
            sendJson(ws, { type: "error", message: "Sala lotada." });
            break;
          }
        }
        leaveCurrentRoom(ws);
        leaveCurrentMatch(ws);
        const nickJoin = sanitizeText(msg.nickname || msg.name || info.name, 20, "Jogador");
        if (joinRole === "spectator") {
          room.players = room.players.filter((p) => p.id !== info.playerId);
          if (!room.spectators) room.spectators = [];
          if (!room.spectators.some((sp) => sp.id === info.playerId)) {
            room.spectators.push({ id: info.playerId, nickname: nickJoin, role: "spectator", joinedAt: now });
          }
          info.roomId = room.id;
          info.roomRole = "spectator";
          if (room.status === "in_match" && room.matchId && matches.has(room.matchId)) {
            const m = matches.get(room.matchId);
            if (!m.spectators) m.spectators = new Map();
            m.spectators.set(info.playerId, {
              player_id: info.playerId,
              playerId: info.playerId,
              nickname: nickJoin,
              role: "spectator",
              joinedAt: now,
            });
            info.matchId = m.id;
            info.matchRole = "spectator";
            sendJson(ws, {
              type: "match_players",
              match_id: m.id,
              matchId: m.id,
              map: m.map || room.map || "ilha_verde",
              role: "spectator",
              players: [...m.players.values()],
              spectators: [...m.spectators.values()],
              alive_count: [...m.players.values()].filter((p) => p.alive).length,
            });
          }
        } else {
          if (room.spectators) room.spectators = room.spectators.filter((sp) => sp.id !== info.playerId);
          if (!room.players.some((p) => p.id === info.playerId)) {
            room.players.push({
              id: info.playerId,
              nickname: nickJoin,
              char_id: sanitizeText(msg.char_id || msg.skin || info.char_id, 32, "char_ayla"),
              skin: sanitizeText(msg.skin || msg.char_id || info.char_id, 32, "char_ayla"),
              jetpack_skin: sanitizeText(msg.jetpack_skin || info.jetpack_skin, 32, "jp_default"),
              weapon_skin: sanitizeText(msg.weapon_skin || info.weapon_skin, 32, "wpn_default"),
              role: "player",
              ready: false,
            });
          }
          info.roomId = room.id;
          info.roomRole = "player";
        }
        const serialized = serializeRoom(room);
        sendJson(ws, { type: "room_joined", role: joinRole, room: serialized });
        broadcastRoom(room.id, { type: "room_state", room: serialized });
        broadcastRoom(room.id, { type: "room_update", room: serialized });
        const pubList = publicRoomsList();
        broadcastAll({ type: "rooms_list", rooms: pubList });
        broadcastAll({ type: "room_list", rooms: pubList });
        break;
      }

      case "set_ready": {
        if (!info.roomId) break;
        const room = rooms.get(info.roomId);
        if (!room || room.status !== "waiting") break;
        const p = room.players.find((pl) => pl.id === info.playerId);
        if (!p) break;
        p.ready = typeof msg.ready === "boolean" ? msg.ready : !p.ready;
        const serialized = serializeRoom(room);
        broadcastRoom(room.id, { type: "room_state", room: serialized });
        break;
      }

      case "room_chat": {
        if (!info.roomId) break;
        const room = rooms.get(info.roomId);
        if (!room) break;
        const text = sanitizeText(msg.text || msg.message, 140, "");
        if (!text) break;
        broadcastRoom(room.id, {
          type: "room_chat",
          room_id: room.id,
          sender_id: info.playerId,
          sender: info.name,
          text,
          ts: now,
        });
        break;
      }

      case "leave_room":
      case "room_leave": {
        leaveCurrentRoom(ws);
        sendJson(ws, { type: "room_left" });
        break;
      }

      case "start_match":
      case "room_start": {
        if (maint.active) {
          sendJson(ws, { type: "maintenance", maintenance: maint });
          sendJson(ws, { type: "error", message: maint.title });
          break;
        }
        const room = rooms.get(info.roomId || msg.roomId || msg.room_id);
        if (!room) {
          sendJson(ws, { type: "error", message: "Sala não encontrada." });
          break;
        }
        if (room.hostId !== info.playerId) {
          sendJson(ws, { type: "error", message: "Apenas o criador da sala pode iniciar." });
          break;
        }
        room.status = "in_match";
        const matchSeed = Math.floor(Math.random() * 900000) + 100000;
        const matchId = "match-" + room.code + "-" + Date.now().toString(36);
        room.matchId = matchId;
        const matchObj = {
          id: matchId,
          roomId: room.id,
          roomCode: room.code,
          map: room.map || "ilha_verde",
          mode: room.mode,
          fillBots: room.fillBots,
          seed: matchSeed,
          players: new Map(),
          spectators: new Map(),
          winnerDeclared: false,
          winner: null,
          createdAt: now,
        };
        const playerEntries = [];
        room.players.forEach((rp, idx) => {
          const pState = {
            player_id: rp.id,
            playerId: rp.id,
            nickname: rp.nickname,
            char_id: rp.char_id,
            jetpack_skin: rp.jetpack_skin,
            weapon_skin: rp.weapon_skin,
            role: "player",
            spawn_index: idx,
            pos: [0, 35, 0],
            yaw: 0,
            anim: "Idle",
            weapon_id: "ar",
            holstered: false,
            hp: 100,
            shield: 50,
            is_flying: false,
            alive: true,
            kills: 0,
            lastPvpHitAt: 0,
          };
          matchObj.players.set(rp.id, pState);
          playerEntries.push(pState);
        });
        const spectatorEntries = [];
        for (const sp of room.spectators || []) {
          const sEntry = {
            player_id: sp.id,
            playerId: sp.id,
            nickname: sp.nickname,
            role: "spectator",
            joinedAt: sp.joinedAt || now,
          };
          matchObj.spectators.set(sp.id, sEntry);
          spectatorEntries.push(sEntry);
        }
        matches.set(matchId, matchObj);

        // Bind all connected sockets in this room to the new matchId (preserving player/spectator role)
        for (const [, cInfo] of clients.entries()) {
          if (cInfo.roomId === room.id) {
            cInfo.matchId = matchId;
            cInfo.matchRole = matchObj.spectators.has(cInfo.playerId) && !matchObj.players.has(cInfo.playerId)
              ? "spectator"
              : "player";
          }
        }

        const startPayload = {
          type: "match_start",
          match_id: matchId,
          matchId,
          room_code: room.code,
          map: matchObj.map,
          mode: room.mode,
          fill_bots: room.fillBots,
          match_seed: matchSeed,
          seed: matchSeed,
          alive_count: playerEntries.length,
          players: playerEntries,
          spectators: spectatorEntries,
          room: serializeRoom(room),
        };
        broadcastRoom(room.id, startPayload);
        const pubList = publicRoomsList();
        broadcastAll({ type: "rooms_list", rooms: pubList });
        broadcastAll({ type: "room_list", rooms: pubList });
        break;
      }

      case "match_join": {
        if (maint.active) {
          sendJson(ws, { type: "maintenance", maintenance: maint });
          sendJson(ws, { type: "error", message: maint.title });
          break;
        }
        leaveCurrentMatch(ws);
        const matchId = sanitizeText(msg.match_id || msg.matchId, 64, "quick-global");
        info.matchId = matchId;
        const joinRoleCheck = normalizeRoomRole(msg.role);
        const joinRole = joinRoleCheck.ok ? joinRoleCheck.role : "player";
        if (!matches.has(matchId)) {
          const mapCheck = normalizeMap(msg.map);
          matches.set(matchId, {
            id: matchId,
            roomId: null,
            roomCode: "",
            map: mapCheck.ok ? mapCheck.map : "ilha_verde",
            mode: "Solo",
            fillBots: true,
            seed: 424242,
            players: new Map(),
            spectators: new Map(),
            winnerDeclared: false,
            winner: null,
            createdAt: now,
          });
        }
        const m = matches.get(matchId);
        if (!m.spectators) m.spectators = new Map();
        info.matchRole = joinRole;
        if (joinRole === "spectator") {
          const sEntry = {
            player_id: info.playerId,
            playerId: info.playerId,
            nickname: sanitizeText(msg.nickname || msg.name || info.name, 20, "Espectador"),
            role: "spectator",
            joinedAt: now,
          };
          m.spectators.set(info.playerId, sEntry);
          sendJson(ws, {
            type: "match_players",
            match_id: matchId,
            matchId,
            map: m.map || "ilha_verde",
            role: "spectator",
            alive_count: [...m.players.values()].filter((p) => p.alive).length,
            players: [...m.players.values()],
            spectators: [...m.spectators.values()],
          });
          broadcastMatch(matchId, { type: "spectator_joined", spectator: sEntry }, ws);
          break;
        }
        const posArr = Array.isArray(msg.pos)
          ? [Number(msg.pos[0]) || 0, Number(msg.pos[1]) || 2, Number(msg.pos[2]) || 0]
          : [Number(msg.x) || 0, Number(msg.y) || 2, Number(msg.z) || 0];
        const pState = {
          player_id: info.playerId,
          playerId: info.playerId,
          nickname: sanitizeText(msg.nickname || msg.name || info.name, 20, "Jogador"),
          char_id: sanitizeText(msg.char_id || msg.skin || info.char_id, 32, "char_ayla"),
          jetpack_skin: sanitizeText(msg.jetpack_skin || info.jetpack_skin, 32, "jp_default"),
          weapon_skin: sanitizeText(msg.weapon_skin || info.weapon_skin, 32, "wpn_default"),
          team_id: sanitizeText(msg.team_id || msg.teamId, 32, ""),
          role: "player",
          spawn_index: m.players.size,
          pos: posArr,
          yaw: Number(msg.yaw) || 0,
          anim: "Idle",
          weapon_id: "ar",
          holstered: false,
          hp: 100,
          shield: 50,
          is_flying: false,
          alive: true,
          kills: 0,
          lastPvpHitAt: 0,
        };
        m.players.set(info.playerId, pState);
        sendJson(ws, {
          type: "match_players",
          match_id: matchId,
          matchId,
          map: m.map || "ilha_verde",
          role: "player",
          players: [...m.players.values()].filter((p) => p.player_id !== info.playerId),
          spectators: [...m.spectators.values()],
        });
        broadcastMatch(matchId, { type: "player_joined", player: pState }, ws);
        break;
      }

      case "match_leave": {
        leaveCurrentMatch(ws);
        break;
      }

      case "player_state": {
        if (!info.matchId) break;
        if (info.matchRole === "spectator") break;
        const m = matches.get(info.matchId);
        if (!m) break;
        if (m.spectators && m.spectators.has(info.playerId) && !m.players.has(info.playerId)) break;

        let rawX = 0, rawY = 0, rawZ = 0;
        if (Array.isArray(msg.pos) && msg.pos.length >= 3) {
          rawX = Number(msg.pos[0]) || 0;
          rawY = Number(msg.pos[1]) || 0;
          rawZ = Number(msg.pos[2]) || 0;
        } else {
          rawX = Number(msg.x) || 0;
          rawY = Number(msg.y) || 0;
          rawZ = Number(msg.z) || 0;
        }

        const nx = Math.max(-950, Math.min(950, rawX));
        const ny = Math.max(-50, Math.min(400, rawY));
        const nz = Math.max(-950, Math.min(950, rawZ));

        let pState = m.players.get(info.playerId);
        if (!pState) {
          pState = {
            player_id: info.playerId,
            playerId: info.playerId,
            nickname: info.name,
            char_id: info.char_id,
            jetpack_skin: info.jetpack_skin,
            weapon_skin: info.weapon_skin,
            spawn_index: 0,
            pos: [nx, ny, nz],
            yaw: 0,
            anim: "Idle",
            weapon_id: "ar",
            holstered: false,
            hp: 100,
            shield: 50,
            is_flying: false,
            alive: true,
            kills: 0,
            lastPvpHitAt: 0,
          };
          m.players.set(info.playerId, pState);
        }

        pState.pos = [nx, ny, nz];
        pState.yaw = Number(msg.yaw) || 0;
        pState.anim = sanitizeText(msg.anim, 32, "Idle");
        if (msg.char_id || msg.skin) pState.char_id = sanitizeText(msg.char_id || msg.skin, 32, pState.char_id);
        if (msg.jetpack_skin) pState.jetpack_skin = sanitizeText(msg.jetpack_skin, 32, pState.jetpack_skin);
        if (msg.weapon_skin) pState.weapon_skin = sanitizeText(msg.weapon_skin, 32, pState.weapon_skin);
        if (msg.weapon_id || msg.weapon) pState.weapon_id = sanitizeText(msg.weapon_id || msg.weapon, 24, "ar");
        if (typeof msg.holstered === "boolean") pState.holstered = msg.holstered;
        if (typeof msg.is_flying === "boolean") pState.is_flying = msg.is_flying;

        // Sync non-PvP hp/shield (medkit/storm) if no recent authoritative PvP hit
        if (pState.alive && now - (pState.lastPvpHitAt || 0) > 400) {
          if (msg.hp !== undefined) pState.hp = Math.max(0, Math.min(100, Number(msg.hp)));
          if (msg.shield !== undefined) pState.shield = Math.max(0, Math.min(100, Number(msg.shield)));
        }

        broadcastMatch(
          info.matchId,
          {
            type: "remote_state",
            player_id: info.playerId,
            nickname: pState.nickname,
            pos: pState.pos,
            yaw: pState.yaw,
            anim: pState.anim,
            char_id: pState.char_id,
            jetpack_skin: pState.jetpack_skin,
            weapon_skin: pState.weapon_skin,
            weapon_id: pState.weapon_id,
            holstered: pState.holstered,
            hp: pState.hp,
            shield: pState.shield,
            is_flying: pState.is_flying,
            alive: pState.alive,
          },
          ws
        );
        break;
      }

      case "player_shoot": {
        if (!info.matchId || info.matchRole === "spectator") break;
        if (now - info.lastShootAt < 55) break;
        info.lastShootAt = now;
        broadcastMatch(
          info.matchId,
          {
            type: "player_shoot",
            shooter_id: info.playerId,
            shooter_name: info.name,
            origin: Array.isArray(msg.origin) ? msg.origin : [0, 0, 0],
            dir: Array.isArray(msg.dir) ? msg.dir : [0, 0, -1],
            weapon_id: sanitizeText(msg.weapon_id || msg.weapon, 24, "ar"),
            weapon_name: sanitizeText(msg.weapon_name, 32, "AR-24 Neo"),
          },
          ws
        );
        break;
      }

      case "player_hit": {
        if (!info.matchId || info.matchRole === "spectator") break;
        const m = matches.get(info.matchId);
        if (!m) break;
        if (!m.players.has(info.playerId)) break;
        const targetId = sanitizeText(msg.target_id || msg.targetId, 64, "");
        if (!targetId || targetId === info.playerId) break;
        const target = m.players.get(targetId);
        if (!target || !target.alive) break;

        const attacker = m.players.get(info.playerId);
        // No friendly fire between Duo/Squad teammates
        if (attacker && attacker.team_id && target.team_id && attacker.team_id === target.team_id) {
          sendJson(ws, { type: "friendly_fire_blocked", target_id: targetId });
          break;
        }
        const weaponName = sanitizeText(msg.weapon_name || msg.weapon, 32, "AR-24 Neo");
        const isHeadshot = Boolean(msg.is_headshot);
        const safeDamage = Math.max(1, Math.min(150, Number(msg.damage) || 18));

        // Authoritative Shield -> HP calculation
        let rem = safeDamage;
        if (target.shield > 0) {
          const absorbed = Math.min(target.shield, rem);
          target.shield = Math.max(0, Math.round((target.shield - absorbed) * 10) / 10);
          rem -= absorbed;
        }
        if (rem > 0) {
          target.hp = Math.max(0, Math.round((target.hp - rem) * 10) / 10);
        }
        target.lastPvpHitAt = now;

        const attackerPos = Array.isArray(msg.attacker_pos) && msg.attacker_pos.length >= 3
          ? [Number(msg.attacker_pos[0]) || 0, Number(msg.attacker_pos[1]) || 0, Number(msg.attacker_pos[2]) || 0]
          : (attacker ? attacker.pos : [0, 0, 0]);

        broadcastMatch(info.matchId, {
          type: "player_damaged",
          attacker_id: info.playerId,
          attacker_name: info.name,
          target_id: targetId,
          damage: safeDamage,
          is_headshot: isHeadshot,
          weapon_name: weaponName,
          attacker_pos: attackerPos,
          new_hp: target.hp,
          new_shield: target.shield,
        });

        if (target.hp <= 0 && target.alive) {
          target.hp = 0;
          target.alive = false;
          if (attacker) attacker.kills = (attacker.kills || 0) + 1;
          const aliveHumans = [...m.players.values()].filter((p) => p.alive);
          broadcastMatch(info.matchId, {
            type: "player_eliminated",
            victim_id: targetId,
            victim_name: target.nickname,
            killer_id: info.playerId,
            killer_name: info.name,
            weapon_name: weaponName,
            alive_count: aliveHumans.length,
          });

          const aliveTeams = new Set(aliveHumans.map((p) => p.team_id || p.player_id));
          if (!m.winnerDeclared && aliveTeams.size === 1 && aliveHumans.length >= 1 && m.players.size >= 2) {
            m.winnerDeclared = true;
            const winner = aliveHumans[0];
            const winTeamId = winner.team_id || "";
            const teamNames = aliveHumans.map((p) => p.nickname).join(" & ");
            const winnerPayload = {
              type: "match_winner",
              match_id: m.id,
              map: m.map || "ilha_verde",
              winner_id: winner.player_id,
              winner_team_id: winTeamId,
              winner_name: aliveHumans.length > 1 ? teamNames : winner.nickname,
              kills: aliveHumans.reduce((acc, p) => acc + (p.kills || 0), 0),
            };
            m.winner = winnerPayload;
            broadcastMatch(info.matchId, winnerPayload);
          }
        }
        break;
      }

      case "player_elim": {
        if (!info.matchId) break;
        broadcastMatch(
          info.matchId,
          {
            type: "player_elim",
            killerId: sanitizeText(msg.killerId || info.playerId, 64),
            killerName: sanitizeText(msg.killerName || info.name, 20),
            victimId: sanitizeText(msg.victimId, 64),
            victimName: sanitizeText(msg.victimName, 20),
            weapon: sanitizeText(msg.weapon, 24, "rifle"),
          },
          ws
        );
        break;
      }

      case "zone_sync": {
        if (!info.matchId) break;
        broadcastMatch(info.matchId, { type: "zone_sync", zone: msg.zone }, ws);
        break;
      }

      case "match_finish": {
        const result = recordMatchResult({
          playerId: info.playerId,
          name: info.name,
          skin: info.char_id,
          placement: msg.placement,
          totalPlayers: msg.totalPlayers,
          kills: msg.kills,
          damage: msg.damage,
          mode: msg.mode,
          tournamentId: msg.tournamentId,
        });
        sendJson(ws, { type: "match_result_saved", ...result });
        broadcastAll({ type: "leaderboard_update", leaderboard: getLeaderboard(30) });
        if (result.tournamentUpdate) {
          broadcastAll({ type: "tournaments_update", tournaments: listTournaments() });
        }
        break;
      }

      case "matchmaking_join": {
        if (maint.active) {
          sendJson(ws, { type: "maintenance", maintenance: maint });
          sendJson(ws, { type: "error", message: maint.title });
          break;
        }
        const resMm = joinMatchmakingQueue({
          playerId: info.playerId,
          nickname: msg.nickname || info.name,
          char_id: msg.char_id || info.char_id,
          jetpack_skin: msg.jetpack_skin || info.jetpack_skin,
          weapon_skin: msg.weapon_skin || info.weapon_skin,
          team_id: msg.team_id || "",
          mode: msg.mode || "solo_ranked",
        });
        if (!resMm.matched) {
          sendJson(ws, { type: "matchmaking_status", ...resMm });
        }
        break;
      }

      case "matchmaking_cancel": {
        cancelMatchmakingQueue(info.playerId);
        sendJson(ws, { type: "matchmaking_cancelled", ok: true });
        break;
      }

      case "matchmaking_status": {
        const st = getMatchmakingStatus(info.playerId, msg.mode || "solo_ranked");
        sendJson(ws, { type: "matchmaking_status", ...st });
        break;
      }

      case "friends_sync": {
        pushFriendsStateToPlayer(info.playerId);
        break;
      }

      case "friend_request": {
        const resReq = sendFriendRequest(
          { id: info.playerId, name: info.name, char_id: info.char_id },
          msg.target || msg.code || msg.nickname
        );
        sendJson(ws, { type: "friend_action_result", action: "request", ...resReq });
        if (resReq.ok && resReq.targetId) {
          const targetConn = findWsByPlayerId(resReq.targetId);
          if (targetConn && resReq.request) {
            sendJson(targetConn.ws, { type: "friend_request_received", request: resReq.request });
          }
          pushFriendsStateToPlayer(resReq.targetId);
        }
        pushFriendsStateToPlayer(info.playerId);
        break;
      }

      case "friend_respond": {
        const resResp = respondFriendRequest(info.playerId, msg.requestId || msg.request_id, Boolean(msg.accept));
        sendJson(ws, { type: "friend_action_result", action: "respond", ...resResp });
        pushFriendsStateToPlayer(info.playerId);
        if (resResp.otherId) pushFriendsStateToPlayer(resResp.otherId);
        break;
      }

      case "friend_remove": {
        const fid = sanitizeText(msg.friendId || msg.friend_id, 64, "");
        const resRem = removeFriend(info.playerId, fid);
        sendJson(ws, { type: "friend_action_result", action: "remove", ...resRem });
        pushFriendsStateToPlayer(info.playerId);
        if (fid) pushFriendsStateToPlayer(fid);
        break;
      }

      case "duo_create": {
        leaveDuoParty(info.playerId);
        const partyId = "duo-" + Math.random().toString(36).slice(2, 10);
        const party = {
          id: partyId,
          code: makeDuoCode(),
          leaderId: info.playerId,
          mode: "Ranqueada Duo",
          members: [{
            id: info.playerId,
            nickname: info.name,
            char_id: info.char_id,
            jetpack_skin: info.jetpack_skin,
            weapon_skin: info.weapon_skin,
            ready: true,
          }],
          invites: new Map(),
          createdAt: now,
        };
        duoParties.set(partyId, party);
        sendJson(ws, { type: "duo_party_updated", party: serializeDuoParty(party) });
        break;
      }

      case "duo_join": {
        const rawCode = sanitizeText(msg.code || msg.party_code || msg.partyId, 24, "").toUpperCase();
        const codeNorm = rawCode.startsWith("DUO-") ? rawCode : "DUO-" + rawCode;
        let foundParty = null;
        for (const p of duoParties.values()) {
          if (p.code.toUpperCase() === rawCode || p.code.toUpperCase() === codeNorm || p.id === rawCode) {
            foundParty = p;
            break;
          }
        }
        if (!foundParty) {
          sendJson(ws, { type: "duo_error", message: "Grupo Duo não encontrado." });
          break;
        }
        if (foundParty.members.some((m) => m.id === info.playerId)) {
          sendJson(ws, { type: "duo_party_updated", party: serializeDuoParty(foundParty) });
          break;
        }
        if (foundParty.members.length >= 2) {
          sendJson(ws, { type: "duo_error", message: "Grupo Duo já está cheio (2/2)." });
          break;
        }
        leaveDuoParty(info.playerId);
        foundParty.members.push({
          id: info.playerId,
          nickname: info.name,
          char_id: info.char_id,
          jetpack_skin: info.jetpack_skin,
          weapon_skin: info.weapon_skin,
          ready: true,
        });
        broadcastDuoParty(foundParty, { type: "duo_party_updated", party: serializeDuoParty(foundParty) });
        break;
      }

      case "duo_invite": {
        const targetId = sanitizeText(msg.targetId || msg.target_id || msg.friendId, 64, "");
        const targetConn = findWsByPlayerId(targetId);
        if (!targetConn) {
          sendJson(ws, { type: "duo_error", message: "Amigo está offline no momento." });
          break;
        }
        let party = getPlayerDuoParty(info.playerId);
        if (!party) {
          const partyId = "duo-" + Math.random().toString(36).slice(2, 10);
          party = {
            id: partyId,
            code: makeDuoCode(),
            leaderId: info.playerId,
            mode: "Ranqueada Duo",
            members: [{
              id: info.playerId,
              nickname: info.name,
              char_id: info.char_id,
              jetpack_skin: info.jetpack_skin,
              weapon_skin: info.weapon_skin,
              ready: true,
            }],
            invites: new Map(),
            createdAt: now,
          };
          duoParties.set(partyId, party);
          sendJson(ws, { type: "duo_party_updated", party: serializeDuoParty(party) });
        }
        if (party.members.length >= 2) {
          sendJson(ws, { type: "duo_error", message: "Seu Duo já está completo (2/2)." });
          break;
        }
        const invite = {
          partyId: party.id,
          partyCode: party.code,
          fromId: info.playerId,
          fromName: info.name,
          fromChar: info.char_id,
          mode: "Ranqueada Duo",
          createdAt: now,
        };
        party.invites.set(targetId, invite);
        sendJson(targetConn.ws, { type: "duo_invite_received", invite });
        sendJson(ws, { type: "duo_invite_sent", targetId, targetName: targetConn.info.name, partyCode: party.code });
        break;
      }

      case "duo_invite_respond": {
        const partyId = sanitizeText(msg.partyId || msg.party_id, 64, "");
        const accept = Boolean(msg.accept);
        const party = duoParties.get(partyId);
        if (!party) {
          sendJson(ws, { type: "duo_error", message: "Convite Duo expirou." });
          break;
        }
        party.invites.delete(info.playerId);
        if (!accept) {
          const leaderConn = findWsByPlayerId(party.leaderId);
          if (leaderConn) {
            sendJson(leaderConn.ws, { type: "duo_invite_declined", byName: info.name });
          }
          break;
        }
        if (party.members.length >= 2) {
          sendJson(ws, { type: "duo_error", message: "Grupo Duo já está cheio (2/2)." });
          break;
        }
        leaveDuoParty(info.playerId);
        party.members.push({
          id: info.playerId,
          nickname: info.name,
          char_id: info.char_id,
          jetpack_skin: info.jetpack_skin,
          weapon_skin: info.weapon_skin,
          ready: true,
        });
        broadcastDuoParty(party, { type: "duo_party_updated", party: serializeDuoParty(party) });
        break;
      }

      case "duo_set_ready":
      case "duo_update_member": {
        const party = getPlayerDuoParty(info.playerId);
        if (!party) {
          sendJson(ws, { type: "duo_error", message: "Você não está em um grupo Duo." });
          break;
        }
        const member = party.members.find((m) => m.id === info.playerId);
        if (!member) break;
        if (typeof msg.ready === "boolean") member.ready = msg.ready;
        if (msg.nick || msg.nickname) member.nickname = sanitizeText(msg.nick || msg.nickname, 20, member.nickname);
        if (msg.character || msg.char_id) member.char_id = sanitizeText(msg.character || msg.char_id, 32, member.char_id);
        if (msg.skin) member.skin = sanitizeText(msg.skin, 32, member.skin);
        if (msg.jetpack_skin) member.jetpack_skin = sanitizeText(msg.jetpack_skin, 32, member.jetpack_skin);
        if (msg.weapon_skin) member.weapon_skin = sanitizeText(msg.weapon_skin, 32, member.weapon_skin);
        broadcastDuoParty(party, { type: "duo_party_updated", party: serializeDuoParty(party) });
        break;
      }

      case "duo_leave": {
        leaveDuoParty(info.playerId);
        sendJson(ws, { type: "duo_party_updated", party: null });
        break;
      }

      case "duo_start_ranked": {
        if (maint.active) {
          sendJson(ws, { type: "maintenance", maintenance: maint });
          sendJson(ws, { type: "duo_error", message: maint.title });
          break;
        }
        let party = getPlayerDuoParty(info.playerId);
        if (!party) {
          const partyId = "duo-" + Math.random().toString(36).slice(2, 10);
          party = {
            id: partyId,
            code: makeDuoCode(),
            leaderId: info.playerId,
            mode: "Ranqueada Duo",
            members: [{
              id: info.playerId,
              nickname: info.name,
              char_id: info.char_id,
              jetpack_skin: info.jetpack_skin,
              weapon_skin: info.weapon_skin,
              ready: true,
            }],
            invites: new Map(),
            createdAt: now,
          };
          duoParties.set(partyId, party);
        }
        if (party.leaderId !== info.playerId) {
          sendJson(ws, { type: "duo_error", message: "Apenas o líder do Duo pode iniciar a partida." });
          break;
        }
        const matchSeed = Math.floor(Math.random() * 900000) + 100000;
        const matchId = "duo-match-" + party.code + "-" + Date.now().toString(36);
        const teamId = "team_" + party.code;
        const matchObj = {
          id: matchId,
          roomId: null,
          roomCode: party.code,
          mode: "Ranqueada Duo",
          fillBots: true,
          seed: matchSeed,
          players: new Map(),
          winnerDeclared: false,
          createdAt: now,
        };
        const playerEntries = [];
        party.members.forEach((m, idx) => {
          const pState = {
            player_id: m.id,
            playerId: m.id,
            team_id: teamId,
            nickname: m.nickname,
            char_id: m.char_id,
            jetpack_skin: m.jetpack_skin,
            weapon_skin: m.weapon_skin,
            spawn_index: idx,
            pos: [idx * 3, 35, 0],
            yaw: 0,
            anim: "Idle",
            weapon_id: "ar",
            holstered: true,
            hp: 100,
            shield: 50,
            is_flying: false,
            alive: true,
            kills: 0,
            lastPvpHitAt: 0,
          };
          matchObj.players.set(m.id, pState);
          playerEntries.push(pState);
          const conn = findWsByPlayerId(m.id);
          if (conn) conn.info.matchId = matchId;
        });
        matches.set(matchId, matchObj);
        broadcastDuoParty(party, {
          type: "match_start",
          match_id: matchId,
          matchId,
          room_code: party.code,
          duo_party_code: party.code,
          team_id: teamId,
          mode: "Ranqueada Duo",
          is_duo: true,
          fill_bots: true,
          match_seed: matchSeed,
          seed: matchSeed,
          players: playerEntries,
        });
        break;
      }

      default:
        break;
    }
  });

  ws.on("close", () => {
    const closedInfo = clients.get(ws);
    if (closedInfo && closedInfo.playerId) cancelMatchmakingQueue(closedInfo.playerId);
    leaveCurrentRoom(ws);
    leaveCurrentMatch(ws);
    clients.delete(ws);
    broadcastAll({ type: "online_count", onlinePlayers: clients.size });
  });
});

// ---- atualizar.js: checagem periódica de novas Releases (a cada 5 min) ----
const UPDATE_CHECK_INTERVAL_MS = Number(process.env.UPDATE_CHECK_INTERVAL_MS) || 5 * 60 * 1000;
let lastAnnouncedReleaseVersion = "";
async function checkForNewReleaseBroadcast() {
  try {
    const latest = await getLatestRelease({ force: true });
    if (!latest || !latest.version || latest.offline) return;
    if (lastAnnouncedReleaseVersion === "") {
      lastAnnouncedReleaseVersion = latest.version;
      console.log(`[atualizar] Release atual no GitHub: v${latest.version}`);
      return;
    }
    if (compareSemver(latest.version, lastAnnouncedReleaseVersion) > 0) {
      lastAnnouncedReleaseVersion = latest.version;
      broadcastAll({
        type: "update_available",
        version: latest.version,
        latestVersion: latest.version,
        versionCode: latest.versionCode,
        downloadUrl: latest.downloadUrl,
        apkUrl: latest.downloadUrl,
        fileName: latest.fileName,
        fileSizeBytes: latest.fileSizeBytes,
        releasePageUrl: latest.releasePageUrl,
        changelog: latest.changelog,
      });
      console.log(`[atualizar] Nova Release v${latest.version} anunciada para ${clients.size} cliente(s).`);
    }
  } catch (err) {
    console.warn("[atualizar] Falha na checagem periódica:", err.message);
  }
}
checkForNewReleaseBroadcast();
setInterval(checkForNewReleaseBroadcast, UPDATE_CHECK_INTERVAL_MS).unref();

server.listen(PORT, "0.0.0.0", () => {
  console.log(`[Neo Royale v0.11] Servidor multiplayer online rodando em http://0.0.0.0:${PORT}`);
});
