import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { spawn } from "node:child_process";
import { fileURLToPath } from "node:url";
import WebSocket from "ws";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const TEST_PORT = Number(process.env.TEST_PORT) || 3198;
const BASE = `http://127.0.0.1:${TEST_PORT}`;
const WS_URL = `ws://127.0.0.1:${TEST_PORT}/ws`;

const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "neo-royale-v12-test-"));
const storePath = path.join(tmpDir, "store.json");
const accountsPath = path.join(tmpDir, "accounts.json");
const adminKeyPath = path.join(tmpDir, "admin-key.txt");
const testAdminKey = "test-admin-key-v12";

function connectWs(playerId, name, charId = "char_ayla") {
  return new Promise((resolve, reject) => {
    const ws = new WebSocket(WS_URL);
    const msgs = [];
    ws.on("message", (raw) => {
      try { msgs.push(JSON.parse(raw.toString())); } catch {}
    });
    ws.on("open", () => {
      ws.send(JSON.stringify({ type: "hello", playerId, name, char_id: charId }));
      resolve({ ws, msgs });
    });
    ws.on("error", reject);
  });
}

async function waitForMsg(msgs, pred, timeoutMs = 4000) {
  const start = Date.now();
  while (Date.now() - start < timeoutMs) {
    const found = msgs.find(pred);
    if (found) return found;
    await new Promise((r) => setTimeout(r, 25));
  }
  throw new Error("Timeout waiting for WS message");
}

async function waitForServerReady(timeoutMs = 5000) {
  const start = Date.now();
  while (Date.now() - start < timeoutMs) {
    try {
      const res = await fetch(BASE + "/api/health");
      if (res.ok) return;
    } catch {}
    await new Promise((r) => setTimeout(r, 60));
  }
  throw new Error("Server did not start in time");
}

async function apiJson(route, opts = {}) {
  const res = await fetch(BASE + route, {
    ...opts,
    headers: {
      "Content-Type": "application/json",
      ...(opts.headers || {}),
    },
  });
  const data = await res.json();
  return { status: res.status, data };
}

const serverProc = spawn(process.execPath, [path.join(__dirname, "server.js")], {
  env: {
    ...process.env,
    PORT: String(TEST_PORT),
    STORE_PATH: storePath,
    ACCOUNTS_PATH: accountsPath,
    ADMIN_KEY_PATH: adminKeyPath,
    ADMIN_KEY: testAdminKey,
  },
  stdio: ["ignore", "pipe", "pipe"],
});

let serverStderr = "";
serverProc.stderr.on("data", (d) => { serverStderr += d.toString(); });

const openSockets = [];

try {
  await waitForServerReady();
  console.log(`[INFO] Temporary test server running on ${BASE}`);

  // =========================================================================
  // 1. CONTAS PERSISTENTES (register, accounts.json, scrypt, login, auto-login, profile, logout)
  // =========================================================================
  const passA = "SenhaSuperSegura!2026";
  const regA = await apiJson("/api/auth/register", {
    method: "POST",
    body: JSON.stringify({
      username: "player_alpha",
      password: passA,
      nick: "AlphaBR",
      character: "char_ayla",
      skin: "skin_ayla_neon",
    }),
  });
  assert.equal(regA.status, 201);
  assert.equal(regA.data.ok, true);
  assert.match(regA.data.account.playerId, /^NR-[A-Z0-9]{4,}$/);
  assert.ok(regA.data.token && regA.data.token.length >= 64);
  assert.equal(regA.data.account.passwordHash, undefined);
  assert.equal(regA.data.account.salt, undefined);

  const regB = await apiJson("/api/auth/register", {
    method: "POST",
    body: JSON.stringify({
      username: "player_beta",
      password: "BetaPass#99",
      nick: "BetaBR",
      character: "char_kira_neon",
      skin: "skin_kira_cyber",
    }),
  });
  assert.equal(regB.status, 201);
  assert.match(regB.data.account.playerId, /^NR-[A-Z0-9]{4,}$/);
  assert.notEqual(regA.data.account.playerId, regB.data.account.playerId);

  const regC = await apiJson("/api/auth/register", {
    method: "POST",
    body: JSON.stringify({
      username: "player_gamma",
      password: "GammaPass#77",
      nick: "GammaSpec",
      character: "char_sora",
      skin: "skin_sora_valk",
    }),
  });
  assert.equal(regC.status, 201);

  // Duplicate username rejected
  const dupReg = await apiJson("/api/auth/register", {
    method: "POST",
    body: JSON.stringify({ username: "PLAYER_ALPHA", password: "otherpassword" }),
  });
  assert.equal(dupReg.status, 409);

  // Verify persistence in accounts.json & NO plaintext password
  const rawAccountsFile = fs.readFileSync(accountsPath, "utf8");
  assert.equal(rawAccountsFile.includes(passA), false, "Password must NEVER be stored in plaintext!");
  assert.equal(rawAccountsFile.includes("BetaPass#99"), false, "Password must NEVER be stored in plaintext!");
  const parsedAccounts = JSON.parse(rawAccountsFile);
  assert.ok(parsedAccounts.accounts[regA.data.account.playerId].passwordHash);
  assert.ok(parsedAccounts.accounts[regA.data.account.playerId].salt);

  // Wrong password rejected
  const badLogin = await apiJson("/api/auth/login", {
    method: "POST",
    body: JSON.stringify({ username: "player_alpha", password: "wrong-password" }),
  });
  assert.equal(badLogin.status, 401);

  // Valid login + auto-login via GET /api/auth/me and POST /api/auth/session
  const loginA = await apiJson("/api/auth/login", {
    method: "POST",
    body: JSON.stringify({ username: "player_alpha", password: passA }),
  });
  assert.equal(loginA.status, 200);
  const tokenA = loginA.data.token;
  const tokenB = regB.data.token;
  const tokenC = regC.data.token;
  const idA = regA.data.account.playerId;
  const idB = regB.data.account.playerId;
  const idC = regC.data.account.playerId;

  const meA = await apiJson("/api/auth/me", {
    method: "GET",
    headers: { Authorization: `Bearer ${tokenA}` },
  });
  assert.equal(meA.status, 200);
  assert.equal(meA.data.account.playerId, idA);

  const sessB = await apiJson("/api/auth/session", {
    method: "POST",
    body: JSON.stringify({ token: tokenB }),
  });
  assert.equal(sessB.status, 200);
  assert.equal(sessB.data.account.playerId, idB);

  // Profile cosmetic update
  const updA = await apiJson("/api/auth/profile", {
    method: "PATCH",
    headers: { Authorization: `Bearer ${tokenA}` },
    body: JSON.stringify({ nick: "AlphaPro", skin: "skin_ayla_gold" }),
  });
  assert.equal(updA.status, 200);
  assert.equal(updA.data.account.nick, "AlphaPro");
  assert.equal(updA.data.account.skin, "skin_ayla_gold");

  // Logout revokes token (test with initial register token of A)
  const logoutOld = await apiJson("/api/auth/logout", {
    method: "POST",
    headers: { Authorization: `Bearer ${regA.data.token}` },
    body: JSON.stringify({}),
  });
  assert.equal(logoutOld.status, 200);
  const afterLogout = await apiJson("/api/auth/me", {
    method: "GET",
    headers: { Authorization: `Bearer ${regA.data.token}` },
  });
  assert.equal(afterLogout.status, 401);
  console.log(`[PASS] 1. Contas persistentes (accounts.json + scrypt + NR-XXXX: ${idA}, ${idB}, ${idC} + login/auto-login/logout)`);

  // =========================================================================
  // 2. AMIGOS POR ID + CONVITE NO LOBBY RANQUEADO DUO
  // =========================================================================
  // Heartbeat online status for B
  const hbB = await apiJson("/api/friends/heartbeat", {
    method: "POST",
    headers: { Authorization: `Bearer ${tokenB}` },
    body: JSON.stringify({}),
  });
  assert.equal(hbB.status, 200);
  assert.equal(hbB.data.online, true);

  // A sends friend request to B by ID NR-XXXX
  const frAB = await apiJson("/api/friends/request", {
    method: "POST",
    headers: { Authorization: `Bearer ${tokenA}` },
    body: JSON.stringify({ target: idB }),
  });
  assert.equal(frAB.status, 200);
  assert.equal(frAB.data.ok, true);

  // C sends friend request to B, B declines it
  const frCB = await apiJson("/api/friends/request", {
    method: "POST",
    headers: { Authorization: `Bearer ${tokenC}` },
    body: JSON.stringify({ target: idB }),
  });
  assert.equal(frCB.status, 200);

  // B checks incoming requests
  const listB = await apiJson("/api/friends", {
    method: "GET",
    headers: { Authorization: `Bearer ${tokenB}` },
  });
  assert.equal(listB.status, 200);
  assert.equal(listB.data.incomingRequests.length, 2);

  // B accepts A and declines C
  const accAB = await apiJson("/api/friends/respond", {
    method: "POST",
    headers: { Authorization: `Bearer ${tokenB}` },
    body: JSON.stringify({ requestId: frAB.data.request.id, accept: true }),
  });
  assert.equal(accAB.status, 200);
  assert.equal(accAB.data.accepted, true);

  const decCB = await apiJson("/api/friends/respond", {
    method: "POST",
    headers: { Authorization: `Bearer ${tokenB}` },
    body: JSON.stringify({ requestId: frCB.data.request.id, accept: false }),
  });
  assert.equal(decCB.status, 200);
  assert.equal(decCB.data.accepted, false);

  // A checks friends list -> B is listed with online: true
  const listA = await apiJson("/api/friends", {
    method: "GET",
    headers: { Authorization: `Bearer ${tokenA}` },
  });
  assert.equal(listA.status, 200);
  const friendB = listA.data.friends.find((f) => f.playerId === idB);
  assert.ok(friendB, "B should be in A's friends list");
  assert.equal(friendB.online, true);
  assert.equal(friendB.status, "online");

  // Duo Ranked Lobby Invite (HTTP + WS sync)
  const wsA = await connectWs(idA, "AlphaPro", "char_ayla");
  const wsB = await connectWs(idB, "BetaBR", "char_kira_neon");
  openSockets.push(wsA.ws, wsB.ws);
  await waitForMsg(wsA.msgs, (m) => m.type === "welcome");
  await waitForMsg(wsB.msgs, (m) => m.type === "welcome");

  const duoInv = await apiJson("/api/duo/invite", {
    method: "POST",
    headers: { Authorization: `Bearer ${tokenA}` },
    body: JSON.stringify({ targetId: idB }),
  });
  assert.equal(duoInv.status, 200);
  assert.equal(duoInv.data.ok, true);
  const partyId = duoInv.data.party.partyId;

  // B sees pending invite via HTTP GET /api/duo/state and WS duo_invite_received
  await waitForMsg(wsB.msgs, (m) => m.type === "duo_invite_received" && m.invite.partyId === partyId);
  const duoStateBefore = await apiJson("/api/duo/state", {
    method: "GET",
    headers: { Authorization: `Bearer ${tokenB}` },
  });
  assert.equal(duoStateBefore.status, 200);
  assert.equal(duoStateBefore.data.pendingInvites.length, 1);

  // B accepts Duo invite -> both synced in same party with nick, playerId, character, skin, ready
  const duoAcc = await apiJson("/api/duo/respond", {
    method: "POST",
    headers: { Authorization: `Bearer ${tokenB}` },
    body: JSON.stringify({ partyId, accept: true }),
  });
  assert.equal(duoAcc.status, 200);
  assert.equal(duoAcc.data.party.members.length, 2);

  await waitForMsg(wsA.msgs, (m) => m.type === "duo_party_updated" && m.party && m.party.members.length === 2);
  const duoReadyB = await apiJson("/api/duo/ready", {
    method: "POST",
    headers: { Authorization: `Bearer ${tokenB}` },
    body: JSON.stringify({ ready: true, skin: "skin_kira_obsidian" }),
  });
  assert.equal(duoReadyB.status, 200);

  const duoStateA = await apiJson("/api/duo/state", {
    method: "GET",
    headers: { Authorization: `Bearer ${tokenA}` },
  });
  assert.equal(duoStateA.data.party.partyId, partyId);
  const mA = duoStateA.data.party.members.find((m) => m.playerId === idA);
  const mB = duoStateA.data.party.members.find((m) => m.playerId === idB);
  assert.equal(mA.nick, "AlphaPro");
  assert.equal(mA.skin, "skin_ayla_gold");
  assert.equal(mA.isLeader, true);
  assert.equal(mB.nick, "BetaBR");
  assert.equal(mB.skin, "skin_kira_obsidian");
  assert.equal(mB.ready, true);

  // Leave duo party
  const leaveB = await apiJson("/api/duo/leave", {
    method: "POST",
    headers: { Authorization: `Bearer ${tokenB}` },
    body: JSON.stringify({}),
  });
  assert.equal(leaveB.status, 200);
  await apiJson("/api/duo/leave", {
    method: "POST",
    headers: { Authorization: `Bearer ${tokenA}` },
    body: JSON.stringify({}),
  });
  console.log("[PASS] 2. Amigos por ID (pedido/aceite/recusa/online) + Lobby Ranqueado Duo sincronizado");

  // =========================================================================
  // 3. SALA PERSONALIZADA COM ESPECTADOR + SELETOR DE MAPA (ilha_verde / arena_x1)
  // =========================================================================
  // Invalid map rejected
  const badMapRoom = await apiJson("/api/rooms", {
    method: "POST",
    body: JSON.stringify({ name: "Mapa Ruim", map: "mapa_inexistente", hostId: idA, hostName: "AlphaPro" }),
  });
  assert.equal(badMapRoom.status, 400);

  // Room with ilha_verde
  const verdeRoom = await apiJson("/api/rooms", {
    method: "POST",
    body: JSON.stringify({ name: "Ilha Verde Custom", map: "ilha_verde", hostId: idA, hostName: "AlphaPro" }),
  });
  assert.equal(verdeRoom.status, 201);
  assert.equal(verdeRoom.data.room.map, "ilha_verde");

  // X1 room on arena_x1 with maxPlayers: 2 + 2 players + 1 spectator via WS
  const wsSpec = await connectWs(idC, "GammaSpec", "char_sora");
  openSockets.push(wsSpec.ws);
  await waitForMsg(wsSpec.msgs, (m) => m.type === "welcome");

  wsA.ws.send(JSON.stringify({
    type: "create_room",
    name: "X1 Arena Teste",
    mode: "X1",
    map: "arena_x1",
    max_players: 2,
    is_public: true,
    fill_bots: false,
    role: "player",
  }));
  const createdX1 = await waitForMsg(wsA.msgs, (m) => m.type === "room_joined" && m.room.map === "arena_x1");
  const x1Code = createdX1.room.code;
  assert.equal(createdX1.room.map, "arena_x1");
  assert.equal(createdX1.room.maxPlayers, 2);

  // B joins as player (fills 2/2)
  wsB.ws.send(JSON.stringify({ type: "join_room", code: x1Code, role: "player" }));
  const joinedB = await waitForMsg(wsB.msgs, (m) => m.type === "room_joined" && m.room.code === x1Code);
  assert.equal(joinedB.room.player_count, 2);

  // 3rd player attempt must fail ("Sala lotada.")
  const overflowJoin = await apiJson("/api/rooms/join", {
    method: "POST",
    body: JSON.stringify({ code: x1Code, playerId: "NR-OVER", nickname: "ExtraPlayer", role: "player" }),
  });
  assert.equal(overflowJoin.status, 400);

  // C joins as SPECTATOR -> succeeds even when players are 2/2!
  wsSpec.ws.send(JSON.stringify({ type: "join_room", code: x1Code, role: "spectator" }));
  const joinedSpec = await waitForMsg(wsSpec.msgs, (m) => m.type === "room_joined" && m.room.code === x1Code);
  assert.equal(joinedSpec.role, "spectator");
  assert.equal(joinedSpec.room.player_count, 2);
  assert.equal(joinedSpec.room.spectator_count, 1);

  // Host starts X1 match -> spectator receives match_start with map="arena_x1" & alive_count=2
  wsA.ws.send(JSON.stringify({ type: "start_match" }));
  const startA = await waitForMsg(wsA.msgs, (m) => m.type === "match_start");
  const startSpec = await waitForMsg(wsSpec.msgs, (m) => m.type === "match_start");
  assert.equal(startA.map, "arena_x1");
  assert.equal(startSpec.map, "arena_x1");
  assert.equal(startSpec.alive_count, 2);
  assert.equal(startSpec.players.length, 2);
  assert.equal(startSpec.spectators.length, 1);
  const x1MatchId = startA.matchId;

  // Player A moves -> spectator receives player_state for floating camera
  wsA.ws.send(JSON.stringify({ type: "player_state", pos: [12, 3, -8], yaw: 1.5, anim: "Run" }));
  const specSawMove = await waitForMsg(wsSpec.msgs, (m) => m.type === "remote_state" && m.player_id === idA);
  assert.equal(specSawMove.pos[0], 12);

  // Player A eliminates Player B -> spectator does NOT count as alive, so match_winner fires immediately!
  wsA.ws.send(JSON.stringify({ type: "player_hit", target_id: idB, damage: 100, weapon: "sniper" }));
  await new Promise((r) => setTimeout(r, 80));
  wsA.ws.send(JSON.stringify({ type: "player_hit", target_id: idB, damage: 100, weapon: "sniper" }));

  const specSawElim = await waitForMsg(wsSpec.msgs, (m) => m.type === "player_eliminated" && m.victim_id === idB);
  assert.equal(specSawElim.alive_count, 1, "Spectator must NOT count as alive!");

  const specSawWinner = await waitForMsg(wsSpec.msgs, (m) => m.type === "match_winner");
  assert.equal(specSawWinner.winner_id, idA);
  assert.equal(specSawWinner.map, "arena_x1");

  // HTTP match state snapshot confirms players, spectators, map, winner
  const matchSnap = await apiJson(`/api/matches/${x1MatchId}/state`);
  assert.equal(matchSnap.status, 200);
  assert.equal(matchSnap.data.match.map, "arena_x1");
  assert.equal(matchSnap.data.match.aliveCount, 1);
  assert.equal(matchSnap.data.match.spectators.length, 1);
  assert.equal(matchSnap.data.match.winnerDeclared, true);

  // Spectator leaves cleanly without affecting players
  wsSpec.ws.send(JSON.stringify({ type: "match_leave" }));
  await waitForMsg(wsA.msgs, (m) => m.type === "spectator_left" && m.playerId === idC);
  console.log("[PASS] 3. Sala Personalizada (ilha_verde & arena_x1) + Espectador (0 vaga, 0 vivo no X1, câmera flutuante)");

  // =========================================================================
  // 4. ENDPOINT DE VERSÃO (GET /api/version) + MODO MANUTENÇÃO INTACTO
  // =========================================================================
  const ver1 = await apiJson("/api/version");
  assert.equal(ver1.status, 200);
  assert.equal(ver1.data.ok, true);
  assert.ok(typeof ver1.data.version === "string" && ver1.data.version.length > 0);
  assert.ok(Array.isArray(ver1.data.changelog) && ver1.data.changelog.length > 0);
  assert.match(ver1.data.downloadUrl, new RegExp("^https://github\\.com/.+\\.apk$"));
  assert.equal(ver1.data.apkUrl, ver1.data.downloadUrl);
  assert.equal(ver1.data.maintenance.active, false);

  // Toggle maintenance ON -> /api/version MUST still return 200 while /api/rooms returns 503
  const activeAdminKey = fs.existsSync(adminKeyPath) ? fs.readFileSync(adminKeyPath, "utf8").trim() : testAdminKey;
  const mOn = await apiJson("/api/admin/maintenance", {
    method: "POST",
    headers: { "x-admin-key": activeAdminKey },
    body: JSON.stringify({ active: true, title: "Manutenção Teste" }),
  });
  assert.equal(mOn.status, 200);
  assert.equal(mOn.data.maintenance.active, true);

  const verDuringMaint = await apiJson("/api/version");
  assert.equal(verDuringMaint.status, 200);
  assert.equal(verDuringMaint.data.maintenance.active, true);

  const roomDuringMaint = await apiJson("/api/rooms", {
    method: "POST",
    body: JSON.stringify({ name: "Bloqueada" }),
  });
  assert.equal(roomDuringMaint.status, 503);

  // Toggle maintenance back OFF
  const mOff = await apiJson("/api/admin/maintenance", {
    method: "POST",
    headers: { "x-admin-key": activeAdminKey },
    body: JSON.stringify({ active: false }),
  });
  assert.equal(mOff.status, 200);
  assert.equal(mOff.data.maintenance.active, false);
  console.log(`[PASS] 4. GET /api/version (v${ver1.data.version}, APK GitHub Release) + Modo Manutenção 100% funcional e OFF`);

  console.log("\nALL V12 TESTS PASSED!");
} finally {
  for (const sock of openSockets) {
    try { sock.close(); } catch {}
  }
  serverProc.kill("SIGTERM");
  await new Promise((r) => setTimeout(r, 150));
  fs.rmSync(tmpDir, { recursive: true, force: true });
  if (serverStderr.trim()) {
    console.error("[SERVER STDERR]", serverStderr);
  }
}
