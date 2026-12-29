import * as THREE from "/vendor/three/three.module.min.js";
import { getSkinById, getWeaponById } from "./config.js";

function mat(color, roughness = 0.45, metalness = 0.08, emissive = 0x000000, emissiveIntensity = 0) {
  return new THREE.MeshStandardMaterial({
    color,
    roughness,
    metalness,
    emissive,
    emissiveIntensity,
    flatShading: true,
  });
}

export function buildWeaponMesh(weaponId) {
  const w = getWeaponById(weaponId);
  const group = new THREE.Group();
  const bodyMat = mat(w.color, 0.35, 0.25);
  const accentMat = mat(w.accent, 0.3, 0.2, w.accent, 0.25);
  const darkMat = mat("#1e293b", 0.5, 0.3);

  let barrelLen = 0.62;
  if (w.id === "pistola") barrelLen = 0.34;
  else if (w.id === "smg") barrelLen = 0.46;
  else if (w.id === "escopeta") barrelLen = 0.68;
  else if (w.id === "sniper") barrelLen = 0.96;

  const receiver = new THREE.Mesh(new THREE.BoxGeometry(0.14, 0.16, barrelLen * 0.65), bodyMat);
  receiver.position.set(0, 0.03, barrelLen * 0.15);
  group.add(receiver);

  const barrel = new THREE.Mesh(new THREE.CylinderGeometry(0.035, 0.04, barrelLen * 0.7, 6), darkMat);
  barrel.rotation.x = Math.PI / 2;
  barrel.position.set(0, 0.05, barrelLen * 0.55);
  group.add(barrel);

  const stripe = new THREE.Mesh(new THREE.BoxGeometry(0.15, 0.045, barrelLen * 0.38), accentMat);
  stripe.position.set(0, 0.06, barrelLen * 0.2);
  group.add(stripe);

  const grip = new THREE.Mesh(new THREE.BoxGeometry(0.09, 0.18, 0.1), darkMat);
  grip.position.set(0, -0.09, 0);
  grip.rotation.x = 0.25;
  group.add(grip);

  if (w.id === "sniper") {
    const scope = new THREE.Mesh(new THREE.CylinderGeometry(0.042, 0.042, 0.3, 8), darkMat);
    scope.rotation.x = Math.PI / 2;
    scope.position.set(0, 0.16, 0.18);
    group.add(scope);
    const lens = new THREE.Mesh(new THREE.CircleGeometry(0.035, 8), accentMat);
    lens.position.set(0, 0.16, 0.335);
    group.add(lens);
  } else if (w.id === "smg" || w.id === "rifle") {
    const mag = new THREE.Mesh(new THREE.BoxGeometry(0.07, 0.2, 0.09), darkMat);
    mag.position.set(0, -0.1, 0.22);
    mag.rotation.x = -0.2;
    group.add(mag);
  }

  // Muzzle flash mesh (hidden by default)
  const flash = new THREE.Mesh(
    new THREE.OctahedronGeometry(0.16, 0),
    new THREE.MeshBasicMaterial({ color: 0xfff066, transparent: true, opacity: 0.95 })
  );
  flash.position.set(0, 0.05, barrelLen * 0.92);
  flash.visible = false;
  group.add(flash);
  group.userData.muzzleFlash = flash;
  group.userData.muzzleLocal = new THREE.Vector3(0, 0.05, barrelLen * 0.95);

  return group;
}

export class SausageCharacter {
  constructor(skinId = "recruta", weaponId = "rifle") {
    this.root = new THREE.Group();
    this.pelvis = new THREE.Group();
    this.pelvis.position.y = 0.92;
    this.root.add(this.pelvis);

    this.torsoGroup = new THREE.Group();
    this.pelvis.add(this.torsoGroup);

    this.headGroup = new THREE.Group();
    this.headGroup.position.set(0, 0.62, 0);
    this.torsoGroup.add(this.headGroup);

    this.leftArm = new THREE.Group();
    this.leftArm.position.set(-0.5, 0.35, 0);
    this.torsoGroup.add(this.leftArm);

    this.rightArm = new THREE.Group();
    this.rightArm.position.set(0.5, 0.35, 0);
    this.torsoGroup.add(this.rightArm);

    this.weaponMount = new THREE.Group();
    this.weaponMount.position.set(0.02, -0.36, 0.22);
    this.rightArm.add(this.weaponMount);

    this.leftLeg = new THREE.Group();
    this.leftLeg.position.set(-0.2, -0.25, 0);
    this.pelvis.add(this.leftLeg);

    this.rightLeg = new THREE.Group();
    this.rightLeg.position.set(0.2, -0.25, 0);
    this.pelvis.add(this.rightLeg);

    this.hatContainer = new THREE.Group();
    this.headGroup.add(this.hatContainer);

    this.packContainer = new THREE.Group();
    this.packContainer.position.set(0, 0.2, -0.44);
    this.torsoGroup.add(this.packContainer);

    this.animTime = Math.random() * 10;
    this.shootRecoil = 0;
    this.flashTimer = 0;
    this.weaponMesh = null;
    this.skinId = skinId;
    this.weaponId = weaponId;

    this._buildBaseRig();
    this.setSkin(skinId);
    this.setWeapon(weaponId);
  }

  _buildBaseRig() {
    // Sausage pill torso + head (iconic Sausage Man cartoon capsule silhouette!)
    this.bodyMat = mat("#ff9e7d", 0.5, 0.05);
    this.suitMat = mat("#2563eb", 0.45, 0.1);
    this.accentMat = mat("#facc15", 0.35, 0.2);
    this.bootMat = mat("#1e293b", 0.5, 0.1);

    // Main sausage capsule body
    const capsule = new THREE.Mesh(new THREE.CapsuleGeometry(0.41, 0.72, 6, 12), this.bodyMat);
    capsule.position.y = 0.26;
    capsule.castShadow = true;
    this.torsoGroup.add(capsule);

    // Colorful suit tunic wrapping lower-mid torso
    const suit = new THREE.Mesh(new THREE.CylinderGeometry(0.43, 0.43, 0.54, 12), this.suitMat);
    suit.position.y = 0.08;
    suit.castShadow = true;
    this.torsoGroup.add(suit);

    // Belt + buckle
    const belt = new THREE.Mesh(new THREE.CylinderGeometry(0.445, 0.445, 0.11, 12), this.bootMat);
    belt.position.y = -0.1;
    this.torsoGroup.add(belt);
    const buckle = new THREE.Mesh(new THREE.BoxGeometry(0.18, 0.12, 0.08), this.accentMat);
    buckle.position.set(0, -0.1, 0.42);
    this.torsoGroup.add(buckle);

    // Expressive cartoon face on upper sausage
    const whiteMat = new THREE.MeshStandardMaterial({ color: 0xffffff, roughness: 0.2 });
    const darkMat = new THREE.MeshStandardMaterial({ color: 0x0f172a, roughness: 0.15 });
    const blushMat = new THREE.MeshStandardMaterial({ color: 0xff6b8b, roughness: 0.6 });

    for (const side of [-1, 1]) {
      const eye = new THREE.Mesh(new THREE.SphereGeometry(0.1, 10, 8), whiteMat);
      eye.scale.set(0.95, 1.15, 0.55);
      eye.position.set(side * 0.14, 0.05, 0.37);
      this.headGroup.add(eye);

      const pupil = new THREE.Mesh(new THREE.SphereGeometry(0.055, 8, 8), darkMat);
      pupil.position.set(side * 0.14, 0.05, 0.42);
      this.headGroup.add(pupil);

      const shine = new THREE.Mesh(new THREE.SphereGeometry(0.02, 6, 6), whiteMat);
      shine.position.set(side * 0.14 + 0.02, 0.08, 0.455);
      this.headGroup.add(shine);

      const brow = new THREE.Mesh(new THREE.BoxGeometry(0.14, 0.035, 0.04), darkMat);
      brow.position.set(side * 0.14, 0.18, 0.39);
      brow.rotation.z = side * -0.12;
      this.headGroup.add(brow);

      const blush = new THREE.Mesh(new THREE.SphereGeometry(0.055, 8, 6), blushMat);
      blush.scale.set(1.2, 0.7, 0.35);
      blush.position.set(side * 0.23, -0.05, 0.36);
      this.headGroup.add(blush);
    }

    // Cute smile
    const mouth = new THREE.Mesh(new THREE.TorusGeometry(0.065, 0.018, 6, 10, Math.PI), darkMat);
    mouth.rotation.z = Math.PI;
    mouth.position.set(0, -0.05, 0.4);
    this.headGroup.add(mouth);

    // Arms (stubby cartoon capsules)
    for (const armGroup of [this.leftArm, this.rightArm]) {
      const upper = new THREE.Mesh(new THREE.CapsuleGeometry(0.12, 0.26, 4, 8), this.suitMat);
      upper.position.y = -0.16;
      upper.castShadow = true;
      armGroup.add(upper);

      const hand = new THREE.Mesh(new THREE.SphereGeometry(0.125, 8, 8), this.bodyMat);
      hand.position.y = -0.36;
      armGroup.add(hand);
    }

    // Legs + chunky cartoon boots
    for (const legGroup of [this.leftLeg, this.rightLeg]) {
      const leg = new THREE.Mesh(new THREE.CapsuleGeometry(0.13, 0.28, 4, 8), this.suitMat);
      leg.position.y = -0.22;
      leg.castShadow = true;
      legGroup.add(leg);

      const boot = new THREE.Mesh(new THREE.BoxGeometry(0.24, 0.18, 0.34), this.bootMat);
      boot.position.set(0, -0.46, 0.05);
      boot.castShadow = true;
      legGroup.add(boot);
    }
  }

  setSkin(skinId) {
    this.skinId = skinId;
    const s = getSkinById(skinId);
    this.bodyMat.color.set(s.bodyColor);
    this.suitMat.color.set(s.suitColor);
    this.accentMat.color.set(s.accentColor);
    this.bootMat.color.set(s.bootColor);

    // Rebuild headgear & backpack
    while (this.hatContainer.children.length) this.hatContainer.remove(this.hatContainer.children[0]);
    while (this.packContainer.children.length) this.packContainer.remove(this.packContainer.children[0]);

    const hatMat = mat(s.hatColor, 0.38, 0.18);
    const accMat = mat(s.accentColor, 0.3, 0.25, s.accentColor, 0.25);
    const packMat = mat(s.packColor, 0.45, 0.15);

    if (s.hatType === "helmet") {
      const dome = new THREE.Mesh(new THREE.SphereGeometry(0.47, 12, 8, 0, Math.PI * 2, 0, Math.PI * 0.56), hatMat);
      dome.position.y = 0.09;
      this.hatContainer.add(dome);
      const brim = new THREE.Mesh(new THREE.BoxGeometry(0.56, 0.07, 0.24), accMat);
      brim.position.set(0, 0.19, 0.36);
      this.hatContainer.add(brim);
      const star = new THREE.Mesh(new THREE.OctahedronGeometry(0.08, 0), accMat);
      star.position.set(0, 0.36, 0.38);
      this.hatContainer.add(star);
    } else if (s.hatType === "ninja") {
      const band = new THREE.Mesh(new THREE.CylinderGeometry(0.44, 0.44, 0.16, 12), hatMat);
      band.position.y = 0.24;
      this.hatContainer.add(band);
      const visor = new THREE.Mesh(new THREE.BoxGeometry(0.52, 0.11, 0.12), accMat);
      visor.position.set(0, 0.06, 0.4);
      this.hatContainer.add(visor);
      const ribbon = new THREE.Mesh(new THREE.BoxGeometry(0.12, 0.45, 0.05), accMat);
      ribbon.position.set(0.1, 0.14, -0.45);
      ribbon.rotation.x = 0.35;
      this.hatContainer.add(ribbon);
      // Katana on back
      const katana = new THREE.Mesh(new THREE.CylinderGeometry(0.035, 0.035, 1.15, 6), accMat);
      katana.rotation.z = 0.55;
      katana.position.set(0, 0.15, -0.05);
      this.packContainer.add(katana);
    } else if (s.hatType === "astronaut") {
      const glass = new THREE.Mesh(
        new THREE.SphereGeometry(0.54, 14, 10),
        new THREE.MeshStandardMaterial({ color: 0xbae6fd, transparent: true, opacity: 0.42, roughness: 0.1, metalness: 0.2 })
      );
      glass.position.y = 0.06;
      this.hatContainer.add(glass);
      const ring = new THREE.Mesh(new THREE.TorusGeometry(0.44, 0.055, 8, 16), accMat);
      ring.rotation.x = Math.PI / 2;
      ring.position.y = -0.18;
      this.hatContainer.add(ring);
      const ant = new THREE.Mesh(new THREE.CylinderGeometry(0.02, 0.02, 0.35, 6), hatMat);
      ant.position.set(0.35, 0.44, 0);
      this.hatContainer.add(ant);
      const tip = new THREE.Mesh(new THREE.SphereGeometry(0.06, 8, 8), accMat);
      tip.position.set(0.35, 0.62, 0);
      this.hatContainer.add(tip);
    } else if (s.hatType === "samurai") {
      const kabuto = new THREE.Mesh(new THREE.ConeGeometry(0.55, 0.42, 8), hatMat);
      kabuto.position.y = 0.34;
      this.hatContainer.add(kabuto);
      for (const side of [-1, 1]) {
        const horn = new THREE.Mesh(new THREE.BoxGeometry(0.08, 0.34, 0.06), accMat);
        horn.position.set(side * 0.2, 0.46, 0.36);
        horn.rotation.z = side * -0.45;
        this.hatContainer.add(horn);
      }
    } else if (s.hatType === "cyberpunk") {
      for (let i = 0; i < 4; i++) {
        const spike = new THREE.Mesh(new THREE.ConeGeometry(0.1, 0.34, 5), accMat);
        spike.position.set(0, 0.42 - i * 0.03, 0.22 - i * 0.17);
        spike.rotation.x = -0.25 * i;
        this.hatContainer.add(spike);
      }
      const shades = new THREE.Mesh(new THREE.BoxGeometry(0.58, 0.14, 0.14), accMat);
      shades.position.set(0, 0.06, 0.4);
      this.hatContainer.add(shades);
    } else if (s.hatType === "pirate") {
      const brim = new THREE.Mesh(new THREE.CylinderGeometry(0.64, 0.56, 0.1, 6), hatMat);
      brim.position.y = 0.26;
      this.hatContainer.add(brim);
      const crown = new THREE.Mesh(new THREE.CylinderGeometry(0.36, 0.42, 0.24, 6), hatMat);
      crown.position.y = 0.4;
      this.hatContainer.add(crown);
      const emblem = new THREE.Mesh(new THREE.SphereGeometry(0.09, 8, 8), accMat);
      emblem.position.set(0, 0.38, 0.4);
      this.hatContainer.add(emblem);
      const patch = new THREE.Mesh(new THREE.CircleGeometry(0.09, 8), mat("#0f172a"));
      patch.position.set(-0.14, 0.05, 0.46);
      this.hatContainer.add(patch);
    }

    // Backpack
    const pack = new THREE.Mesh(new THREE.BoxGeometry(0.5, 0.55, 0.26), packMat);
    pack.castShadow = true;
    this.packContainer.add(pack);
    const packTrim = new THREE.Mesh(new THREE.BoxGeometry(0.36, 0.12, 0.28), accMat);
    packTrim.position.y = 0.12;
    this.packContainer.add(packTrim);
  }

  setWeapon(weaponId) {
    this.weaponId = weaponId;
    while (this.weaponMount.children.length) this.weaponMount.remove(this.weaponMount.children[0]);
    this.weaponMesh = buildWeaponMesh(weaponId);
    this.weaponMount.add(this.weaponMesh);
  }

  triggerShoot() {
    this.shootRecoil = 1;
    this.flashTimer = 0.07;
    if (this.weaponMesh?.userData?.muzzleFlash) {
      this.weaponMesh.userData.muzzleFlash.visible = true;
      this.weaponMesh.userData.muzzleFlash.rotation.z = Math.random() * Math.PI;
    }
  }

  getMuzzleWorldPosition(out = new THREE.Vector3()) {
    if (this.weaponMesh && this.weaponMesh.userData.muzzleLocal) {
      out.copy(this.weaponMesh.userData.muzzleLocal);
      this.weaponMesh.localToWorld(out);
      return out;
    }
    this.root.getWorldPosition(out);
    out.y += 1.25;
    return out;
  }

  update(dt, anim = "idle") {
    this.animTime += dt;
    if (this.flashTimer > 0) {
      this.flashTimer -= dt;
      if (this.flashTimer <= 0 && this.weaponMesh?.userData?.muzzleFlash) {
        this.weaponMesh.userData.muzzleFlash.visible = false;
      }
    }
    if (this.shootRecoil > 0) {
      this.shootRecoil = Math.max(0, this.shootRecoil - dt * 7);
    }

    const t = this.animTime;
    // Reset defaults smoothly
    let pelvisY = 0.92;
    let torsoPitch = 0;
    let leftLegX = 0;
    let rightLegX = 0;
    let leftArmX = -0.35;
    let rightArmX = -1.15;
    let headYaw = 0;

    if (anim === "idle") {
      pelvisY = 0.92 + Math.sin(t * 3.2) * 0.045;
      leftArmX = -0.25 + Math.sin(t * 2.4) * 0.08;
      rightArmX = -1.05 + Math.cos(t * 2.4) * 0.06;
      headYaw = Math.sin(t * 1.4) * 0.14;
    } else if (anim === "run") {
      const spd = t * 11.5;
      pelvisY = 0.92 + Math.abs(Math.sin(spd)) * 0.14;
      leftLegX = Math.sin(spd) * 0.9;
      rightLegX = -Math.sin(spd) * 0.9;
      leftArmX = -Math.sin(spd) * 0.75 - 0.2;
      rightArmX = -1.15 + Math.sin(spd) * 0.18;
      torsoPitch = 0.12;
    } else if (anim === "jump") {
      pelvisY = 1.05;
      leftLegX = 0.55;
      rightLegX = -0.4;
      leftArmX = -2.1;
      rightArmX = -1.4;
    } else if (anim === "crouch") {
      pelvisY = 0.68;
      leftLegX = -0.5;
      rightLegX = 0.45;
      torsoPitch = 0.22;
      rightArmX = -1.25;
    } else if (anim === "reload") {
      pelvisY = 0.9;
      leftArmX = -1.2 + Math.sin(t * 14) * 0.35;
      rightArmX = -1.0 + Math.cos(t * 14) * 0.25;
    } else if (anim === "victory") {
      pelvisY = 0.92 + Math.abs(Math.sin(t * 7)) * 0.36;
      leftArmX = -2.6 + Math.sin(t * 10) * 0.35;
      rightArmX = -2.4 - Math.sin(t * 10) * 0.35;
      leftLegX = Math.sin(t * 7) * 0.4;
      rightLegX = -Math.sin(t * 7) * 0.4;
    }

    // Apply recoil kick to weapon arm
    rightArmX -= this.shootRecoil * 0.32;

    const k = Math.min(1, dt * 14);
    this.pelvis.position.y = THREE.MathUtils.lerp(this.pelvis.position.y, pelvisY, k);
    this.torsoGroup.rotation.x = THREE.MathUtils.lerp(this.torsoGroup.rotation.x, torsoPitch, k);
    this.leftLeg.rotation.x = THREE.MathUtils.lerp(this.leftLeg.rotation.x, leftLegX, k);
    this.rightLeg.rotation.x = THREE.MathUtils.lerp(this.rightLeg.rotation.x, rightLegX, k);
    this.leftArm.rotation.x = THREE.MathUtils.lerp(this.leftArm.rotation.x, leftArmX, k);
    this.rightArm.rotation.x = THREE.MathUtils.lerp(this.rightArm.rotation.x, rightArmX, k);
    this.headGroup.rotation.y = THREE.MathUtils.lerp(this.headGroup.rotation.y, headYaw, k);
  }
}
