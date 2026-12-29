import fs from "node:fs";
import path from "node:path";
import crypto from "node:crypto";
import { fileURLToPath } from "node:url";
import { loadStore, ensurePlayerProfile, sanitizeText } from "./store.js";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const DEFAULT_DATA_DIR = path.join(__dirname, "data");
const ACCOUNTS_PATH = process.env.ACCOUNTS_PATH || path.join(DEFAULT_DATA_DIR, "accounts.json");

const ID_CHARS = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
const SESSION_TTL_MS = 30 * 24 * 60 * 60 * 1000; // 30 dias
const SCRYPT_KEYLEN = 64;

let accountsCache = null;

function defaultAccountsDb() {
  return {
    version: 1,
    accounts: {}, // playerId (NR-XXXX) -> account record
    usernames: {}, // normalizedUsername -> playerId
    sessions: {}, // token -> { playerId, createdAt, expiresAt, lastUsedAt }
  };
}

export function getAccountsPath() {
  return ACCOUNTS_PATH;
}

export function loadAccounts() {
  if (accountsCache) return accountsCache;
  const dir = path.dirname(ACCOUNTS_PATH);
  fs.mkdirSync(dir, { recursive: true });
  try {
    if (fs.existsSync(ACCOUNTS_PATH)) {
      const raw = fs.readFileSync(ACCOUNTS_PATH, "utf8");
      const parsed = JSON.parse(raw);
      accountsCache = {
        ...defaultAccountsDb(),
        ...parsed,
        accounts: parsed.accounts && typeof parsed.accounts === "object" ? parsed.accounts : {},
        usernames: parsed.usernames && typeof parsed.usernames === "object" ? parsed.usernames : {},
        sessions: parsed.sessions && typeof parsed.sessions === "object" ? parsed.sessions : {},
      };
      return accountsCache;
    }
  } catch (err) {
    console.warn("[Neo Royale Accounts] Erro ao ler accounts.json, iniciando base limpa:", err.message);
  }
  accountsCache = defaultAccountsDb();
  saveAccounts();
  return accountsCache;
}

export function saveAccounts() {
  if (!accountsCache) return;
  const dir = path.dirname(ACCOUNTS_PATH);
  fs.mkdirSync(dir, { recursive: true });
  const tmpPath = ACCOUNTS_PATH + "." + process.pid + ".tmp";
  fs.writeFileSync(tmpPath, JSON.stringify(accountsCache, null, 2), "utf8");
  fs.renameSync(tmpPath, ACCOUNTS_PATH);
}

function normalizeUsername(raw) {
  return String(raw ?? "").trim().toLowerCase();
}

function validateUsername(raw) {
  const cleaned = String(raw ?? "").trim();
  if (cleaned.length < 3 || cleaned.length > 24) {
    return { ok: false, error: "O usuário deve ter entre 3 e 24 caracteres." };
  }
  if (!/^[a-zA-Z0-9_.-]+$/.test(cleaned)) {
    return { ok: false, error: "Use apenas letras, números, ponto, hífen ou underscore no usuário." };
  }
  return { ok: true, username: cleaned, normalized: cleaned.toLowerCase() };
}

function validatePassword(raw) {
  const pass = String(raw ?? "");
  if (pass.length < 4 || pass.length > 128) {
    return { ok: false, error: "A senha deve ter entre 4 e 128 caracteres." };
  }
  return { ok: true, password: pass };
}

function hashPassword(password, saltHex = null) {
  const salt = saltHex || crypto.randomBytes(16).toString("hex");
  const hash = crypto.scryptSync(password, salt, SCRYPT_KEYLEN).toString("hex");
  return { salt, passwordHash: hash };
}

function verifyPassword(password, salt, storedHash) {
  if (!salt || !storedHash) return false;
  try {
    const derived = crypto.scryptSync(String(password ?? ""), salt, SCRYPT_KEYLEN);
    const expected = Buffer.from(storedHash, "hex");
    if (derived.length !== expected.length) return false;
    return crypto.timingSafeEqual(derived, expected);
  } catch {
    return false;
  }
}

function generateUniqueAccountId(db) {
  const store = loadStore();
  const used = new Set(Object.keys(db.accounts));
  for (const p of Object.values(store.players || {})) {
    if (!p) continue;
    if (p.id) used.add(String(p.id).toUpperCase());
    if (p.friendCode) used.add(String(p.friendCode).toUpperCase());
  }

  for (let attempt = 0; attempt < 300; attempt++) {
    let suffix = "";
    const bytes = crypto.randomBytes(4);
    for (let i = 0; i < 4; i++) {
      suffix += ID_CHARS[bytes[i] % ID_CHARS.length];
    }
    const candidate = "NR-" + suffix;
    if (!used.has(candidate)) return candidate;
  }
  // Fallback com 6 caracteres caso 4 caracteres saturem
  while (true) {
    const candidate = "NR-" + crypto.randomBytes(3).toString("hex").toUpperCase();
    if (!used.has(candidate)) return candidate;
  }
}

function createSessionToken(db, playerId) {
  const now = Date.now();
  const token = crypto.randomBytes(32).toString("hex");
  const expiresAt = now + SESSION_TTL_MS;
  db.sessions[token] = {
    playerId,
    createdAt: now,
    lastUsedAt: now,
    expiresAt,
  };
  // Limpa sessões expiradas ocasionalmente
  for (const [tok, sess] of Object.entries(db.sessions)) {
    if (!sess || sess.expiresAt < now) delete db.sessions[tok];
  }
  return { token, expiresAt };
}

export function serializeAccount(acc) {
  if (!acc) return null;
  return {
    playerId: acc.playerId,
    id: acc.playerId,
    friendCode: acc.playerId,
    username: acc.username,
    nick: acc.nick,
    nickname: acc.nick,
    character: acc.character || "char_ayla",
    char_id: acc.character || "char_ayla",
    skin: acc.skin || acc.character || "char_ayla",
    jetpack_skin: acc.jetpack_skin || "jp_default",
    weapon_skin: acc.weapon_skin || "wpn_default",
    createdAt: acc.createdAt,
    updatedAt: acc.updatedAt,
  };
}

function syncAccountToStore(acc) {
  ensurePlayerProfile({
    id: acc.playerId,
    name: acc.nick,
    char_id: acc.character,
    skin: acc.skin || acc.character,
    friendCode: acc.playerId,
  });
}

export function registerAccount({ username, password, nick, nickname, character, char_id, skin, jetpack_skin, weapon_skin }) {
  const db = loadAccounts();
  const uCheck = validateUsername(username);
  if (!uCheck.ok) return { ok: false, status: 400, error: uCheck.error };

  const pCheck = validatePassword(password);
  if (!pCheck.ok) return { ok: false, status: 400, error: pCheck.error };

  if (db.usernames[uCheck.normalized]) {
    return { ok: false, status: 409, error: "Este nome de usuário já está em uso." };
  }

  const playerId = generateUniqueAccountId(db);
  const { salt, passwordHash } = hashPassword(pCheck.password);
  const now = Date.now();
  const safeChar = sanitizeText(character || char_id, 32, "char_ayla");
  const safeSkin = sanitizeText(skin || safeChar, 32, safeChar);
  const safeNick = sanitizeText(nick || nickname || uCheck.username, 20, uCheck.username.slice(0, 20));

  const acc = {
    playerId,
    username: uCheck.username,
    usernameNormalized: uCheck.normalized,
    nick: safeNick,
    character: safeChar,
    skin: safeSkin,
    jetpack_skin: sanitizeText(jetpack_skin, 32, "jp_default"),
    weapon_skin: sanitizeText(weapon_skin, 32, "wpn_default"),
    salt,
    passwordHash,
    createdAt: now,
    updatedAt: now,
  };

  db.accounts[playerId] = acc;
  db.usernames[uCheck.normalized] = playerId;
  const session = createSessionToken(db, playerId);
  saveAccounts();
  syncAccountToStore(acc);

  return {
    ok: true,
    status: 201,
    token: session.token,
    expiresAt: session.expiresAt,
    account: serializeAccount(acc),
  };
}

export function loginAccount({ username, password }) {
  const db = loadAccounts();
  const norm = normalizeUsername(username);
  if (!norm || !password) {
    return { ok: false, status: 400, error: "Informe usuário e senha." };
  }
  const playerId = db.usernames[norm];
  const acc = playerId ? db.accounts[playerId] : null;
  if (!acc || !verifyPassword(password, acc.salt, acc.passwordHash)) {
    return { ok: false, status: 401, error: "Usuário ou senha inválidos." };
  }

  const session = createSessionToken(db, acc.playerId);
  saveAccounts();
  syncAccountToStore(acc);

  return {
    ok: true,
    status: 200,
    token: session.token,
    expiresAt: session.expiresAt,
    account: serializeAccount(acc),
  };
}

export function getSessionAccount(token) {
  if (!token || typeof token !== "string") return null;
  const clean = token.trim();
  if (!clean) return null;
  const db = loadAccounts();
  const sess = db.sessions[clean];
  if (!sess) return null;
  const now = Date.now();
  if (sess.expiresAt < now) {
    delete db.sessions[clean];
    saveAccounts();
    return null;
  }
  const acc = db.accounts[sess.playerId];
  if (!acc) return null;
  sess.lastUsedAt = now;
  return {
    token: clean,
    expiresAt: sess.expiresAt,
    account: serializeAccount(acc),
  };
}

export function logoutSession(token) {
  if (!token || typeof token !== "string") {
    return { ok: false, status: 400, error: "Token de sessão obrigatório." };
  }
  const clean = token.trim();
  const db = loadAccounts();
  const existed = Boolean(db.sessions[clean]);
  if (existed) {
    delete db.sessions[clean];
    saveAccounts();
  }
  return { ok: true, status: 200, loggedOut: true, revoked: existed };
}

export function updateAccountProfile(token, updates = {}) {
  const sessionInfo = getSessionAccount(token);
  if (!sessionInfo) {
    return { ok: false, status: 401, error: "Sessão inválida ou expirada." };
  }
  const db = loadAccounts();
  const acc = db.accounts[sessionInfo.account.playerId];
  if (!acc) {
    return { ok: false, status: 404, error: "Conta não encontrada." };
  }

  if (updates.nick !== undefined || updates.nickname !== undefined) {
    acc.nick = sanitizeText(updates.nick ?? updates.nickname, 20, acc.nick);
  }
  if (updates.character !== undefined || updates.char_id !== undefined) {
    acc.character = sanitizeText(updates.character ?? updates.char_id, 32, acc.character);
  }
  if (updates.skin !== undefined) {
    acc.skin = sanitizeText(updates.skin, 32, acc.skin);
  }
  if (updates.jetpack_skin !== undefined) {
    acc.jetpack_skin = sanitizeText(updates.jetpack_skin, 32, acc.jetpack_skin);
  }
  if (updates.weapon_skin !== undefined) {
    acc.weapon_skin = sanitizeText(updates.weapon_skin, 32, acc.weapon_skin);
  }
  acc.updatedAt = Date.now();
  saveAccounts();
  syncAccountToStore(acc);

  return {
    ok: true,
    status: 200,
    account: serializeAccount(acc),
  };
}

export function getAccountByPlayerId(playerId) {
  if (!playerId) return null;
  const db = loadAccounts();
  const acc = db.accounts[String(playerId).trim()];
  return acc ? serializeAccount(acc) : null;
}
