import * as THREE from "/vendor/three/three.module.min.js";
import { SKINS, WEAPONS, getWeaponById } from "./config.js";
import { SausageCharacter } from "./character3d.js";
import { NeoIslandWorld, getTerrainHeight, ISLAND_RADIUS } from "./world3d.js";
import { audio } from "./audio.js";

const BOT_NAMES = [
  "SalsichaTurbo", "MiniNinja", "PaoComOvo", "AstroBala", "SamuraiBR",
  "CiberLobo", "PirataZika", "NeoSniper", "KetchupPro", "Mostarda99",
  "BalaDoce", "TiroCerto", "Salsichinha", "CapitaoSol", "FuriaNeon",
  "ReiDaIlha", "Churrasco3D", "MestreGoma"
];

export class NeoRoyaleGame {
  constructor(canvas, state, net, uiHooks) {
    this.canvas = canvas;
    this.state = state;
    this.net = net;
    this.ui = uiHooks;

    this.mode = "lobby"; // lobby | match | ended
    this.matchMode = "ranked"; // ranked | quick | room | tournament
    this.matchId = null;
    this.tournamentId = null;

    this.renderer = new THREE.WebGLRenderer({
      canvas,
      antialias: state.settings.quality !== "baixo",
      powerPreference: "high-performance",
      preserveDrawingBuffer: true,
    });
    this.renderer.setSize(window.innerWidth, window.innerHeight);
    this.renderer.shadowMap.enabled = state.settings.quality !== "baixo";
    this.renderer.shadowMap.type = THREE.PCFSoftShadowMap;
    this.renderer.toneMapping = THREE.ACESFilmicToneMapping;
    this.renderer.toneMappingExposure = 1.08;

    this.scene = new THREE.Scene();
    this.camera = new THREE.PerspectiveCamera(
      state.settings.fov || 70,
      window.innerWidth / window.innerHeight,
      0.15,
      360
    );

    // Bright sunny cartoon lighting
    const hemi = new THREE.HemisphereLight(0xbbeeff, 0x4ade80, 0.95);
    this.scene.add(hemi);

    this.sun = new THREE.DirectionalLight(0xfff7d6, 1.35);
    this.sun.position.set(55, 85, 45);
    this.sun.castShadow = true;
    this.sun.shadow.mapSize.set(1024, 1024);
    this.sun.shadow.camera.near = 10;
    this.sun.shadow.camera.far = 220;
    const d = 85;
    this.sun.shadow.camera.left = -d;
    this.sun.shadow.camera.right = d;
    this.sun.shadow.camera.top = d;
    this.sun.shadow.camera.bottom = -d;
    this.scene.add(this.sun);

    this.world = new NeoIslandWorld(this.scene);

    // Lobby showcase character on a vibrant pedestal near plaza
    this.lobbyPedestal = new THREE.Group();
    const pedBase = new THREE.Mesh(
      new THREE.CylinderGeometry(1.55, 1.85, 0.45, 16),
      new THREE.MeshStandardMaterial({ color: 0x1e293b, roughness: 0.4, flatShading: true })
    );
    pedBase.receiveShadow = true;
    this.lobbyPedestal.add(pedBase);
    const pedRing = new THREE.Mesh(
      new THREE.TorusGeometry(1.62, 0.08, 8, 24),
      new THREE.MeshStandardMaterial({ color: 0x22d3ee, emissive: 0x22d3ee, emissiveIntensity: 0.7 })
    );
    pedRing.rotation.x = Math.PI / 2;
    pedRing.position.y = 0.22;
    this.lobbyPedestal.add(pedRing);

    const pedY = getTerrainHeight(0, 14);
    this.lobbyPedestal.position.set(0, pedY + 0.22, 14);
    this.scene.add(this.lobbyPedestal);

    this.lobbyChar = new SausageCharacter(state.skin, "rifle");
    this.lobbyChar.root.position.set(0, 0.22, 0);
    this.lobbyPedestal.add(this.lobbyChar.root);
    this.lobbyOrbitYaw = 0.35;
    this.lobbyDragging = false;
    this.lobbyLastX = 0;

    // Gameplay entities
    this.playerChar = null;
    this.player = null;
    this.bots = [];
    this.remotePlayers = new Map();
    this.tracers = [];
    this.particles = [];

    // Safe zone state
    this.zone = {
      phase: 1,
      timer: 35,
      shrinking: false,
      cx: 0,
      cz: 0,
      radius: 108,
      nextCx: 0,
      nextCz: 0,
      nextRadius: 70,
      damagePerSec: 3,
      dmgAccum: 0,
    };

    // Controls state
    this.keys = {};
    this.mouseDown = false;
    this.aiming = false;
    this.lookingDrag = false;
    this.lastLookX = 0;
    this.lastLookY = 0;
    this.joyInput = { x: 0, y: 0 };
    this.touchFire = false;
    this.netSyncAccum = 0;
    this.matchStartTime = 0;
    this.totalMatchPlayers = 16;

    this.applySettings();
    this._bindEvents();
    this._bindNetworkEvents();

    this.clock = new THREE.Clock();
    this.elapsed = 0;
    this._loop();
  }

  applySettings() {
    const s = this.state.settings;
    const dpr = s.quality === "alto" ? Math.min(window.devicePixelRatio || 1, 2) : s.quality === "medio" ? 1.25 : 0.85;
    this.renderer.setPixelRatio(dpr);
    this.renderer.shadowMap.enabled = s.quality !== "baixo";
    this.sun.castShadow = s.quality !== "baixo";
    this.camera.fov = Number(s.fov) || 70;
    this.camera.updateProjectionMatrix();
    audio.setVolumes(s.sfxVolume, s.musicVolume);
  }

  setLobbySkin(skinId) {
    this.lobbyChar.setSkin(skinId);
  }

  _bindEvents() {
    window.addEventListener("resize", () => {
      this.camera.aspect = window.innerWidth / window.innerHeight;
      this.camera.updateProjectionMatrix();
      this.renderer.setSize(window.innerWidth, window.innerHeight);
    });

    window.addEventListener("keydown", (e) => {
      if (this.mode !== "match") return;
      if (e.target && (e.target.tagName === "INPUT" || e.target.tagName === "SELECT")) return;
      this.keys[e.code] = true;
      if (e.code === "Space") this.triggerJump();
      if (e.code === "KeyC" || e.code === "ShiftLeft") this.toggleCrouch();
      if (e.code === "KeyR") this.triggerReload();
      if (e.code === "KeyQ") this.useHeal("bandage");
      if (e.code === "KeyE") this.useHeal("shield");
      if (e.code === "Digit1") this.selectWeapon(0);
      if (e.code === "Digit2") this.selectWeapon(1);
      if (e.code === "Digit3") this.selectWeapon(2);
      if (e.code === "Digit4") this.selectWeapon(3);
      if (e.code === "Digit5") this.selectWeapon(4);
    });

    window.addEventListener("keyup", (e) => {
      this.keys[e.code] = false;
    });

    this.canvas.addEventListener("pointerdown", (e) => {
      audio.ensure();
      if (this.mode === "lobby") {
        this.lobbyDragging = true;
        this.lobbyLastX = e.clientX;
        return;
      }
      if (this.mode !== "match") return;
      if (e.button === 2) {
        this.aiming = true;
        return;
      }
      if (e.pointerType === "mouse") {
        if (document.pointerLockElement === this.canvas) {
          if (e.button === 0) this.mouseDown = true;
        } else {
          // Allow click-drag look + fire cleanly even without pointer lock
          if (e.button === 0) {
            this.lookingDrag = true;
            this.lastLookX = e.clientX;
            this.lastLookY = e.clientY;
            this.mouseDown = true;
          }
        }
      } else {
        // Touch right half = drag to look
        this.lookingDrag = true;
        this.lastLookX = e.clientX;
        this.lastLookY = e.clientY;
      }
    });

    window.addEventListener("pointermove", (e) => {
      if (this.mode === "lobby" && this.lobbyDragging) {
        const dx = e.clientX - this.lobbyLastX;
        this.lobbyLastX = e.clientX;
        this.lobbyOrbitYaw += dx * 0.01;
        return;
      }
      if (this.mode !== "match" || !this.player) return;
      const sens = 0.0038 * (Number(this.state.settings.sensitivity) || 1);
      if (document.pointerLockElement === this.canvas) {
        this.player.yaw -= e.movementX * sens;
        this.player.pitch = THREE.MathUtils.clamp(this.player.pitch - e.movementY * sens, -0.65, 0.72);
      } else if (this.lookingDrag) {
        const dx = e.clientX - this.lastLookX;
        const dy = e.clientY - this.lastLookY;
        this.lastLookX = e.clientX;
        this.lastLookY = e.clientY;
        this.player.yaw -= dx * sens * 1.45;
        this.player.pitch = THREE.MathUtils.clamp(this.player.pitch - dy * sens * 1.25, -0.65, 0.72);
      }
    });

    window.addEventListener("pointerup", (e) => {
      this.lobbyDragging = false;
      this.lookingDrag = false;
      if (e.button === 0) this.mouseDown = false;
      if (e.button === 2) this.aiming = false;
    });

    this.canvas.addEventListener("contextmenu", (e) => e.preventDefault());
  }

  _bindNetworkEvents() {
    this.net.on("match_players", (msg) => {
      if (this.mode !== "match") return;
      for (const p of msg.players || []) this._upsertRemotePlayer(p);
    });
    this.net.on("player_joined", (msg) => {
      if (this.mode !== "match" || !msg.player) return;
      this._upsertRemotePlayer(msg.player);
    });
    this.net.on("player_state", (msg) => {
      if (this.mode !== "match" || !msg.player) return;
      this._upsertRemotePlayer(msg.player);
    });
    this.net.on("player_left", (msg) => {
      this._removeRemotePlayer(msg.playerId);
    });
    this.net.on("player_shoot", (msg) => {
      if (this.mode !== "match" || !msg.origin || !msg.end) return;
      const w = getWeaponById(msg.weapon);
      this._spawnTracer(
        new THREE.Vector3(msg.origin.x, msg.origin.y, msg.origin.z),
        new THREE.Vector3(msg.end.x, msg.end.y, msg.end.z),
        w.tracerColor
      );
      const rp = this.remotePlayers.get(msg.playerId);
      if (rp) rp.char.triggerShoot();
    });
    this.net.on("player_hit", (msg) => {
      if (this.mode !== "match" || !this.player || !this.player.alive) return;
      if (msg.targetId === this.state.playerId) {
        this._damagePlayer(msg.damage || 12, msg.attackerName || "Jogador", msg.weapon || "rifle");
      }
    });
    this.net.on("player_elim", (msg) => {
      if (this.mode !== "match") return;
      this.ui.addKillFeed(msg.killerName, msg.victimName, msg.weapon);
    });
  }

  _upsertRemotePlayer(p) {
    if (!p || p.playerId === this.state.playerId) return;
    let rp = this.remotePlayers.get(p.playerId);
    if (!rp) {
      const char = new SausageCharacter(p.skin || "recruta", p.weapon || "rifle");
      char.root.position.set(p.x || 0, p.y || 2, p.z || 0);
      this.scene.add(char.root);
      rp = {
        id: p.playerId,
        name: p.name || "Jogador",
        skin: p.skin || "recruta",
        char,
        targetPos: new THREE.Vector3(p.x || 0, p.y || 2, p.z || 0),
        targetYaw: p.yaw || 0,
        anim: p.anim || "idle",
        hp: p.hp ?? 100,
        shield: p.shield ?? 50,
        alive: p.alive !== false,
      };
      this.remotePlayers.set(p.playerId, rp);
    } else {
      rp.targetPos.set(p.x || 0, p.y || 2, p.z || 0);
      rp.targetYaw = p.yaw || 0;
      rp.anim = p.anim || "idle";
      rp.hp = p.hp ?? rp.hp;
      rp.shield = p.shield ?? rp.shield;
      rp.alive = p.alive !== false;
      rp.char.root.visible = rp.alive;
      if (p.skin && p.skin !== rp.skin) {
        rp.skin = p.skin;
        rp.char.setSkin(p.skin);
      }
      if (p.weapon && p.weapon !== rp.char.weaponId) {
        rp.char.setWeapon(p.weapon);
      }
    }
  }

  _removeRemotePlayer(id) {
    const rp = this.remotePlayers.get(id);
    if (rp) {
      this.scene.remove(rp.char.root);
      this.remotePlayers.delete(id);
    }
  }

  startMatch({ mode = "ranked", matchId = null, tournamentId = null, botCount = 15 } = {}) {
    this.cleanupMatch();
    this.mode = "match";
    this.matchMode = mode;
    this.matchId = matchId || (mode + "-" + Date.now().toString(36));
    this.tournamentId = tournamentId || null;
    this.matchStartTime = performance.now();

    this.lobbyPedestal.visible = false;

    // Spawn player on guaranteed clear open ground facing Torre Neo
    let sx = 0;
    let sz = 34;
    for (let attempt = 0; attempt < 30; attempt++) {
      const spawnAngle = Math.random() * Math.PI * 2;
      const spawnRad = 30 + Math.random() * 32;
      const cx = Math.cos(spawnAngle) * spawnRad;
      const cz = Math.sin(spawnAngle) * spawnRad;
      if (!this.world._tooCloseToCollider(cx, cz, 7.5)) {
        sx = cx;
        sz = cz;
        break;
      }
    }
    const sy = getTerrainHeight(sx, sz);

    this.playerChar = new SausageCharacter(this.state.skin, "rifle");
    this.playerChar.root.position.set(sx, sy, sz);
    this.scene.add(this.playerChar.root);

    const weaponsState = WEAPONS.map((w) => ({
      id: w.id,
      ammo: w.magSize,
      reserve: w.magSize * 4,
    }));

    this.player = {
      x: sx,
      y: sy,
      z: sz,
      vy: 0,
      yaw: Math.atan2(sx, sz), // face toward Torre Neo
      pitch: 0.12,
      grounded: true,
      crouching: false,
      hp: 100,
      maxHp: 100,
      shield: 50,
      maxShield: 100,
      bandages: 3,
      shieldPots: 2,
      alive: true,
      weaponIdx: 2, // Start with Rifle de Assalto
      weapons: weaponsState,
      fireCooldown: 0,
      reloadTimer: 0,
      kills: 0,
      damageDealt: 0,
      anim: "idle",
    };

    // Reset Safe Zone
    this.zone = {
      phase: 1,
      timer: 32,
      shrinking: false,
      cx: 0,
      cz: 0,
      radius: 106,
      nextCx: (Math.random() - 0.5) * 32,
      nextCz: (Math.random() - 0.5) * 32,
      nextRadius: 68,
      damagePerSec: 3,
      dmgAccum: 0,
    };
    this.world.updateSafeZoneVisual(this.zone.cx, this.zone.cz, this.zone.radius, this.zone.nextCx, this.zone.nextCz, this.zone.nextRadius);

    // Spawn Cartoon AI Bots
    this.bots = [];
    for (let i = 0; i < botCount; i++) {
      const ang = (i / botCount) * Math.PI * 2 + Math.random() * 0.35;
      const rad = 24 + Math.random() * 68;
      const bx = Math.cos(ang) * rad;
      const bz = Math.sin(ang) * rad;
      const by = getTerrainHeight(bx, bz);
      const skin = SKINS[i % SKINS.length].id;
      const wep = WEAPONS[1 + (i % 4)].id;
      const char = new SausageCharacter(skin, wep);
      char.root.position.set(bx, by, bz);
      this.scene.add(char.root);
      this.bots.push({
        id: "bot-" + i,
        name: BOT_NAMES[i % BOT_NAMES.length],
        skin,
        weaponId: wep,
        char,
        x: bx,
        y: by,
        z: bz,
        yaw: Math.random() * Math.PI * 2,
        hp: 100,
        shield: 35,
        alive: true,
        moveAngle: Math.random() * Math.PI * 2,
        aiTimer: 1 + Math.random() * 2.5,
        fireCooldown: 0.8 + Math.random() * 1.4,
        anim: "run",
      });
    }

    this.totalMatchPlayers = botCount + 1;

    // Join WebSocket match room if connected
    this.net.send({
      type: "match_join",
      matchId: this.matchId,
      name: this.state.name,
      skin: this.state.skin,
      x: sx,
      y: sy,
      z: sz,
    });

    this.ui.onMatchStarted(this);
  }

  returnToLobby() {
    this.net.send({ type: "match_leave" });
    this.cleanupMatch();
    this.mode = "lobby";
    this.lobbyPedestal.visible = true;
    this.lobbyChar.setSkin(this.state.skin);
    if (document.pointerLockElement === this.canvas) {
      document.exitPointerLock?.();
    }
  }

  cleanupMatch() {
    if (this.playerChar) {
      this.scene.remove(this.playerChar.root);
      this.playerChar = null;
    }
    for (const b of this.bots) this.scene.remove(b.char.root);
    this.bots = [];
    for (const rp of this.remotePlayers.values()) this.scene.remove(rp.char.root);
    this.remotePlayers.clear();
    for (const t of this.tracers) this.scene.remove(t.mesh);
    this.tracers = [];
    for (const pt of this.particles) this.scene.remove(pt.mesh);
    this.particles = [];
    this.keys = {};
    this.mouseDown = false;
    this.touchFire = false;
    this.aiming = false;
    this.joyInput = { x: 0, y: 0 };
  }

  // Player actions (callable by keyboard & mobile buttons)
  selectWeapon(idx) {
    if (!this.player || !this.player.alive) return;
    if (idx < 0 || idx >= WEAPONS.length) return;
    this.player.weaponIdx = idx;
    this.player.reloadTimer = 0;
    this.playerChar.setWeapon(WEAPONS[idx].id);
    audio.playClick();
    this.ui.updateHud(this);
  }

  triggerJump() {
    if (!this.player || !this.player.alive) return;
    if (this.player.grounded) {
      this.player.vy = 9.2;
      this.player.grounded = false;
      this.player.crouching = false;
      audio.playJump();
    }
  }

  toggleCrouch() {
    if (!this.player || !this.player.alive) return;
    this.player.crouching = !this.player.crouching;
  }

  toggleAim() {
    this.aiming = !this.aiming;
  }

  triggerReload() {
    if (!this.player || !this.player.alive) return;
    const wDef = WEAPONS[this.player.weaponIdx];
    const ws = this.player.weapons[this.player.weaponIdx];
    if (this.player.reloadTimer > 0 || ws.ammo >= wDef.magSize || ws.reserve <= 0) return;
    this.player.reloadTimer = wDef.reloadTime;
    audio.playReload();
  }

  useHeal(kind) {
    if (!this.player || !this.player.alive) return;
    if (kind === "bandage") {
      if (this.player.bandages <= 0 || this.player.hp >= this.player.maxHp) return;
      this.player.bandages--;
      this.player.hp = Math.min(this.player.maxHp, this.player.hp + 35);
      audio.playHeal();
      this.ui.toast("Bandagem usada (+35 Vida)");
    } else if (kind === "shield") {
      if (this.player.shieldPots <= 0 || this.player.shield >= this.player.maxShield) return;
      this.player.shieldPots--;
      this.player.shield = Math.min(this.player.maxShield, this.player.shield + 50);
      audio.playHeal();
      this.ui.toast("Poção de Escudo (+50 Escudo)");
    }
    this.ui.updateHud(this);
  }

  _tryShootPlayer() {
    const p = this.player;
    if (!p || !p.alive || p.fireCooldown > 0 || p.reloadTimer > 0) return;
    const wDef = WEAPONS[p.weaponIdx];
    const ws = p.weapons[p.weaponIdx];
    if (ws.ammo <= 0) {
      this.triggerReload();
      return;
    }

    ws.ammo--;
    p.fireCooldown = wDef.fireRate;
    this.playerChar.triggerShoot();
    audio.playShoot(wDef.id);

    const origin = this.playerChar.getMuzzleWorldPosition(new THREE.Vector3());
    // Compute aim direction from camera center
    const camDir = new THREE.Vector3(0, 0, -1).applyQuaternion(this.camera.quaternion).normalize();
    const targetPoint = this.camera.position.clone().addScaledVector(camDir, wDef.range);
    const baseDir = targetPoint.sub(origin).normalize();

    for (let pel = 0; pel < wDef.pellets; pel++) {
      const spread = this.aiming ? wDef.spread * 0.45 : wDef.spread;
      const dir = baseDir.clone();
      dir.x += (Math.random() - 0.5) * spread;
      dir.y += (Math.random() - 0.5) * spread;
      dir.z += (Math.random() - 0.5) * spread;
      dir.normalize();

      const hit = this._raycastCombat(origin, dir, wDef.range, "player");
      const endPos = hit ? hit.point : origin.clone().addScaledVector(dir, wDef.range);
      this._spawnTracer(origin, endPos, wDef.tracerColor);

      if (pel === 0) {
        this.net.send({
          type: "player_shoot",
          origin: { x: origin.x, y: origin.y, z: origin.z },
          end: { x: endPos.x, y: endPos.y, z: endPos.z },
          weapon: wDef.id,
        });
      }

      if (hit) {
        this._spawnHitParticles(hit.point, hit.entity ? 0xffe066 : 0xffffff);
        if (hit.bot) {
          this._damageBot(hit.bot, wDef.damage, this.state.name, true, wDef.shortName);
          this.ui.showHitmarker();
          this._showDamageAt3D(hit.point, wDef.damage);
          audio.playHit();
        } else if (hit.remote) {
          p.damageDealt += wDef.damage;
          this.ui.showHitmarker();
          this._showDamageAt3D(hit.point, wDef.damage);
          audio.playHit();
          this.net.send({
            type: "player_hit",
            targetId: hit.remote.id,
            damage: wDef.damage,
            weapon: wDef.id,
          });
        }
      }
    }

    if (!wDef.auto) {
      this.mouseDown = false;
    }
  }

  _raycastCombat(origin, dir, maxDist, shooterId) {
    let bestDist = maxDist;
    let bestHit = null;

    // Check world colliders (fast analytical AABB slab check)
    for (const c of this.world.colliders) {
      const dist = this._intersectRayBox(origin, dir, c.x - c.hw, -5, c.z - c.hd, c.x + c.hw, c.maxY, c.z + c.hd);
      if (dist !== null && dist > 0.2 && dist < bestDist) {
        bestDist = dist;
        bestHit = { dist, point: origin.clone().addScaledVector(dir, dist), entity: false };
      }
    }

    // Check Bots
    for (const b of this.bots) {
      if (!b.alive || b.id === shooterId) continue;
      const dist = this._intersectRaySphere(origin, dir, b.x, b.y + 1.15, b.z, 0.85);
      if (dist !== null && dist < bestDist) {
        bestDist = dist;
        bestHit = { dist, point: origin.clone().addScaledVector(dir, dist), entity: true, bot: b };
      }
    }

    // Check Remote Human Players
    for (const rp of this.remotePlayers.values()) {
      if (!rp.alive || rp.id === shooterId) continue;
      const pos = rp.char.root.position;
      const dist = this._intersectRaySphere(origin, dir, pos.x, pos.y + 1.15, pos.z, 0.85);
      if (dist !== null && dist < bestDist) {
        bestDist = dist;
        bestHit = { dist, point: origin.clone().addScaledVector(dir, dist), entity: true, remote: rp };
      }
    }

    // Check Local Player if shot by bot
    if (shooterId !== "player" && this.player && this.player.alive) {
      const dist = this._intersectRaySphere(origin, dir, this.player.x, this.player.y + 1.1, this.player.z, 0.78);
      if (dist !== null && dist < bestDist) {
        bestDist = dist;
        bestHit = { dist, point: origin.clone().addScaledVector(dir, dist), entity: true, localPlayer: true };
      }
    }

    return bestHit;
  }

  _intersectRaySphere(o, d, cx, cy, cz, r) {
    const ocx = o.x - cx;
    const ocy = o.y - cy;
    const ocz = o.z - cz;
    const b = ocx * d.x + ocy * d.y + ocz * d.z;
    const c = ocx * ocx + ocy * ocy + ocz * ocz - r * r;
    const disc = b * b - c;
    if (disc < 0) return null;
    const t = -b - Math.sqrt(disc);
    return t > 0 ? t : null;
  }

  _intersectRayBox(o, d, minX, minY, minZ, maxX, maxY, maxZ) {
    let tmin = -Infinity;
    let tmax = Infinity;
    const axes = [
      [o.x, d.x, minX, maxX],
      [o.y, d.y, minY, maxY],
      [o.z, d.z, minZ, maxZ],
    ];
    for (const [orig, dir, mn, mx] of axes) {
      if (Math.abs(dir) < 1e-6) {
        if (orig < mn || orig > mx) return null;
      } else {
        let t1 = (mn - orig) / dir;
        let t2 = (mx - orig) / dir;
        if (t1 > t2) [t1, t2] = [t2, t1];
        tmin = Math.max(tmin, t1);
        tmax = Math.min(tmax, t2);
        if (tmin > tmax) return null;
      }
    }
    return tmin > 0 ? tmin : null;
  }

  _damageBot(bot, dmg, attackerName, isLocalPlayer, weaponName) {
    if (!bot.alive) return;
    if (isLocalPlayer && this.player) this.player.damageDealt += dmg;
    let rem = dmg;
    if (bot.shield > 0) {
      const absorbed = Math.min(bot.shield, rem);
      bot.shield -= absorbed;
      rem -= absorbed;
    }
    bot.hp -= rem;
    if (bot.hp <= 0) {
      bot.alive = false;
      bot.char.root.visible = false;
      this._spawnHitParticles(new THREE.Vector3(bot.x, bot.y + 1.1, bot.z), 0xff6b8b, 10);
      if (isLocalPlayer && this.player) {
        this.player.kills++;
        audio.playElim();
      }
      this.ui.addKillFeed(attackerName, bot.name, weaponName);
      this._checkVictory();
    }
  }

  _damagePlayer(dmg, attackerName, weaponName) {
    const p = this.player;
    if (!p || !p.alive) return;
    let rem = dmg;
    if (p.shield > 0) {
      const absorbed = Math.min(p.shield, rem);
      p.shield -= absorbed;
      rem -= absorbed;
    }
    p.hp = Math.max(0, p.hp - rem);
    this.ui.flashDamage();
    if (p.hp <= 0) {
      p.alive = false;
      const aliveNow = this.getAliveCount() + 1; // placement before dying
      this.ui.addKillFeed(attackerName, this.state.name, weaponName);
      this._finishMatch(aliveNow);
    }
  }

  getAliveCount() {
    let count = this.player && this.player.alive ? 1 : 0;
    for (const b of this.bots) if (b.alive) count++;
    for (const rp of this.remotePlayers.values()) if (rp.alive) count++;
    return count;
  }

  _checkVictory() {
    if (this.mode !== "match" || !this.player || !this.player.alive) return;
    if (this.getAliveCount() <= 1) {
      this._finishMatch(1);
    }
  }

  _finishMatch(placement) {
    if (this.mode === "ended") return;
    this.mode = "ended";
    if (placement === 1) audio.playVictory();
    const survivalSec = Math.round((performance.now() - this.matchStartTime) / 1000);
    this.ui.onMatchEnded({
      placement,
      totalPlayers: this.totalMatchPlayers,
      kills: this.player?.kills || 0,
      damage: Math.round(this.player?.damageDealt || 0),
      survivalSec,
      mode: this.matchMode,
      tournamentId: this.tournamentId,
    });
  }

  _spawnTracer(start, end, colorHex) {
    const geo = new THREE.BufferGeometry().setFromPoints([start, end]);
    const mat = new THREE.LineBasicMaterial({ color: colorHex, transparent: true, opacity: 0.9 });
    const line = new THREE.Line(geo, mat);
    this.scene.add(line);
    this.tracers.push({ mesh: line, life: 0.09 });
  }

  _spawnHitParticles(pos, colorHex, count = 5) {
    const geo = new THREE.BoxGeometry(0.18, 0.18, 0.18);
    const mat = new THREE.MeshBasicMaterial({ color: colorHex });
    for (let i = 0; i < count; i++) {
      const m = new THREE.Mesh(geo, mat);
      m.position.copy(pos);
      this.scene.add(m);
      this.particles.push({
        mesh: m,
        vel: new THREE.Vector3((Math.random() - 0.5) * 7, 2 + Math.random() * 5, (Math.random() - 0.5) * 7),
        life: 0.35 + Math.random() * 0.2,
      });
    }
  }

  _showDamageAt3D(worldPos, dmg) {
    const proj = worldPos.clone().project(this.camera);
    if (proj.z > 1) return;
    const sx = (proj.x * 0.5 + 0.5) * window.innerWidth;
    const sy = (-proj.y * 0.5 + 0.5) * window.innerHeight;
    this.ui.spawnDamageNumber(sx, sy, dmg);
  }

  _updateLobby(dt) {
    if (!this.lobbyDragging) this.lobbyOrbitYaw += dt * 0.35;
    this.lobbyChar.root.rotation.y = this.lobbyOrbitYaw;
    this.lobbyChar.update(dt, "idle");

    const base = this.lobbyPedestal.position;
    this.camera.position.set(base.x + 0.4, base.y + 2.0, base.z + 5.1);
    this.camera.lookAt(base.x - 0.35, base.y + 1.35, base.z);
  }

  _updateMatch(dt) {
    const p = this.player;
    if (!p) return;

    // 1. Player Movement
    if (p.alive) {
      let mx = this.joyInput.x;
      let mz = this.joyInput.y;
      if (this.keys["KeyW"] || this.keys["ArrowUp"]) mz -= 1;
      if (this.keys["KeyS"] || this.keys["ArrowDown"]) mz += 1;
      if (this.keys["KeyA"] || this.keys["ArrowLeft"]) mx -= 1;
      if (this.keys["KeyD"] || this.keys["ArrowRight"]) mx += 1;

      const mag = Math.hypot(mx, mz);
      const speed = p.crouching ? 5.2 : this.aiming ? 6.4 : 10.2;
      if (mag > 0.08) {
        mx /= Math.max(1, mag);
        mz /= Math.max(1, mag);
        const sinY = Math.sin(p.yaw);
        const cosY = Math.cos(p.yaw);
        // Forward is (-sinY, -cosY), right is (cosY, -sinY)
        const wx = mx * cosY + mz * sinY;
        const wz = -mx * sinY + mz * cosY;
        const resolved = this.world.resolveMovement(p.x + wx * speed * dt, p.z + wz * speed * dt);
        p.x = resolved.x;
        p.z = resolved.z;
      }

      // Gravity & terrain ground
      const groundY = getTerrainHeight(p.x, p.z);
      p.vy -= 24 * dt;
      p.y += p.vy * dt;
      if (p.y <= groundY) {
        p.y = groundY;
        p.vy = 0;
        p.grounded = true;
      } else {
        p.grounded = false;
      }

      // Reload & Fire
      if (p.fireCooldown > 0) p.fireCooldown -= dt;
      if (p.reloadTimer > 0) {
        p.reloadTimer -= dt;
        if (p.reloadTimer <= 0) {
          const wDef = WEAPONS[p.weaponIdx];
          const ws = p.weapons[p.weaponIdx];
          const need = wDef.magSize - ws.ammo;
          const take = Math.min(need, ws.reserve);
          ws.ammo += take;
          ws.reserve -= take;
        }
      }

      if (this.mouseDown || this.touchFire) {
        this._tryShootPlayer();
      }

      // Animation state
      if (!p.grounded) p.anim = "jump";
      else if (p.reloadTimer > 0) p.anim = "reload";
      else if (p.crouching) p.anim = "crouch";
      else if (mag > 0.12) p.anim = "run";
      else p.anim = "idle";

      this.playerChar.root.position.set(p.x, p.y, p.z);
      // Sausage character faces +Z in local space; forward is yaw + PI
      this.playerChar.root.rotation.y = p.yaw + Math.PI;
      this.playerChar.update(dt, p.anim);

      // Loot pickup check
      for (const lc of this.world.lootCrates) {
        if (!lc.active) continue;
        if (Math.hypot(p.x - lc.x, p.z - lc.z) < 2.3) {
          lc.active = false;
          lc.mesh.visible = false;
          lc.respawnTimer = 28;
          audio.playLoot();
          if (lc.kind === "shield") {
            p.shield = Math.min(p.maxShield, p.shield + 40);
            p.shieldPots++;
            this.ui.toast("Loot: +40 Escudo & Poção!");
          } else if (lc.kind === "medkit") {
            p.hp = Math.min(p.maxHp, p.hp + 35);
            p.bandages++;
            this.ui.toast("Loot: +35 Vida & Bandagem!");
          } else {
            for (const ws of p.weapons) ws.reserve += 30;
            this.ui.toast("Loot: Munição recarregada!");
          }
        }
      }

      // Third-person over-the-shoulder camera
      const targetFov = this.aiming ? Math.max(40, (this.state.settings.fov || 70) - 20) : (this.state.settings.fov || 70);
      this.camera.fov = THREE.MathUtils.lerp(this.camera.fov, targetFov, Math.min(1, dt * 10));
      this.camera.updateProjectionMatrix();

      const camDist = this.aiming ? 3.2 : 5.4;
      const shoulder = this.aiming ? 0.85 : 0.65;
      const sinY = Math.sin(p.yaw);
      const cosY = Math.cos(p.yaw);
      const camX = p.x + sinY * camDist + cosY * shoulder;
      const camZ = p.z + cosY * camDist - sinY * shoulder;
      const camY = Math.max(getTerrainHeight(camX, camZ) + 0.8, p.y + 2.15 + Math.sin(p.pitch) * 2.2);

      this.camera.position.lerp(new THREE.Vector3(camX, camY, camZ), Math.min(1, dt * 16));
      const lookX = p.x - sinY * 14;
      const lookY = p.y + 1.5 - Math.sin(p.pitch) * 9;
      const lookZ = p.z - cosY * 14;
      this.camera.lookAt(lookX, lookY, lookZ);
    } else if (this.mode === "ended") {
      this.playerChar?.update(dt, "victory");
    }

    // 2. Safe Zone Logic
    this._updateSafeZone(dt);

    // 3. AI Bots Update
    this._updateBots(dt);

    // 4. Remote Players Interpolation
    for (const rp of this.remotePlayers.values()) {
      rp.char.root.position.lerp(rp.targetPos, Math.min(1, dt * 12));
      rp.char.root.rotation.y = rp.targetYaw + Math.PI;
      rp.char.update(dt, rp.anim);
    }

    // 5. Network state sync (~12 Hz)
    this.netSyncAccum += dt;
    if (this.netSyncAccum >= 0.085 && p.alive) {
      this.netSyncAccum = 0;
      this.net.send({
        type: "player_state",
        x: p.x,
        y: p.y,
        z: p.z,
        yaw: p.yaw,
        anim: p.anim,
        weapon: WEAPONS[p.weaponIdx].id,
        skin: this.state.skin,
        hp: p.hp,
        shield: p.shield,
        alive: p.alive,
      });
    }

    this.ui.updateHud(this);
  }

  _updateSafeZone(dt) {
    const z = this.zone;
    z.timer -= dt;
    if (z.timer <= 0) {
      if (!z.shrinking) {
        z.shrinking = true;
        z.timer = 22;
        this.ui.toast("⚠ A Zona Segura está fechando!");
      } else {
        z.shrinking = false;
        z.phase++;
        z.cx = z.nextCx;
        z.cz = z.nextCz;
        z.radius = z.nextRadius;
        z.nextRadius = Math.max(12, z.radius * 0.58);
        z.nextCx = z.cx + (Math.random() - 0.5) * (z.radius - z.nextRadius) * 0.8;
        z.nextCz = z.cz + (Math.random() - 0.5) * (z.radius - z.nextRadius) * 0.8;
        z.timer = 24;
        z.damagePerSec = Math.min(14, 2 + z.phase * 2);
      }
    }

    if (z.shrinking) {
      const k = Math.min(1, dt * 0.08);
      z.cx = THREE.MathUtils.lerp(z.cx, z.nextCx, k);
      z.cz = THREE.MathUtils.lerp(z.cz, z.nextCz, k);
      z.radius = THREE.MathUtils.lerp(z.radius, z.nextRadius, k);
    }

    this.world.updateSafeZoneVisual(z.cx, z.cz, z.radius, z.nextCx, z.nextCz, z.nextRadius);

    // Damage player outside safe zone
    if (this.player && this.player.alive) {
      const dist = Math.hypot(this.player.x - z.cx, this.player.z - z.cz);
      const outside = dist > z.radius;
      this.ui.setZoneWarning(outside);
      if (outside) {
        z.dmgAccum += z.damagePerSec * dt;
        if (z.dmgAccum >= 2) {
          const d = Math.floor(z.dmgAccum);
          z.dmgAccum -= d;
          this._damagePlayer(d, "Zona Segura", "Tempestade");
        }
      }
    }
  }

  _updateBots(dt) {
    const z = this.zone;
    for (const b of this.bots) {
      if (!b.alive) continue;

      // Zone damage to bots
      const distZone = Math.hypot(b.x - z.cx, b.z - z.cz);
      if (distZone > z.radius) {
        b.hp -= z.damagePerSec * 0.65 * dt;
        if (b.hp <= 0) {
          this._damageBot(b, 99, "Zona Segura", false, "Tempestade");
          continue;
        }
      }

      // Find nearest target (player or another bot)
      let target = null;
      let bestDist = 42;
      if (this.player && this.player.alive) {
        const dp = Math.hypot(this.player.x - b.x, this.player.z - b.z);
        if (dp < bestDist) {
          bestDist = dp;
          target = { x: this.player.x, y: this.player.y, z: this.player.z, isPlayer: true };
        }
      }
      for (const other of this.bots) {
        if (!other.alive || other === b) continue;
        const db = Math.hypot(other.x - b.x, other.z - b.z);
        if (db < bestDist) {
          bestDist = db;
          target = { x: other.x, y: other.y, z: other.z, bot: other };
        }
      }

      b.aiTimer -= dt;
      if (distZone > z.radius - 8) {
        b.moveAngle = Math.atan2(z.cx - b.x, z.cz - b.z);
      } else if (b.aiTimer <= 0) {
        b.aiTimer = 1.6 + Math.random() * 2.4;
        if (target && bestDist > 18) {
          b.moveAngle = Math.atan2(target.x - b.x, target.z - b.z) + (Math.random() - 0.5) * 0.8;
        } else {
          b.moveAngle += (Math.random() - 0.5) * 2.2;
        }
      }

      const bSpeed = 6.2;
      const res = this.world.resolveMovement(b.x + Math.sin(b.moveAngle) * bSpeed * dt, b.z + Math.cos(b.moveAngle) * bSpeed * dt);
      b.x = res.x;
      b.z = res.z;
      b.y = getTerrainHeight(b.x, b.z);

      if (target) {
        b.yaw = Math.atan2(target.x - b.x, target.z - b.z);
        b.fireCooldown -= dt;
        if (b.fireCooldown <= 0 && bestDist < 36) {
          b.fireCooldown = 0.95 + Math.random() * 1.1;
          b.char.triggerShoot();
          const origin = b.char.getMuzzleWorldPosition(new THREE.Vector3());
          const dir = new THREE.Vector3(target.x - origin.x, target.y + 1.1 - origin.y, target.z - origin.z).normalize();
          dir.x += (Math.random() - 0.5) * 0.14;
          dir.y += (Math.random() - 0.5) * 0.08;
          dir.z += (Math.random() - 0.5) * 0.14;
          dir.normalize();
          const wDef = getWeaponById(b.weaponId);
          const hit = this._raycastCombat(origin, dir, 48, b.id);
          const endPos = hit ? hit.point : origin.clone().addScaledVector(dir, 45);
          this._spawnTracer(origin, endPos, wDef.tracerColor);
          if (hit?.localPlayer) {
            this._damagePlayer(Math.round(wDef.damage * 0.45), b.name, wDef.shortName);
          } else if (hit?.bot) {
            this._damageBot(hit.bot, Math.round(wDef.damage * 0.65), b.name, false, wDef.shortName);
          }
        }
      } else {
        b.yaw = b.moveAngle;
      }

      b.char.root.position.set(b.x, b.y, b.z);
      b.char.root.rotation.y = b.yaw;
      b.char.update(dt, "run");
    }
  }

  _updateEffects(dt) {
    for (let i = this.tracers.length - 1; i >= 0; i--) {
      const t = this.tracers[i];
      t.life -= dt;
      if (t.life <= 0) {
        this.scene.remove(t.mesh);
        t.mesh.geometry.dispose();
        this.tracers.splice(i, 1);
      }
    }
    for (let i = this.particles.length - 1; i >= 0; i--) {
      const pt = this.particles[i];
      pt.life -= dt;
      pt.vel.y -= 18 * dt;
      pt.mesh.position.addScaledVector(pt.vel, dt);
      pt.mesh.scale.setScalar(Math.max(0.01, pt.life * 2));
      if (pt.life <= 0) {
        this.scene.remove(pt.mesh);
        this.particles.splice(i, 1);
      }
    }
  }

  drawMinimap(canvas) {
    if (!canvas || !this.player) return;
    const ctx = canvas.getContext("2d");
    const w = canvas.width;
    const h = canvas.height;
    const cx = w / 2;
    const cy = h / 2;
    const scale = (w * 0.44) / ISLAND_RADIUS;

    ctx.clearRect(0, 0, w, h);
    // Ocean
    ctx.fillStyle = "#0369a1";
    ctx.fillRect(0, 0, w, h);

    // Island circle
    ctx.beginPath();
    ctx.arc(cx, cy, ISLAND_RADIUS * scale, 0, Math.PI * 2);
    ctx.fillStyle = "#4ade80";
    ctx.fill();
    ctx.lineWidth = 3;
    ctx.strokeStyle = "#fde68a";
    ctx.stroke();

    // Torre Neo center marker
    ctx.fillStyle = "#22d3ee";
    ctx.beginPath();
    ctx.arc(cx, cy, 4, 0, Math.PI * 2);
    ctx.fill();

    // Next safe zone (dashed white)
    ctx.save();
    ctx.setLineDash([4, 3]);
    ctx.beginPath();
    ctx.arc(cx + this.zone.nextCx * scale, cy + this.zone.nextCz * scale, this.zone.nextRadius * scale, 0, Math.PI * 2);
    ctx.strokeStyle = "rgba(255,255,255,0.85)";
    ctx.lineWidth = 1.5;
    ctx.stroke();
    ctx.restore();

    // Current safe zone (bright cyan)
    ctx.beginPath();
    ctx.arc(cx + this.zone.cx * scale, cy + this.zone.cz * scale, this.zone.radius * scale, 0, Math.PI * 2);
    ctx.strokeStyle = "#22d3ee";
    ctx.lineWidth = 2.2;
    ctx.stroke();

    // Nearby bots (red dots)
    ctx.fillStyle = "#f43f5e";
    for (const b of this.bots) {
      if (!b.alive) continue;
      if (Math.hypot(b.x - this.player.x, b.z - this.player.z) < 75) {
        ctx.beginPath();
        ctx.arc(cx + b.x * scale, cy + b.z * scale, 2.5, 0, Math.PI * 2);
        ctx.fill();
      }
    }

    // Remote human players (yellow dots)
    ctx.fillStyle = "#facc15";
    for (const rp of this.remotePlayers.values()) {
      if (!rp.alive) continue;
      const pos = rp.char.root.position;
      ctx.beginPath();
      ctx.arc(cx + pos.x * scale, cy + pos.z * scale, 3, 0, Math.PI * 2);
      ctx.fill();
    }

    // Local player arrow
    const px = cx + this.player.x * scale;
    const py = cy + this.player.z * scale;
    ctx.save();
    ctx.translate(px, py);
    ctx.rotate(-this.player.yaw);
    ctx.fillStyle = "#ffffff";
    ctx.beginPath();
    ctx.moveTo(0, -6);
    ctx.lineTo(4.5, 5);
    ctx.lineTo(0, 2.5);
    ctx.lineTo(-4.5, 5);
    ctx.closePath();
    ctx.fill();
    ctx.restore();
  }

  _loop() {
    requestAnimationFrame(() => this._loop());
    const dt = Math.min(0.05, this.clock.getDelta());
    this.elapsed += dt;
    this.world.update(dt, this.elapsed);
    this._updateEffects(dt);

    if (this.mode === "lobby") {
      this._updateLobby(dt);
    } else {
      this._updateMatch(dt);
    }
    this.renderer.render(this.scene, this.camera);
  }
}
