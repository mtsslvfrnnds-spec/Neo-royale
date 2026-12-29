import WebSocket from "ws";

const PORT = Number(process.env.TEST_PORT) || 3000;
const WS_URL = `ws://127.0.0.1:${PORT}/ws`;
const HTTP_URL = `http://127.0.0.1:${PORT}`;

function createClient(name) {
  return new Promise((resolve, reject) => {
    const ws = new WebSocket(WS_URL);
    const queue = [];
    const waiters = [];

    ws.on("message", (raw) => {
      const msg = JSON.parse(String(raw));
      const idx = waiters.findIndex((w) => w.pred(msg));
      if (idx >= 0) {
        const w = waiters.splice(idx, 1)[0];
        clearTimeout(w.timer);
        w.resolve(msg);
      } else {
        queue.push(msg);
      }
    });

    ws.on("open", () => {
      resolve({
        name,
        ws,
        send(obj) {
          ws.send(JSON.stringify(obj));
        },
        waitFor(type, pred = () => true, timeoutMs = 4000) {
          const fullPred = (m) => m.type === type && pred(m);
          const qIdx = queue.findIndex(fullPred);
          if (qIdx >= 0) return Promise.resolve(queue.splice(qIdx, 1)[0]);
          return new Promise((res, rej) => {
            const timer = setTimeout(() => rej(new Error(`[${name}] Timeout waiting for ${type}`)), timeoutMs);
            waiters.push({ pred: fullPred, resolve: res, timer });
          });
        },
        close() {
          ws.close();
        },
      });
    });

    ws.on("error", reject);
  });
}

function assert(cond, label) {
  if (!cond) throw new Error("ASSERT FAILED: " + label);
  console.log("  [OK]", label);
}

async function run() {
  console.log("=== Neo Royale v8 — Teste Automatizado Multiplayer (2 Clientes WebSocket) ===");

  // 1. Health check
  const hRes = await fetch(HTTP_URL + "/api/health");
  const hJson = await hRes.json();
  assert(hRes.status === 200 && hJson.ok === true, "GET /api/health responde 200 OK");

  // 2. Connect Host + Primo
  const host = await createClient("Host");
  const primo = await createClient("Primo");

  host.send({ type: "hello", player_id: "host_01", nickname: "ContaHost", char_id: "char_nyx", jetpack_skin: "jp_eclipse", weapon_skin: "wpn_eclipse" });
  const wHost = await host.waitFor("welcome");
  assert(wHost.player_id === "host_01", "Host autenticado com welcome");

  primo.send({ type: "hello", player_id: "primo_02", nickname: "PrimoLucas", char_id: "char_kira", jetpack_skin: "jp_neon", weapon_skin: "wpn_neon" });
  const wPrimo = await primo.waitFor("welcome");
  assert(wPrimo.player_id === "primo_02", "Primo autenticado com welcome");

  // 3. Host creates room
  host.send({ type: "create_room", name: "Sala dos Primos", mode: "Squad", max_players: 8, is_public: true, fill_bots: true });
  const created = await host.waitFor("room_state");
  const roomCode = created.room.code;
  assert(typeof roomCode === "string" && roomCode.startsWith("NR") && roomCode.length === 6, `Sala criada com código curto: ${roomCode}`);

  // 4. List rooms via WS & REST
  primo.send({ type: "list_rooms" });
  const listMsg = await primo.waitFor("rooms_list", (m) => m.rooms.some((r) => r.code === roomCode));
  assert(listMsg.rooms.some((r) => r.code === roomCode), "list_rooms WS mostra a sala criada");

  const restRooms = await (await fetch(HTTP_URL + "/api/rooms")).json();
  assert(restRooms.rooms.some((r) => r.code === roomCode), "GET /api/rooms REST mostra a sala criada");

  // 5. Primo joins room with lowercase + dash
  const formattedCode = roomCode.slice(0, 2).toLowerCase() + "-" + roomCode.slice(2).toLowerCase();
  primo.send({ type: "join_room", code: formattedCode });
  const [hostJoinState, primoJoinState] = await Promise.all([
    host.waitFor("room_state", (m) => m.room.players.length === 2),
    primo.waitFor("room_state", (m) => m.room.players.length === 2),
  ]);
  assert(hostJoinState.room.players.length === 2 && primoJoinState.room.players.length === 2, `Primo entrou via código '${formattedCode}' (2 jogadores na sala)`);

  // 6. Room chat
  primo.send({ type: "room_chat", text: "Bora cair no Lago Azul!" });
  const [chatH, chatP] = await Promise.all([
    host.waitFor("room_chat"),
    primo.waitFor("room_chat"),
  ]);
  assert(chatH.text === "Bora cair no Lago Azul!" && chatP.sender === "PrimoLucas", "Chat da sala entregue para todos");

  // 7. Primo sets ready
  primo.send({ type: "set_ready", ready: true });
  const readyState = await host.waitFor("room_state", (m) => m.room.players.find((p) => p.id === "primo_02")?.ready === true);
  assert(readyState.room.players.every((p) => p.ready), "Primo marcou Pronto ✓");

  // 8. Host starts match
  host.send({ type: "start_match" });
  const [startH, startP] = await Promise.all([
    host.waitFor("match_start"),
    primo.waitFor("match_start"),
  ]);
  assert(startH.match_seed === startP.match_seed && startH.players.length === 2, `Partida iniciada sincronizada (seed=${startH.match_seed})`);

  // 9. Exchange player_state
  host.send({
    type: "player_state",
    pos: [120.5, 18.2, -45.0],
    yaw: 1.57,
    anim: "Run_Fwd",
    char_id: "char_nyx",
    jetpack_skin: "jp_eclipse",
    weapon_id: "ar",
    holstered: false,
    hp: 100,
    shield: 50,
    is_flying: false,
  });
  const remoteFromHost = await primo.waitFor("remote_state");
  assert(remoteFromHost.player_id === "host_01" && Math.abs(remoteFromHost.pos[0] - 120.5) < 0.01 && remoteFromHost.anim === "Run_Fwd", "player_state -> remote_state sincronizado com precisão");

  // 10. Shoot + Hit -> Damage -> Elimination -> Match Winner
  host.send({ type: "player_shoot", origin: [120.5, 19.5, -45.0], dir: [0, 0, -1], weapon_id: "sniper", weapon_name: "Nova-X" });
  const shootEvt = await primo.waitFor("player_shoot");
  assert(shootEvt.shooter_id === "host_01" && shootEvt.weapon_id === "sniper", "player_shoot transmitido");

  // Hit 1: 80 damage (50 shield + 30 hp -> 70 hp, 0 shield)
  host.send({ type: "player_hit", target_id: "primo_02", damage: 80, is_headshot: true, weapon_name: "Nova-X", attacker_pos: [120.5, 18.2, -45.0] });
  const dmg1 = await primo.waitFor("player_damaged");
  assert(dmg1.new_shield === 0 && dmg1.new_hp === 70 && dmg1.is_headshot === true, "Hit 1 autoritativo: escudo 50->0, HP 100->70");

  // Hit 2: 80 damage -> eliminates primo -> host wins!
  host.send({ type: "player_hit", target_id: "primo_02", damage: 80, is_headshot: false, weapon_name: "Nova-X", attacker_pos: [120.5, 18.2, -45.0] });
  const [elimH, elimP, winH, winP] = await Promise.all([
    host.waitFor("player_eliminated"),
    primo.waitFor("player_eliminated"),
    host.waitFor("match_winner"),
    primo.waitFor("match_winner"),
  ]);
  assert(elimH.victim_id === "primo_02" && elimP.killer_id === "host_01", "player_eliminated recebido por todos");
  assert(winH.winner_id === "host_01" && winP.winner_name === "ContaHost", "match_winner declarado corretamente (ContaHost)");

  host.close();
  primo.close();
  console.log("=== ALL_MULTIPLAYER_TESTS_PASSED ===");
}

run().catch((err) => {
  console.error("TEST FAILED:", err);
  process.exit(1);
});
