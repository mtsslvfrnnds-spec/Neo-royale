# Neo Royale — Bibliotecas de Animações Humanoides (Mocap / Profissionais)

Todas as bibliotecas abaixo foram verificadas, importadas no **Godot 4.8** e configuradas com **`SkeletonProfileHumanoid`** (`%GeneralSkeleton`) para retargeting universal entre personagens do Neo Royale.

---

## 1. Quaternius — Universal Animation Library 1 (Standard)
- **Arquivo no projeto:** `res://assets/animations/ual1_standard.glb`
- **BoneMap humanoide:** `res://assets/animations/humanoid_bone_map_ual1.tres` (53/53 ossos mapeados)
- **Autor:** Tomás Laulhé (**Quaternius**) — https://quaternius.com
- **Fonte oficial:** https://quaternius.com/packs/universalanimationlibrary.html | https://opengameart.org/content/universal-animation-library (mirror GLB: `harpreetsahota/grand-theft-gpu-assets`)
- **Licença:** **CC0 1.0 Universal (Public Domain Dedication)** — https://creativecommons.org/publicdomain/zero/1.0/
- **Uso comercial:** Permitido livremente, sem obrigação de crédito.
- **Animações incluídas (46 clipes):**
  `A_TPose`, `Crouch_Fwd`, `Crouch_Idle`, `Dance`, `Death01`, `Driving`, `Fixing_Kneeling`, `Hit_Chest`, `Hit_Head`, `Idle`, `Idle_Talking`, `Idle_Torch`, `Interact`, `Jog_Fwd`, `Jump`, `Jump_Land`, `Jump_Start`, `PickUp_Table`, `Pistol_Aim_Down`, `Pistol_Aim_Neutral`, `Pistol_Aim_Up`, `Pistol_Idle`, `Pistol_Reload`, `Pistol_Shoot`, `Punch_Cross`, `Punch_Enter`, `Punch_Jab`, `Push`, `Roll`, `Roll_RM`, `Sitting_Enter`, `Sitting_Exit`, `Sitting_Idle`, `Sitting_Talking`, `Spell_Simple_Enter`, `Spell_Simple_Exit`, `Spell_Simple_Idle`, `Spell_Simple_Shoot`, `Sprint`, `Swim_Fwd`, `Swim_Idle`, `Sword_Attack`, `Sword_Attack_RM`, `Sword_Idle`, `Walk`, `Walk_Formal`.

---

## 2. Quaternius — Universal Animation Library 2 (Standard)
- **Arquivo no projeto:** `res://assets/animations/ual2_combat.glb`
- **BoneMap humanoide:** `res://assets/animations/humanoid_bone_map_ual2.tres` (53/53 ossos mapeados)
- **Autor:** Tomás Laulhé (**Quaternius**) — https://quaternius.com
- **Fonte oficial:** https://quaternius.com/packs/universalanimationlibrary2.html | https://opengameart.org/content/universal-animation-library-2 (mirror GLB: `harpreetsahota/grand-theft-gpu-assets`)
- **Licença:** **CC0 1.0 Universal (Public Domain Dedication)** — https://creativecommons.org/publicdomain/zero/1.0/
- **Uso comercial:** Permitido livremente, sem obrigação de crédito.
- **Animações incluídas (43 clipes):**
  `A_TPose`, `Chest_Open`, `ClimbUp_1m_RM`, `Consume`, `Farm_Harvest`, `Farm_PlantSeed`, `Farm_Watering`, `Hit_Knockback`, `Hit_Knockback_RM`, `Idle_FoldArms`, `Idle_Lantern`, `Idle_No`, `Idle_Rail`, `Idle_Rail_Call`, `Idle_Shield`, `Idle_Shield_Break`, `Idle_TalkingPhone`, `LayToIdle`, `Melee_Hook`, `Melee_Hook_Rec`, `NinjaJump_Idle`, `NinjaJump_Land`, `NinjaJump_Start`, `OverhandThrow`, `Shield_Dash_RM`, `Shield_OneShot`, `Slide`, `Slide_Exit`, `Slide_Start`, `Sword_Block`, `Sword_Dash_RM`, `Sword_Regular_A`, `Sword_Regular_A_Rec`, `Sword_Regular_B`, `Sword_Regular_B_Rec`, `Sword_Regular_C`, `Sword_Regular_Combo`, `TreeChopping`, `Walk_Carry`, `Yes`, `Zombie_Idle`, `Zombie_Scratch`, `Zombie_Walk_Fwd`.

---

## 3. Mesh2Motion — Human Combat & Rifle Animation Pack
- **Arquivo no projeto:** `res://assets/animations/mesh2motion_rifle_combat.glb` (12 clipes selecionados descomprimidos de `EXT_meshopt_compression` e unificados sem perda em GLB padrão)
- **BoneMap humanoide:** `res://assets/animations/humanoid_bone_map_m2m.tres` (53/53 ossos mapeados)
- **Autor:** Mesh2Motion Contributors
- **Fonte oficial:** https://github.com/Mesh2Motion/mesh2motion-app (`static/assets/human/animations/`, licença em `LICENSE-CC0.MD`)
- **Licença:** **CC0 1.0 Universal (Public Domain Dedication)** para todos os modelos 3D, arquivos `.blend`, rigs e animações (`LICENSE-CC0.MD`).
- **Uso comercial:** Permitido livremente, sem obrigação de crédito.
- **Animações incluídas (12 clipes):**
  `Consume`, `Dodge_Back`, `Dodge_Left`, `Dodge_Right`, `Freefall`, `Grenade_Throw`, `Jump_Running`, `Rifle_Fire`, `Rifle_Idle`, `Rifle_Reload`, `Rifle_Run`, `Rifle_Walk`.

---

## 4. Godot Engine — Official Third Person Shooter (TPS) Demo
- **Arquivo no projeto:** `res://assets/animations/godot_tps_shooter.glb`
- **BoneMap humanoide:** `res://assets/animations/humanoid_bone_map_tps.tres` (23/23 ossos principais mapeados)
- **Autores:** Juan Linietsky, Fernando Miguel Calabró e contribuidores do Godot Engine
- **Fonte oficial:** https://github.com/godotengine/tps-demo (`player/model/player.glb`)
- **Licença:**
  - **Assets 3D / Animações:** **Creative Commons Attribution 3.0 Unported (CC-BY 3.0)** — https://creativecommons.org/licenses/by/3.0/legalcode (requer atribuição aos autores acima se usado em build distribuída).
  - **Código do repositório:** **MIT License**.
- **Principais animações TPS incluídas (56 clipes totais):**
  `Idle`, `Idlecombat`, `Idlecombatrest`, `walking_gun`, `walking_nogun`, `running_gun`, `running_nogun`, `running_aiming`, `strafe_front`, `strafe_back`, `strafe_left`, `strafe_right`, `AIM-Center`, `AIM-Up`, `AIM-Down`, `jump_1_up`, `jump_2_upwards`, `jump_3_midair`, `jump_4_falling`, `jump_5_hardlanding`, `lean_left`, `lean_right`, `flinch1`, `flinch2`, `flinch_heavy`.
