import * as THREE from "/vendor/three/three.module.min.js";

export const ISLAND_RADIUS = 112;

export function getTerrainHeight(x, z) {
  const dist = Math.hypot(x, z);
  if (dist > ISLAND_RADIUS + 8) return -3.5;

  // Flat central plaza for Torre Neo
  const plazaBlend = Math.min(1, Math.max(0, (dist - 16) / 14));
  const hills =
    (Math.sin(x * 0.045) * Math.cos(z * 0.045) * 3.2 +
      Math.sin(x * 0.09 + 1.1) * 1.3 +
      Math.cos(z * 0.08 - 0.6) * 1.4) *
    plazaBlend;

  // Gentle slope down into the beach & ocean
  const edge = Math.max(0, (dist - (ISLAND_RADIUS - 22)) / 24);
  const shoreDrop = edge * edge * 5.8;

  return Math.max(-3.2, 1.8 + hills - shoreDrop);
}

export class NeoIslandWorld {
  constructor(scene) {
    this.scene = scene;
    this.colliders = []; // { x, z, hw, hd, maxY }
    this.clouds = [];
    this.lootCrates = [];
    this.towerRings = [];
    this.ocean = null;
    this.safeZoneMesh = null;
    this.nextZoneRing = null;

    this._buildSkyAndOcean();
    this._buildTerrain();
    this._buildTorreNeo();
    this._buildHousesAndCover();
    this._buildNature();
    this._buildLootCrates();
    this._buildSafeZone();
  }

  _buildSkyAndOcean() {
    this.scene.background = new THREE.Color(0x63d7ff);
    this.scene.fog = new THREE.Fog(0x7be0ff, 115, 290);

    // Bright cartoon ocean
    const oceanGeo = new THREE.PlaneGeometry(750, 750, 20, 20);
    oceanGeo.rotateX(-Math.PI / 2);
    const oceanMat = new THREE.MeshStandardMaterial({
      color: 0x0ea5e9,
      roughness: 0.25,
      metalness: 0.1,
      flatShading: true,
    });
    this.ocean = new THREE.Mesh(oceanGeo, oceanMat);
    this.ocean.position.y = -0.7;
    this.scene.add(this.ocean);

    // Puffy cartoon clouds
    const cloudMat = new THREE.MeshStandardMaterial({ color: 0xffffff, roughness: 0.9, flatShading: true });
    for (let i = 0; i < 16; i++) {
      const cg = new THREE.Group();
      const puffs = 3 + (i % 3);
      for (let p = 0; p < puffs; p++) {
        const m = new THREE.Mesh(new THREE.IcosahedronGeometry(4.2 + (p % 2) * 1.8, 1), cloudMat);
        m.position.set((p - 1) * 4.5, (p % 2) * 1.4, ((p * 7) % 3) * 1.5);
        m.scale.set(1.2, 0.72, 1.0);
        cg.add(m);
      }
      const angle = (i / 16) * Math.PI * 2;
      const rad = 55 + (i % 4) * 34;
      cg.position.set(Math.cos(angle) * rad, 42 + (i % 3) * 8, Math.sin(angle) * rad);
      cg.userData.speed = 0.7 + (i % 4) * 0.25;
      this.scene.add(cg);
      this.clouds.push(cg);
    }
  }

  _buildTerrain() {
    const size = 256;
    const segs = 68;
    const geo = new THREE.PlaneGeometry(size, size, segs, segs);
    geo.rotateX(-Math.PI / 2);

    const pos = geo.attributes.position;
    const colors = [];
    const c = new THREE.Color();

    for (let i = 0; i < pos.count; i++) {
      const x = pos.getX(i);
      const z = pos.getZ(i);
      const y = getTerrainHeight(x, z);
      pos.setY(i, y);

      const dist = Math.hypot(x, z);
      if (dist < 17) {
        c.setHex(0xdbeafe); // Plaza concrete light
      } else if (y < 0.35) {
        c.setHex(0xfde68a); // Cartoon sandy beach
      } else if (y > 4.2) {
        c.setHex(0x22c55e); // Rich hill green
      } else {
        c.setHex(0x4ade80); // Bright Sausage Man grass green
      }
      colors.push(c.r, c.g, c.b);
    }

    geo.setAttribute("color", new THREE.Float32BufferAttribute(colors, 3));
    geo.computeVertexNormals();

    const terrainMat = new THREE.MeshStandardMaterial({
      vertexColors: true,
      roughness: 0.82,
      metalness: 0.02,
      flatShading: true,
    });
    const terrain = new THREE.Mesh(geo, terrainMat);
    terrain.receiveShadow = true;
    this.scene.add(terrain);
  }

  _buildTorreNeo() {
    const baseH = getTerrainHeight(0, 0);
    const group = new THREE.Group();
    group.position.set(0, baseH, 0);

    // Base platform
    const pad = new THREE.Mesh(
      new THREE.CylinderGeometry(11, 13, 0.7, 12),
      new THREE.MeshStandardMaterial({ color: 0x334155, roughness: 0.5, flatShading: true })
    );
    pad.position.y = 0.35;
    pad.receiveShadow = true;
    group.add(pad);

    // Central futuristic column
    const col = new THREE.Mesh(
      new THREE.CylinderGeometry(2.6, 3.6, 20, 8),
      new THREE.MeshStandardMaterial({ color: 0xf8fafc, roughness: 0.35, metalness: 0.15, flatShading: true })
    );
    col.position.y = 10;
    col.castShadow = true;
    group.add(col);
    this.colliders.push({ x: 0, z: 0, hw: 3.4, hd: 3.4, maxY: baseH + 20 });

    // Glowing spinning neon rings
    const ringColors = [0x22d3ee, 0xf472b6, 0xfacc15];
    ringColors.forEach((hex, idx) => {
      const ring = new THREE.Mesh(
        new THREE.TorusGeometry(4.6 + idx * 0.9, 0.32, 6, 16),
        new THREE.MeshStandardMaterial({ color: hex, emissive: hex, emissiveIntensity: 0.65, roughness: 0.25 })
      );
      ring.rotation.x = Math.PI / 2;
      ring.position.y = 7 + idx * 4.5;
      group.add(ring);
      this.towerRings.push(ring);
    });

    // Top crystal beacon
    const crystal = new THREE.Mesh(
      new THREE.OctahedronGeometry(2.4, 0),
      new THREE.MeshStandardMaterial({ color: 0x22d3ee, emissive: 0x06b6d4, emissiveIntensity: 0.85, flatShading: true })
    );
    crystal.position.y = 22.8;
    group.add(crystal);
    this.towerRings.push(crystal);

    this.scene.add(group);
  }

  _buildHousesAndCover() {
    const houseSpecs = [
      { x: 34, z: 24, w: 9, d: 8, h: 5.5, wall: 0xfff7ed, roof: 0xf97316 },
      { x: -38, z: 28, w: 10, d: 8, h: 5.8, wall: 0xf0f9ff, roof: 0x3b82f6 },
      { x: 42, z: -32, w: 9, d: 9, h: 5.2, wall: 0xfefce8, roof: 0xeab308 },
      { x: -34, z: -36, w: 10, d: 7, h: 5.6, wall: 0xfdf2f8, roof: 0xec4899 },
      { x: 64, z: 6, w: 8, d: 8, h: 5.0, wall: 0xecfdf5, roof: 0x10b981 },
      { x: -64, z: -6, w: 8, d: 9, h: 5.2, wall: 0xf5f3ff, roof: 0x8b5cf6 },
      { x: 8, z: 62, w: 10, d: 7, h: 5.2, wall: 0xfff1f2, roof: 0xf43f5e },
      { x: -10, z: -62, w: 9, d: 8, h: 5.4, wall: 0xecfeff, roof: 0x06b6d4 },
    ];

    const winMat = new THREE.MeshStandardMaterial({ color: 0x38bdf8, emissive: 0x0284c7, emissiveIntensity: 0.25, roughness: 0.2 });
    const doorMat = new THREE.MeshStandardMaterial({ color: 0x78350f, roughness: 0.7 });

    for (const s of houseSpecs) {
      const y = getTerrainHeight(s.x, s.z);
      const hg = new THREE.Group();
      hg.position.set(s.x, y, s.z);

      const wall = new THREE.Mesh(
        new THREE.BoxGeometry(s.w, s.h, s.d),
        new THREE.MeshStandardMaterial({ color: s.wall, roughness: 0.6, flatShading: true })
      );
      wall.position.y = s.h / 2 - 0.4;
      wall.castShadow = true;
      wall.receiveShadow = true;
      hg.add(wall);

      const roof = new THREE.Mesh(
        new THREE.ConeGeometry(Math.max(s.w, s.d) * 0.78, 3.4, 4),
        new THREE.MeshStandardMaterial({ color: s.roof, roughness: 0.45, flatShading: true })
      );
      roof.rotation.y = Math.PI / 4;
      roof.position.y = s.h + 1.1;
      roof.castShadow = true;
      hg.add(roof);

      const door = new THREE.Mesh(new THREE.BoxGeometry(1.7, 2.7, 0.2), doorMat);
      door.position.set(0, 1.0, s.d / 2 + 0.05);
      hg.add(door);

      for (const sx of [-1, 1]) {
        const win = new THREE.Mesh(new THREE.BoxGeometry(1.4, 1.4, 0.2), winMat);
        win.position.set(sx * (s.w * 0.28), 2.8, s.d / 2 + 0.06);
        hg.add(win);
      }

      this.scene.add(hg);
      this.colliders.push({ x: s.x, z: s.z, hw: s.w / 2 + 0.35, hd: s.d / 2 + 0.35, maxY: y + s.h });
    }

    // Colorful bridges / walkways & tactical low-poly cover walls
    const coverMat = new THREE.MeshStandardMaterial({ color: 0xf59e0b, roughness: 0.5, flatShading: true });
    const bridgeMat = new THREE.MeshStandardMaterial({ color: 0xd97706, roughness: 0.65, flatShading: true });

    const bridges = [
      { x: 20, z: 0, rot: 0 },
      { x: -20, z: 0, rot: 0 },
    ];
    for (const b of bridges) {
      const y = getTerrainHeight(b.x, b.z);
      const deck = new THREE.Mesh(new THREE.BoxGeometry(10, 0.5, 4.2), bridgeMat);
      deck.position.set(b.x, y + 0.35, b.z);
      deck.receiveShadow = true;
      this.scene.add(deck);
    }

    // Tactical cover crates around the map
    for (let i = 0; i < 18; i++) {
      const ang = (i / 18) * Math.PI * 2 + 0.2;
      const rad = 22 + (i % 3) * 24;
      const x = Math.cos(ang) * rad;
      const z = Math.sin(ang) * rad;
      if (this._tooCloseToCollider(x, z, 5)) continue;
      const y = getTerrainHeight(x, z);
      const box = new THREE.Mesh(new THREE.BoxGeometry(2.6, 2.0, 2.6), coverMat);
      box.position.set(x, y + 0.85, z);
      box.castShadow = true;
      box.receiveShadow = true;
      this.scene.add(box);
      this.colliders.push({ x, z, hw: 1.55, hd: 1.55, maxY: y + 2.0 });
    }
  }

  _buildNature() {
    const trunkMat = new THREE.MeshStandardMaterial({ color: 0x92400e, roughness: 0.8, flatShading: true });
    const leafColors = [0x16a34a, 0x22c55e, 0x15803d, 0x10b981];
    const rockMat = new THREE.MeshStandardMaterial({ color: 0x94a3b8, roughness: 0.75, flatShading: true });

    // Deterministic pseudo-random placement
    let seed = 4217;
    const rand = () => {
      seed = (seed * 16807) % 2147483647;
      return (seed - 1) / 2147483646;
    };

    for (let i = 0; i < 52; i++) {
      const ang = rand() * Math.PI * 2;
      const rad = 18 + rand() * (ISLAND_RADIUS - 32);
      const x = Math.cos(ang) * rad;
      const z = Math.sin(ang) * rad;
      if (this._tooCloseToCollider(x, z, 4.5)) continue;
      const y = getTerrainHeight(x, z);
      if (y < 0.6) continue;

      const tree = new THREE.Group();
      tree.position.set(x, y, z);
      const scale = 0.85 + rand() * 0.55;
      tree.scale.setScalar(scale);

      const trunk = new THREE.Mesh(new THREE.CylinderGeometry(0.35, 0.5, 2.8, 6), trunkMat);
      trunk.position.y = 1.3;
      trunk.castShadow = true;
      tree.add(trunk);

      const leafMat = new THREE.MeshStandardMaterial({
        color: leafColors[i % leafColors.length],
        roughness: 0.65,
        flatShading: true,
      });
      const cone1 = new THREE.Mesh(new THREE.ConeGeometry(2.1, 3.0, 7), leafMat);
      cone1.position.y = 3.4;
      cone1.castShadow = true;
      tree.add(cone1);
      const cone2 = new THREE.Mesh(new THREE.ConeGeometry(1.5, 2.4, 7), leafMat);
      cone2.position.y = 5.1;
      cone2.castShadow = true;
      tree.add(cone2);

      this.scene.add(tree);
      this.colliders.push({ x, z, hw: 0.7 * scale, hd: 0.7 * scale, maxY: y + 4 * scale });
    }

    for (let i = 0; i < 24; i++) {
      const ang = rand() * Math.PI * 2;
      const rad = 15 + rand() * (ISLAND_RADIUS - 20);
      const x = Math.cos(ang) * rad;
      const z = Math.sin(ang) * rad;
      if (this._tooCloseToCollider(x, z, 3.5)) continue;
      const y = getTerrainHeight(x, z);
      if (y < -0.2) continue;

      const r = 1.1 + rand() * 1.3;
      const rock = new THREE.Mesh(new THREE.DodecahedronGeometry(r, 0), rockMat);
      rock.position.set(x, y + r * 0.45, z);
      rock.scale.set(1.2, 0.78, 1.0);
      rock.rotation.set(rand(), rand(), rand());
      rock.castShadow = true;
      rock.receiveShadow = true;
      this.scene.add(rock);
      this.colliders.push({ x, z, hw: r * 0.9, hd: r * 0.9, maxY: y + r });
    }
  }

  _buildLootCrates() {
    const types = [
      { kind: "weapon", label: "Caixa de Armas", color: 0xfacc15 },
      { kind: "shield", label: "Poção de Escudo", color: 0x38bdf8 },
      { kind: "medkit", label: "Kit Médico", color: 0x4ade80 },
    ];
    for (let i = 0; i < 18; i++) {
      const ang = (i / 18) * Math.PI * 2 + 0.5;
      const rad = 14 + (i % 4) * 21;
      const x = Math.cos(ang) * rad;
      const z = Math.sin(ang) * rad;
      const y = getTerrainHeight(x, z);
      const t = types[i % types.length];

      const group = new THREE.Group();
      group.position.set(x, y + 0.9, z);

      const mesh = new THREE.Mesh(
        new THREE.BoxGeometry(1.15, 1.15, 1.15),
        new THREE.MeshStandardMaterial({
          color: t.color,
          emissive: t.color,
          emissiveIntensity: 0.35,
          roughness: 0.3,
          flatShading: true,
        })
      );
      group.add(mesh);

      const ring = new THREE.Mesh(
        new THREE.RingGeometry(0.8, 1.05, 16),
        new THREE.MeshBasicMaterial({ color: t.color, side: THREE.DoubleSide, transparent: true, opacity: 0.65 })
      );
      ring.rotation.x = -Math.PI / 2;
      ring.position.y = -0.65;
      group.add(ring);

      this.scene.add(group);
      this.lootCrates.push({
        id: i,
        kind: t.kind,
        label: t.label,
        x,
        z,
        baseY: y + 0.9,
        mesh: group,
        active: true,
        respawnTimer: 0,
      });
    }
  }

  _buildSafeZone() {
    const geo = new THREE.CylinderGeometry(1, 1, 60, 48, 1, true);
    const mat = new THREE.MeshBasicMaterial({
      color: 0x22d3ee,
      transparent: true,
      opacity: 0.22,
      side: THREE.DoubleSide,
      depthWrite: false,
    });
    this.safeZoneMesh = new THREE.Mesh(geo, mat);
    this.safeZoneMesh.position.y = 24;
    this.scene.add(this.safeZoneMesh);

    const ringGeo = new THREE.RingGeometry(0.985, 1.0, 48);
    const ringMat = new THREE.MeshBasicMaterial({
      color: 0xffffff,
      side: THREE.DoubleSide,
      transparent: true,
      opacity: 0.55,
    });
    this.nextZoneRing = new THREE.Mesh(ringGeo, ringMat);
    this.nextZoneRing.rotation.x = -Math.PI / 2;
    this.nextZoneRing.position.y = 2.6;
    this.scene.add(this.nextZoneRing);
  }

  updateSafeZoneVisual(cx, cz, radius, nextCx, nextCz, nextRadius) {
    if (this.safeZoneMesh) {
      this.safeZoneMesh.position.x = cx;
      this.safeZoneMesh.position.z = cz;
      this.safeZoneMesh.scale.set(Math.max(1, radius), 1, Math.max(1, radius));
    }
    if (this.nextZoneRing) {
      this.nextZoneRing.position.x = nextCx;
      this.nextZoneRing.position.z = nextCz;
      this.nextZoneRing.scale.set(Math.max(1, nextRadius), Math.max(1, nextRadius), 1);
    }
  }

  _tooCloseToCollider(x, z, minDist) {
    for (const c of this.colliders) {
      if (Math.abs(x - c.x) < c.hw + minDist && Math.abs(z - c.z) < c.hd + minDist) return true;
    }
    return false;
  }

  resolveMovement(x, z, radius = 0.65) {
    let nx = x;
    let nz = z;
    // Keep inside island playable ring
    const d = Math.hypot(nx, nz);
    const maxR = ISLAND_RADIUS - 3;
    if (d > maxR) {
      nx = (nx / d) * maxR;
      nz = (nz / d) * maxR;
    }
    for (const c of this.colliders) {
      const dx = nx - c.x;
      const dz = nz - c.z;
      const ox = c.hw + radius - Math.abs(dx);
      const oz = c.hd + radius - Math.abs(dz);
      if (ox > 0 && oz > 0) {
        if (ox < oz) nx += dx >= 0 ? ox : -ox;
        else nz += dz >= 0 ? oz : -oz;
      }
    }
    return { x: nx, z: nz };
  }

  update(dt, elapsed) {
    for (const cl of this.clouds) {
      cl.position.x += cl.userData.speed * dt;
      if (cl.position.x > 190) cl.position.x = -190;
    }
    for (let i = 0; i < this.towerRings.length; i++) {
      this.towerRings[i].rotation.z += dt * (0.6 + i * 0.25);
      this.towerRings[i].rotation.y += dt * 0.5;
    }
    for (const lc of this.lootCrates) {
      if (!lc.active) {
        lc.respawnTimer -= dt;
        if (lc.respawnTimer <= 0) {
          lc.active = true;
          lc.mesh.visible = true;
        }
        continue;
      }
      lc.mesh.rotation.y += dt * 1.4;
      lc.mesh.position.y = lc.baseY + Math.sin(elapsed * 2.6 + lc.id) * 0.22;
    }
    if (this.safeZoneMesh) {
      this.safeZoneMesh.material.opacity = 0.19 + Math.sin(elapsed * 3.0) * 0.04;
    }
  }
}
