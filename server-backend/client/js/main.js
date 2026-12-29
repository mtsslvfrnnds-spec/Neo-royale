import {
  SKINS,
  WEAPONS,
  RANK_TIERS,
  getTierInfo,
  loadLocalState,
  saveLocalState,
} from "./config.js";
import { audio } from "./audio.js";
import { NetworkClient } from "./network.js";
import { NeoRoyaleGame } from "./game.js";

const state = loadLocalState();
const net = new NetworkClient(state);

let leaderboardCache = [];
let roomsCache = [];
let tournamentsCache = [];
let selectedTourneyId = null;
let selectedPlayMode = "ranked";
let maintenanceActive = false;

const $ = (id) => document.getElementById(id);

function toast(msg) {
  const box = $("toastBox");
  const el = document.createElement("div");
  el.className = "toast";
  el.textContent = msg;
  box.appendChild(el);
  setTimeout(() => el.remove(), 3200);
}

function updateProfileUi() {
  $("nickInput").value = state.name;
  const { current, next, progress } = getTierInfo(state.rp || 0);
  $("topRankIcon").textContent = current.icon;
  $("topTierName").textContent = current.name;
  $("topTierName").style.color = current.color;
  $("topRpFill").style.width = Math.round(progress * 100) + "%";
  $("topRpLabel").textContent = next
    ? `${state.rp} RP • Próx: ${next.name} (${next.minRp})`
    : `${state.rp} RP • Patente Máxima!`;
  $("statWins").textContent = state.wins || 0;
  $("statKills").textContent = state.kills || 0;
  $("statMatches").textContent = state.matches || 0;
}

function renderTiersStrip() {
  $("tiersStrip").innerHTML = RANK_TIERS.map(
    (t) => `<div class="tier-pill" style="border-color:${t.color}55;color:${t.color}">${t.icon} ${t.name} (${t.minRp}+)</div>`
  ).join("");
}

function renderLeaderboard() {
  const body = $("leaderboardBody");
  const list = leaderboardCache.length
    ? leaderboardCache
    : [{ position: 1, id: state.playerId, name: state.name, rp: state.rp, wins: state.wins, kills: state.kills, tier: getTierInfo(state.rp).current }];
  body.innerHTML = list
    .map(
      (p) => `<tr class="${p.id === state.playerId ? "me" : ""}">
        <td>#${p.position}</td>
        <td>${escapeHtml(p.name)}</td>
        <td style="color:${p.tier?.color || "#fff"};font-weight:800">${escapeHtml(p.tier?.name || "Bronze")}</td>
        <td><strong>${p.rp}</strong></td>
        <td>${p.wins || 0}</td>
        <td>${p.kills || 0}</td>
      </tr>`
    )
    .join("");
}

function renderRooms() {
  const active = net.currentRoom;
  if (active) {
    $("activeRoomBox").classList.remove("hidden");
    $("roomsFormsWrap").classList.add("hidden");
    $("activeRoomCode").textContent = active.code;
    $("activeRoomName").textContent = `${active.name} (${active.players.length}/${active.maxPlayers})`;
    $("btnStartRoom").style.display = active.hostId === state.playerId ? "inline-block" : "none";
    $("activeRoomPlayers").innerHTML = active.players
      .map(
        (p) => `<div class="room-player-chip">${p.id === active.hostId ? "👑 " : "👤 "}${escapeHtml(p.name)}</div>`
      )
      .join("");
  } else {
    $("activeRoomBox").classList.add("hidden");
    $("roomsFormsWrap").classList.remove("hidden");
  }

  const listEl = $("publicRoomsList");
  if (!roomsCache.length) {
    listEl.innerHTML = `<div class="muted">Nenhuma sala pública aberta no momento. Crie a primeira!</div>`;
  } else {
    listEl.innerHTML = roomsCache
      .map(
        (r) => `<div class="list-item" data-room-code="${r.code}">
          <div>
            <strong>${escapeHtml(r.name)}</strong>
            <small>Código: ${r.code} • ${r.players.length}/${r.maxPlayers} jogadores</small>
          </div>
          <button class="btn-primary btn-join-pub" data-code="${r.code}">Entrar</button>
        </div>`
      )
      .join("");
    listEl.querySelectorAll(".btn-join-pub").forEach((btn) => {
      btn.addEventListener("click", (e) => {
        e.stopPropagation();
        joinRoomByCode(btn.dataset.code);
      });
    });
  }
}

function renderTournaments() {
  const listEl = $("tournamentsList");
  if (!tournamentsCache.length) {
    listEl.innerHTML = `<div class="muted">Nenhum campeonato ativo. Crie um novo!</div>`;
    return;
  }
  if (!selectedTourneyId || !tournamentsCache.some((t) => t.id === selectedTourneyId)) {
    selectedTourneyId = tournamentsCache[0].id;
  }

  listEl.innerHTML = tournamentsCache
    .map(
      (t) => `<div class="list-item ${t.id === selectedTourneyId ? "selected" : ""}" data-tid="${t.id}">
        <div>
          <strong>⚡ ${escapeHtml(t.name)}</strong>
          <small>Prêmio: +${t.prizeRp} RP • ${t.participants.length}/${t.maxPlayers} inscritos • por ${escapeHtml(t.creatorName)}</small>
        </div>
        <span class="tier-tag">${t.status.toUpperCase()}</span>
      </div>`
    )
    .join("");

  listEl.querySelectorAll(".list-item").forEach((item) => {
    item.addEventListener("click", () => {
      selectedTourneyId = item.dataset.tid;
      renderTournaments();
    });
  });

  const sel = tournamentsCache.find((t) => t.id === selectedTourneyId);
  if (sel) {
    $("tourneyDetailTitle").textContent = sel.name;
    $("tourneyDetailMeta").textContent = `Prêmio: +${sel.prizeRp} RP • ${sel.participants.length}/${sel.maxPlayers} jogadores inscritos`;
    const isReg = sel.participants.some((p) => p.id === state.playerId);
    $("tourneyDetailActions").innerHTML = isReg
      ? `<button class="btn-primary" id="btnLaunchTourney">🎮 Jogar Partida do Torneio</button>`
      : `<button class="btn-primary" id="btnRegTourney">✅ Inscrever-se</button>`;

    const regBtn = $("btnRegTourney");
    if (regBtn) {
      regBtn.addEventListener("click", async () => {
        try {
          await net.apiPost(`/api/tournaments/${encodeURIComponent(sel.id)}/register`, {
            playerId: state.playerId,
            name: state.name,
            skin: state.skin,
          });
          toast("Inscrição confirmada no campeonato!");
          await fetchTournaments();
        } catch (err) {
          // Local fallback registration if offline
          sel.participants.push({ id: state.playerId, name: state.name, skin: state.skin, points: 0, kills: 0, wins: 0 });
          renderTournaments();
          toast("Inscrito localmente (modo offline).");
        }
      });
    }

    const launchBtn = $("btnLaunchTourney");
    if (launchBtn) {
      launchBtn.addEventListener("click", () => {
        launchMatch({ mode: "tournament", tournamentId: sel.id, matchId: "tourney-" + sel.id });
      });
    }

    $("tourneyStandingsBody").innerHTML = sel.participants
      .map(
        (p, idx) => `<tr class="${p.id === state.playerId ? "me" : ""}">
          <td>#${idx + 1}</td>
          <td>${escapeHtml(p.name)}</td>
          <td><strong>${p.points}</strong></td>
          <td>${p.kills}</td>
          <td>${p.wins}</td>
        </tr>`
      )
      .join("");
  }
}

function renderSkins() {
  $("skinsGrid").innerHTML = SKINS.map(
    (s) => `<div class="skin-card ${s.id === state.skin ? "equipped" : ""}" data-skin="${s.id}">
      <div class="skin-swatch" style="background:linear-gradient(90deg, ${s.bodyColor}, ${s.suitColor}, ${s.accentColor})"></div>
      <div class="skin-name">${s.name}</div>
      <div class="skin-rarity" style="color:${s.rarityColor}">${s.rarity} ${s.id === state.skin ? "• EQUIPADA" : ""}</div>
      <div class="skin-desc">${s.desc}</div>
    </div>`
  ).join("");

  $("skinsGrid").querySelectorAll(".skin-card").forEach((card) => {
    card.addEventListener("click", () => {
      state.skin = card.dataset.skin;
      saveLocalState(state);
      game.setLobbySkin(state.skin);
      audio.playClick();
      renderSkins();
      net.send({ type: "hello", playerId: state.playerId, name: state.name, skin: state.skin });
      toast("Skin equipada: " + (SKINS.find((x) => x.id === state.skin)?.name || state.skin));
    });
  });
}

function renderWeaponBar(g) {
  const bar = $("weaponBar");
  if (!bar.children.length) {
    bar.innerHTML = WEAPONS.map(
      (w, idx) => `<button class="wep-slot" data-widx="${idx}"><div>[${w.slot}] ${w.shortName}</div></button>`
    ).join("");
    bar.querySelectorAll(".wep-slot").forEach((btn) => {
      btn.addEventListener("click", () => g.selectWeapon(Number(btn.dataset.widx)));
    });
  }
  const activeIdx = g.player?.weaponIdx ?? 2;
  bar.querySelectorAll(".wep-slot").forEach((btn) => {
    btn.classList.toggle("active", Number(btn.dataset.widx) === activeIdx);
  });
}

function syncSettingsInputs() {
  const s = state.settings;
  $("cfgQuality").value = s.quality;
  $("cfgControlMode").value = s.controlMode;
  $("cfgSens").value = s.sensitivity;
  $("cfgSensVal").textContent = Number(s.sensitivity).toFixed(1);
  $("cfgFov").value = s.fov;
  $("cfgFovVal").textContent = s.fov;
  $("cfgSfx").value = s.sfxVolume;
  $("cfgSfxVal").textContent = Math.round(s.sfxVolume * 100) + "%";
  $("cfgMusic").value = s.musicVolume;
  $("cfgMusicVal").textContent = Math.round(s.musicVolume * 100) + "%";
  $("cfgServerUrl").value = s.serverUrl;
}

function updateMobileControlsVisibility() {
  const mode = state.settings.controlMode;
  const isTouch = "ontouchstart" in window || navigator.maxTouchPoints > 0;
  const show = mode === "mobile" || (mode === "auto" && isTouch);
  $("mobileControls").classList.toggle("hidden", !show);
}

function escapeHtml(str) {
  return String(str || "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
}

// UI Hooks passed into NeoRoyaleGame
const uiHooks = {
  toast,
  onMatchStarted(g) {
    $("lobbyUi").classList.add("hidden");
    $("endOverlay").classList.add("hidden");
    $("hudUi").classList.remove("hidden");
    $("killFeed").innerHTML = "";
    updateMobileControlsVisibility();
    renderWeaponBar(g);
    this.updateHud(g);
  },
  updateHud(g) {
    const p = g.player;
    if (!p) return;
    $("hudAlive").textContent = g.getAliveCount();
    $("hudKills").textContent = p.kills;
    const mins = Math.floor(Math.max(0, g.zone.timer) / 60);
    const secs = Math.floor(Math.max(0, g.zone.timer) % 60);
    $("hudZoneLabel").textContent = g.zone.shrinking ? `FECHANDO ${g.zone.phase}` : `ZONA ${g.zone.phase}`;
    $("hudZoneTimer").textContent = `${String(mins).padStart(2, "0")}:${String(secs).padStart(2, "0")}`;

    $("hudHpFill").style.width = `${Math.max(0, (p.hp / p.maxHp) * 100)}%`;
    $("hudHpTxt").textContent = `❤️ ${Math.ceil(p.hp)}`;
    $("hudShieldFill").style.width = `${Math.max(0, (p.shield / p.maxShield) * 100)}%`;
    $("hudShieldTxt").textContent = `🛡️ ${Math.ceil(p.shield)}`;
    $("hudBandages").textContent = p.bandages;
    $("hudShieldPots").textContent = p.shieldPots;

    const ws = p.weapons[p.weaponIdx];
    $("hudAmmo").textContent = p.reloadTimer > 0 ? "RECARREGANDO..." : `${ws.ammo} / ${ws.reserve}`;
    renderWeaponBar(g);
    g.drawMinimap($("minimapCanvas"));
  },
  showHitmarker() {
    const hm = $("hitmarker");
    hm.classList.add("show");
    clearTimeout(hm._t);
    hm._t = setTimeout(() => hm.classList.remove("show"), 130);
  },
  spawnDamageNumber(x, y, dmg) {
    const el = document.createElement("div");
    el.className = "dmg-num";
    el.textContent = "-" + dmg;
    el.style.left = x + "px";
    el.style.top = y + "px";
    $("damageNumbersLayer").appendChild(el);
    setTimeout(() => el.remove(), 680);
  },
  addKillFeed(killer, victim, weapon) {
    const el = document.createElement("div");
    el.className = "kill-item";
    el.textContent = `${killer} [${weapon}] ➔ ${victim}`;
    const feed = $("killFeed");
    feed.prepend(el);
    while (feed.children.length > 4) feed.lastChild.remove();
    setTimeout(() => el.remove(), 6000);
  },
  flashDamage() {
    const v = $("damageVignette");
    v.classList.add("flash");
    clearTimeout(v._t);
    v._t = setTimeout(() => v.classList.remove("flash"), 220);
  },
  setZoneWarning(outside) {
    $("zoneBanner").classList.toggle("hidden", !outside);
  },
  async onMatchEnded(summary) {
    $("endOverlay").classList.remove("hidden");
    $("endBadge").textContent = summary.placement === 1 ? "🏆 VITÓRIA ROYALE!" : "💥 ELIMINADO!";
    $("endTitle").textContent = `#${summary.placement} de ${summary.totalPlayers} Jogadores`;
    $("endKills").textContent = summary.kills;
    $("endDamage").textContent = summary.damage;
    $("endSurvival").textContent = summary.survivalSec + "s";

    // Compute local fallback RP first, then sync with server
    let rpDelta = (summary.placement === 1 ? 95 : summary.placement <= 3 ? 52 : 12) + summary.kills * 14;
    let tourneyNote = "";
    try {
      const res = await net.apiPost("/api/match/result", {
        playerId: state.playerId,
        name: state.name,
        skin: state.skin,
        ...summary,
      });
      rpDelta = res.rpDelta;
      if (res.player) {
        state.rp = res.player.rp;
        state.wins = res.player.wins;
        state.kills = res.player.kills;
        state.matches = res.player.matches;
      }
      if (res.tournamentUpdate) {
        tourneyNote = `⚡ Torneio: +${res.tournamentUpdate.pointsEarned} pts (Posição #${res.tournamentUpdate.standing})`;
      }
    } catch {
      state.rp = Math.max(0, (state.rp || 0) + rpDelta);
      state.kills = (state.kills || 0) + summary.kills;
      state.matches = (state.matches || 0) + 1;
      if (summary.placement === 1) state.wins = (state.wins || 0) + 1;
    }

    saveLocalState(state);
    updateProfileUi();
    $("endRpDelta").textContent = (rpDelta >= 0 ? "+" : "") + rpDelta + " RP";
    if (tourneyNote) {
      $("endTourneyNote").textContent = tourneyNote;
      $("endTourneyNote").classList.remove("hidden");
    } else {
      $("endTourneyNote").classList.add("hidden");
    }
  },
};

const game = new NeoRoyaleGame($("gameCanvas"), state, net, uiHooks);


function applyMaintenanceState(m) {
  if (!m) return;
  maintenanceActive = Boolean(m.active);
  const overlay = $("maintenanceOverlay");
  if (maintenanceActive) {
    $("maintTitle").textContent = m.title || "Jogo em Manutenção";
    $("maintMessage").textContent = m.message || "Estamos aplicando uma atualização no Neo Royale. Voltamos já!";
    if (m.estimatedReturn && m.estimatedReturn.trim()) {
      $("maintEta").textContent = m.estimatedReturn.trim();
      $("maintEtaWrap").classList.remove("hidden");
    } else {
      $("maintEtaWrap").classList.add("hidden");
    }
    overlay.classList.remove("hidden");
    if (game && game.mode !== "lobby") {
      game.returnToLobby();
      $("hudUi").classList.add("hidden");
      $("endOverlay").classList.add("hidden");
      $("lobbyUi").classList.remove("hidden");
    }
  } else {
    overlay.classList.add("hidden");
  }
}

async function checkServerStatus(showFeedback = false) {
  try {
    const data = await net.apiGet("/api/status");
    if (data && data.maintenance) {
      applyMaintenanceState(data.maintenance);
      if (showFeedback) {
        toast(data.maintenance.active ? "O jogo ainda está em manutenção." : "Servidor liberado! Bom jogo!");
      }
    }
  } catch {
    if (showFeedback) toast("Não foi possível consultar o servidor agora.");
  }
}

function launchMatch(opts) {
  if (maintenanceActive) { toast('Jogo em manutenção no momento.'); return; }
  audio.ensure();
  audio.startMusic();
  game.startMatch(opts);
}

// Fetch helpers
async function fetchLeaderboard() {
  try {
    const data = await net.apiGet("/api/leaderboard");
    leaderboardCache = data.leaderboard || [];
    renderLeaderboard();
  } catch {
    renderLeaderboard();
  }
}

async function fetchRooms() {
  try {
    const data = await net.apiGet("/api/rooms");
    roomsCache = data.rooms || [];
    renderRooms();
  } catch {
    renderRooms();
  }
}

async function fetchTournaments() {
  try {
    const data = await net.apiGet("/api/tournaments");
    tournamentsCache = data.tournaments || [];
    renderTournaments();
  } catch {
    renderTournaments();
  }
}

function joinRoomByCode(code) {
  const clean = String(code || "").trim().toUpperCase();
  if (!clean) return toast("Digite o código da sala.");
  if (net.connected) {
    net.send({ type: "room_join", code: clean, name: state.name, skin: state.skin });
  } else {
    toast("Servidor offline — conecte o servidor para entrar em salas online.");
  }
}

// Network event listeners
net.on("status", ({ connected }) => {
  $("serverDot").className = "dot " + (connected ? "online" : "offline");
  $("serverStatusText").textContent = connected ? `Online (${net.onlinePlayers})` : "Modo Offline (Bots)";
});
net.on("online_count", ({ onlinePlayers }) => {
  if (net.connected) $("serverStatusText").textContent = `Online (${onlinePlayers})`;
});
net.on("maintenance", (msg) => applyMaintenanceState(msg.maintenance));
net.on("welcome", (msg) => {
  if (msg.maintenance) applyMaintenanceState(msg.maintenance);
  if (msg.profile) {
    state.rp = msg.profile.rp;
    state.wins = msg.profile.wins;
    state.kills = msg.profile.kills;
    state.matches = msg.profile.matches;
    saveLocalState(state);
    updateProfileUi();
  }
  if (msg.leaderboard) { leaderboardCache = msg.leaderboard; renderLeaderboard(); }
  if (msg.rooms) { roomsCache = msg.rooms; renderRooms(); }
  if (msg.tournaments) { tournamentsCache = msg.tournaments; renderTournaments(); }
  $("serverStatusText").textContent = `Online (${msg.onlinePlayers || 1})`;
});
net.on("leaderboard_update", (msg) => {
  leaderboardCache = msg.leaderboard || [];
  renderLeaderboard();
});
net.on("room_list", (msg) => {
  roomsCache = msg.rooms || [];
  renderRooms();
});
net.on("room_joined", (msg) => {
  renderRooms();
  toast("Entrou na sala " + msg.room.code);
});
net.on("room_update", () => renderRooms());
net.on("room_left", () => renderRooms());
net.on("tournaments_update", (msg) => {
  tournamentsCache = msg.tournaments || [];
  renderTournaments();
});
net.on("match_start", (msg) => {
  toast("Partida da sala iniciada!");
  launchMatch({ mode: "room", matchId: msg.matchId, botCount: 12 });
});
net.on("error", (msg) => toast("⚠ " + (msg.message || "Erro no servidor")));

// Navigation tabs
document.querySelectorAll(".nav-btn").forEach((btn) => {
  btn.addEventListener("click", () => {
    audio.playClick();
    const tab = btn.dataset.tab;
    document.querySelectorAll(".nav-btn").forEach((b) => b.classList.toggle("active", b === btn));
    document.querySelectorAll(".tab-panel").forEach((p) => p.classList.toggle("active", p.id === "tab-" + tab));
    if (tab === "ranqueada") fetchLeaderboard();
    if (tab === "salas") fetchRooms();
    if (tab === "torneios") fetchTournaments();
  });
});

// Mode selector
document.querySelectorAll(".mode-chip").forEach((chip) => {
  chip.addEventListener("click", () => {
    selectedPlayMode = chip.dataset.mode;
    document.querySelectorAll(".mode-chip").forEach((c) => c.classList.toggle("active", c === chip));
    audio.playClick();
  });
});

// Nickname edit
$("nickInput").addEventListener("change", () => {
  const val = $("nickInput").value.trim().slice(0, 18);
  if (val) {
    state.name = val;
    saveLocalState(state);
    net.send({ type: "hello", playerId: state.playerId, name: state.name, skin: state.skin });
    toast("Apelido salvo: " + state.name);
  }
});

// Main Play button
$("btnPlayNow").addEventListener("click", () => {
  launchMatch({ mode: selectedPlayMode, botCount: 15 });
});

// Ranked refresh
$("btnRefreshRank").addEventListener("click", fetchLeaderboard);

// Rooms controls
$("btnRefreshRooms").addEventListener("click", fetchRooms);
$("btnCreateRoom").addEventListener("click", () => {
  const name = $("roomNameInput").value.trim() || `Sala de ${state.name}`;
  const maxPlayers = Number($("roomMaxSelect").value) || 12;
  const isPrivate = $("roomPrivateCheck").checked;
  if (net.connected) {
    net.send({ type: "room_create", name, maxPlayers, isPrivate, hostName: state.name, hostSkin: state.skin });
  } else {
    toast("Servidor offline — inicie o servidor Node.js para criar salas online.");
  }
});
$("btnJoinByCode").addEventListener("click", () => joinRoomByCode($("joinCodeInput").value));
$("btnLeaveRoom").addEventListener("click", () => net.send({ type: "room_leave" }));
$("btnStartRoom").addEventListener("click", () => net.send({ type: "room_start" }));
$("btnCopyRoomCode").addEventListener("click", () => {
  const code = $("activeRoomCode").textContent;
  navigator.clipboard?.writeText(code).catch(() => {});
  toast("Código copiado: " + code);
});

// Tournaments controls
$("btnToggleNewTourney").addEventListener("click", () => {
  $("newTourneyForm").classList.toggle("hidden");
});
$("btnCreateTourney").addEventListener("click", async () => {
  const name = $("tourneyNameInput").value.trim() || "Campeonato Ilha Neo";
  const prizeRp = Number($("tourneyPrizeInput").value) || 500;
  const maxPlayers = Number($("tourneyMaxSelect").value) || 16;
  try {
    await net.apiPost("/api/tournaments", {
      name,
      prizeRp,
      maxPlayers,
      creatorId: state.playerId,
      creatorName: state.name,
      creatorSkin: state.skin,
    });
    $("newTourneyForm").classList.add("hidden");
    $("tourneyNameInput").value = "";
    toast("Campeonato publicado!");
    await fetchTournaments();
  } catch (err) {
    toast("Erro ao criar torneio: " + err.message);
  }
});

// Settings controls
$("cfgSens").addEventListener("input", () => ($("cfgSensVal").textContent = Number($("cfgSens").value).toFixed(1)));
$("cfgFov").addEventListener("input", () => ($("cfgFovVal").textContent = $("cfgFov").value));
$("cfgSfx").addEventListener("input", () => ($("cfgSfxVal").textContent = Math.round($("cfgSfx").value * 100) + "%"));
$("cfgMusic").addEventListener("input", () => ($("cfgMusicVal").textContent = Math.round($("cfgMusic").value * 100) + "%"));

$("btnSaveConfig").addEventListener("click", () => {
  state.settings.quality = $("cfgQuality").value;
  state.settings.controlMode = $("cfgControlMode").value;
  state.settings.sensitivity = Number($("cfgSens").value);
  state.settings.fov = Number($("cfgFov").value);
  state.settings.sfxVolume = Number($("cfgSfx").value);
  state.settings.musicVolume = Number($("cfgMusic").value);
  state.settings.serverUrl = $("cfgServerUrl").value.trim();
  saveLocalState(state);
  game.applySettings();
  updateMobileControlsVisibility();
  toast("Configurações salvas!");
});

$("btnTestServer").addEventListener("click", async () => {
  state.settings.serverUrl = $("cfgServerUrl").value.trim();
  saveLocalState(state);
  try {
    const h = await net.apiGet("/api/health");
    toast(`Servidor OK! v${h.version} • ${h.onlinePlayers} online`);
    net.connect();
  } catch {
    toast("Não foi possível alcançar o servidor nessa URL.");
  }
});

// HUD & End buttons
$("btnUseBandage").addEventListener("click", () => game.useHeal("bandage"));
$("btnUseShield").addEventListener("click", () => game.useHeal("shield"));
$("btnExitMatch").addEventListener("click", () => {
  game.returnToLobby();
  $("hudUi").classList.add("hidden");
  $("endOverlay").classList.add("hidden");
  $("lobbyUi").classList.remove("hidden");
});
$("btnBackLobby").addEventListener("click", () => {
  game.returnToLobby();
  $("hudUi").classList.add("hidden");
  $("endOverlay").classList.add("hidden");
  $("lobbyUi").classList.remove("hidden");
});
$("btnPlayAgain").addEventListener("click", () => {
  launchMatch({ mode: game.matchMode, tournamentId: game.tournamentId, botCount: 15 });
});

// Mobile Virtual Joystick & Touch Buttons
const joyZone = $("joystickZone");
const joyKnob = $("joystickKnob");
let joyActiveId = null;
let joyCenter = { x: 0, y: 0 };

joyZone.addEventListener("pointerdown", (e) => {
  joyActiveId = e.pointerId;
  joyZone.setPointerCapture(e.pointerId);
  const rect = joyZone.getBoundingClientRect();
  joyCenter = { x: rect.left + rect.width / 2, y: rect.top + rect.height / 2 };
  updateJoy(e.clientX, e.clientY);
});
joyZone.addEventListener("pointermove", (e) => {
  if (e.pointerId !== joyActiveId) return;
  updateJoy(e.clientX, e.clientY);
});
joyZone.addEventListener("pointerup", (e) => {
  if (e.pointerId !== joyActiveId) return;
  joyActiveId = null;
  game.joyInput = { x: 0, y: 0 };
  joyKnob.style.transform = "translate(0, 0)";
});
function updateJoy(cx, cy) {
  const maxR = 44;
  let dx = cx - joyCenter.x;
  let dy = cy - joyCenter.y;
  const dist = Math.hypot(dx, dy);
  if (dist > maxR) {
    dx = (dx / dist) * maxR;
    dy = (dy / dist) * maxR;
  }
  joyKnob.style.transform = `translate(${dx}px, ${dy}px)`;
  game.joyInput = { x: dx / maxR, y: dy / maxR };
}

$("tbtnFire").addEventListener("pointerdown", () => (game.touchFire = true));
$("tbtnFire").addEventListener("pointerup", () => (game.touchFire = false));
$("tbtnFire").addEventListener("pointercancel", () => (game.touchFire = false));
$("tbtnAim").addEventListener("click", () => game.toggleAim());
$("tbtnJump").addEventListener("click", () => game.triggerJump());
$("tbtnCrouch").addEventListener("click", () => game.toggleCrouch());
$("tbtnReload").addEventListener("click", () => game.triggerReload());

$("btnCheckMaint").addEventListener("click", () => checkServerStatus(true));

// Init
checkServerStatus(false);
updateProfileUi();
renderTiersStrip();
renderSkins();
syncSettingsInputs();
net.connect();
fetchLeaderboard();
fetchRooms();
fetchTournaments();
