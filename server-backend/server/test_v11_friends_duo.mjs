import assert from "node:assert/strict";
import WebSocket from "ws";

const PORT = Number(process.env.TEST_PORT) || 3000;
const BASE = `http://127.0.0.1:${PORT}`;
const WS_URL = `ws://127.0.0.1:${PORT}/ws`;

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
    await new Promise((r) => setTimeout(r, 30));
  }
  throw new Error("Timeout waiting for WS message");
}

async function run() {
  // 1. Health & version check (maintenance must be OFF)
  const healthRes = await fetch(BASE + "/api/health");
  assert.equal(healthRes.status, 200);
  const health = await healthRes.json();
  assert.equal(health.ok, true);
  assert.equal(health.version, "0.11.0");
  assert.equal(health.maintenance.active, false);
  console.log("[PASS] 1. Health check v0.11.0 + maintenance OFF");

  // 2. Maintenance admin guard check (without key -> 401)
  const guardRes = await fetch(BASE + "/api/admin/maintenance", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ active: true }),
  });
  assert.equal(guardRes.status, 401);
  console.log("[PASS] 2. Maintenance admin key guard (401 without key)");

  // 3. Connect 2 players via WS and get Friend Codes
  const suffix = Date.now().toString(36).slice(-4);
  const p1Id = "test-duo-a-" + suffix;
  const p2Id = "test-duo-b-" + suffix;
  const c1 = await connectWs(p1Id, "AylaTest_" + suffix, "char_ayla");
  const c2 = await connectWs(p2Id, "KiraTest_" + suffix, "char_kira_neon");

  const w1 = await waitForMsg(c1.msgs, (m) => m.type === "welcome");
  const w2 = await waitForMsg(c2.msgs, (m) => m.type === "welcome");
  assert.match(w1.friendCode, /^NR-[A-Z0-9]{4,}$/);
  assert.match(w2.friendCode, /^NR-[A-Z0-9]{4,}$/);
  console.log("[PASS] 3. Friend codes assigned:", w1.friendCode, w2.friendCode);

  // 4. Send Friend Request by Friend Code -> receive real-time notification -> Accept
  c1.ws.send(JSON.stringify({ type: "friend_request", target: w2.friendCode }));
  const reqNotif = await waitForMsg(c2.msgs, (m) => m.type === "friend_request_received");
  assert.equal(reqNotif.request.fromId, p1Id);

  c2.ws.send(JSON.stringify({ type: "friend_respond", requestId: reqNotif.request.id, accept: true }));
  const fState1 = await waitForMsg(c1.msgs, (m) => m.type === "friends_state" && m.friends.some((f) => f.id === p2Id));
  const f2Entry = fState1.friends.find((f) => f.id === p2Id);
  assert.equal(f2Entry.status, "online");
  console.log("[PASS] 4. Friend request + accept + live online status");

  // 5. Duo Invite from p1 to p2 -> p2 accepts -> both in same Duo party
  c1.ws.send(JSON.stringify({ type: "duo_invite", targetId: p2Id }));
  const duoInv = await waitForMsg(c2.msgs, (m) => m.type === "duo_invite_received");
  assert.equal(duoInv.invite.fromId, p1Id);

  c2.ws.send(JSON.stringify({ type: "duo_invite_respond", partyId: duoInv.invite.partyId, accept: true }));
  const party1 = await waitForMsg(c1.msgs, (m) => m.type === "duo_party_updated" && m.party && m.party.members.length === 2);
  const party2 = await waitForMsg(c2.msgs, (m) => m.type === "duo_party_updated" && m.party && m.party.members.length === 2);
  assert.equal(party1.party.code, party2.party.code);
  console.log("[PASS] 5. Duo party invite + join synced:", party1.party.code);

  // 6. Leader starts Ranqueada Duo -> both receive match_start with same match_id & team_id
  c1.ws.send(JSON.stringify({ type: "duo_start_ranked" }));
  const ms1 = await waitForMsg(c1.msgs, (m) => m.type === "match_start" && m.mode === "Ranqueada Duo");
  const ms2 = await waitForMsg(c2.msgs, (m) => m.type === "match_start" && m.mode === "Ranqueada Duo");
  assert.equal(ms1.match_id, ms2.match_id);
  assert.equal(ms1.team_id, ms2.team_id);
  assert.equal(ms1.players.length, 2);
  console.log("[PASS] 6. Ranqueada Duo match_start synced with team_id:", ms1.team_id);

  // 7. No friendly fire between Duo teammates!
  c1.ws.send(JSON.stringify({ type: "player_hit", target_id: p2Id, damage: 35, weapon_name: "AR-24 Neo" }));
  const ffBlocked = await waitForMsg(c1.msgs, (m) => m.type === "friendly_fire_blocked" && m.target_id === p2Id);
  assert.equal(ffBlocked.target_id, p2Id);
  console.log("[PASS] 7. Friendly fire blocked between Duo teammates");

  // Cleanup friend & sockets
  c1.ws.send(JSON.stringify({ type: "friend_remove", friendId: p2Id }));
  await new Promise((r) => setTimeout(r, 120));
  c1.ws.close();
  c2.ws.close();
  console.log("ALL V11 FRIENDS + DUO RANKED TESTS PASSED!");
}

run().catch((err) => {
  console.error("TEST FAILED:", err);
  process.exit(1);
});
