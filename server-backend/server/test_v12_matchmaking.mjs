import assert from "node:assert/strict";
import { WebSocket } from "ws";

const PORT = Number(process.env.TEST_PORT || 3000);
const BASE = `http://127.0.0.1:${PORT}`;
const WS_URL = `ws://127.0.0.1:${PORT}/ws`;

function openWs(playerId, name) {
  return new Promise((resolve, reject) => {
    const ws = new WebSocket(WS_URL);
    const msgs = [];
    ws.on("message", (raw) => {
      try { msgs.push(JSON.parse(raw.toString())); } catch {}
    });
    ws.on("open", () => {
      ws.send(JSON.stringify({ type: "hello", playerId, name, char_id: "char_ayla" }));
      resolve({ ws, msgs });
    });
    ws.on("error", reject);
  });
}

async function waitForMsg(client, pred, timeoutMs = 6000) {
  const start = Date.now();
  while (Date.now() - start < timeoutMs) {
    const found = client.msgs.find(pred);
    if (found) return found;
    await new Promise((r) => setTimeout(r, 40));
  }
  throw new Error("Timed out waiting for WS message");
}

async function run() {
  // 1. Verify health & version
  const h = await fetch(`${BASE}/api/health`).then((r) => r.json());
  assert.equal(h.ok, true);
  assert.equal(h.maintenance?.active, false);

  const v = await fetch(`${BASE}/api/version`).then((r) => r.json());
  assert.equal(v.ok, true);
  assert.equal(v.version, "0.12.0");

  // 2. Test 5 concurrent players joining matchmaking -> early start into EXACT same matchId!
  const clients = [];
  for (let i = 1; i <= 5; i++) {
    clients.push(await openWs(`mm_test_p${i}`, `Jogador_${i}`));
  }
  await new Promise((r) => setTimeout(r, 150));

  for (let i = 0; i < 5; i++) {
    clients[i].ws.send(JSON.stringify({ type: "matchmaking_join", mode: "solo_ranked", nickname: `Jogador_${i + 1}` }));
  }

  const foundMsgs = await Promise.all(clients.map((c) => waitForMsg(c, (m) => m.type === "matchmaking_found")));
  const matchIds = new Set(foundMsgs.map((m) => m.matchId));
  assert.equal(matchIds.size, 1, "All 5 players must land in the exact same matchId!");
  assert.equal(foundMsgs[0].human_count, 5, "Match must report 5 human players!");
  assert.equal(foundMsgs[0].map, "ilha_verde");

  // 3. Test HTTP join + cancel
  const jRes = await fetch(`${BASE}/api/matchmaking/join`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ playerId: "mm_http_cancel", nickname: "Cancelador", mode: "duo_ranked" }),
  }).then((r) => r.json());
  assert.equal(jRes.ok, true);
  assert.equal(jRes.inQueue, true);

  const cRes = await fetch(`${BASE}/api/matchmaking/cancel`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ playerId: "mm_http_cancel" }),
  }).then((r) => r.json());
  assert.equal(cRes.ok, true);
  assert.equal(cRes.cancelled, true);

  for (const c of clients) c.ws.close();
  console.log("ALL_MATCHMAKING_TESTS_PASSED (5 concurrent players -> shared matchId:", [...matchIds][0], ")");
}

run().catch((e) => {
  console.error("MATCHMAKING TEST FAILED:", e);
  process.exit(1);
});
