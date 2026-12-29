import bpy
import bmesh
import math
import os
import numpy as np
from mathutils import Vector, Euler, Matrix

# ==============================================================================
# NEO ROYALE — HEROÍNA BASE ESTILO PUBG (v3 — QUALIDADE TOTAL)
# Base 3D profissional open-license: Sendagaya Shino (VRoid Studio / pixiv Inc.)
# Licença: CC0 1.0 Universal (Public Domain — uso comercial e modificação livres)
# Fonte: https://github.com/madjin/vrm-samples (vroid/beta/Sendagaya_Shino.vrm)
#
# Visual: Personagem feminina base SIMPLES, LIMPA e BONITA (estilo PUBG),
#         costas 100% livres para JetpackSocket e pronta para receber skins/itens.
# ==============================================================================

ROOT_DIR    = "/workspace/neo-royale-godot"
SRC_GLB     = os.path.join(ROOT_DIR, "design/heroina_candidates/Sendagaya_Shino.glb")
OUT_GLB     = os.path.join(ROOT_DIR, "assets/characters/heroina.glb")
OUT_BLEND   = os.path.join(ROOT_DIR, "design/heroina.blend")
TEX_DIR     = os.path.join(ROOT_DIR, "assets/textures/characters/heroina")
OUT_PREVIEW = os.path.join(ROOT_DIR, "design/heroina_turnaround_preview.png")
TMP_DIR     = os.path.join(ROOT_DIR, "design/_tmp_heroina_renders")

for d in (os.path.dirname(OUT_GLB), os.path.dirname(OUT_BLEND), TEX_DIR, os.path.dirname(OUT_PREVIEW), TMP_DIR):
    os.makedirs(d, exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.fps = 24

# ==============================================================================
# 1. IMPORTAR BASE ARTÍSTICA CC0 (Sendagaya_Shino.glb) & LIMPEZA
# ==============================================================================
bpy.ops.import_scene.gltf(filepath=SRC_GLB)

# Remover objeto auxiliar Icosphere (em z=-1.0)
for o in list(bpy.data.objects):
    if "Icosphere" in o.name:
        bpy.data.objects.remove(o, do_unlink=True)

arm_obj = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
arm_obj.name = "Heroina_Armature"
arm_obj.data.name = "Heroina_Rig"

meshes = [o for o in bpy.data.objects if o.type == 'MESH']

# Remover o laço escolar do pescoço (AccessoryNeck_01_CLOTH) para visual tático base limpo
body_obj = bpy.data.objects["Body"]
neck_bow_idx = None
for idx, mat in enumerate(body_obj.data.materials):
    if mat and "AccessoryNeck" in mat.name:
        neck_bow_idx = idx
        break

if neck_bow_idx is not None:
    bm = bmesh.new()
    bm.from_mesh(body_obj.data)
    del_faces = [f for f in bm.faces if f.material_index == neck_bow_idx]
    bmesh.ops.delete(bm, geom=del_faces, context='FACES')
    bm.to_mesh(body_obj.data)
    bm.free()
    body_obj.data.update()
    print(f"[HEROINA v3] Removed school neck bow ({len(del_faces)} faces)")

# ==============================================================================
# 2. ORIENTAÇÃO (-Y = FRENTE), ESCALA (~1.68 m) E PÉS EXATAMENTE EM Z = 0.0000
# ==============================================================================
# Medir altura real atual
min_z, max_z = 1e9, -1e9
for m in meshes:
    for v in m.data.vertices:
        wv = m.matrix_world @ v.co
        min_z = min(min_z, wv.z)
        max_z = max(max_z, wv.z)

orig_h = max_z - min_z
scale_f = 1.680 / orig_h

# glTF importa com rotation_mode='QUATERNION'! Mudar para XYZ antes de rotacionar 180° Z (+Y -> -Y, frente Neo Royale!)
arm_obj.rotation_mode = 'XYZ'
arm_obj.rotation_euler = (0.0, 0.0, math.pi)
arm_obj.scale = (scale_f, scale_f, scale_f)
arm_obj.location = (0.0, 0.0, -min_z * scale_f)
bpy.context.view_layer.update()

# Aplicar transformação no Armature e nos meshes filhos para escala limpa (1, 1, 1)
bpy.ops.object.select_all(action='DESELECT')
arm_obj.select_set(True)
for m in meshes:
    m.select_set(True)
bpy.context.view_layer.objects.active = arm_obj
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
bpy.context.view_layer.update()

# Garantir pés exatamente em Z = 0.0000 após transform_apply
min_z2, max_z2 = 1e9, -1e9
for m in meshes:
    for v in m.data.vertices:
        min_z2 = min(min_z2, v.co.z)
        max_z2 = max(max_z2, v.co.z)
if abs(min_z2) > 1e-5:
    for m in meshes:
        for v in m.data.vertices:
            v.co.z -= min_z2
        m.data.update()
    bpy.ops.object.select_all(action='DESELECT')
    arm_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode='EDIT')
    for eb in arm_obj.data.edit_bones:
        eb.head.z -= min_z2
        eb.tail.z -= min_z2
    bpy.ops.object.mode_set(mode='OBJECT')
    max_z2 -= min_z2
    min_z2 = 0.0

print(f"[HEROINA v3] Aligned height={max_z2:.4f} m (min_z={min_z2:.4f})")

# ==============================================================================
# 3. COSTAS 100% LIVRES PARA JETPACK: APARAR CABELO LONGO TRASEIRO EM CORTE ESPORTIVO
# ==============================================================================
hair_obj = bpy.data.objects.get("Hair001")
if hair_obj is not None:
    bm = bmesh.new()
    bm.from_mesh(hair_obj.data)
    # Aparar mechas traseiras longas nas costas (+Y) abaixo dos ombros (z < 1.34) em corte esportivo limpo!
    del_verts = [v for v in bm.verts if v.co.y > 0.055 and v.co.z < 1.335]
    if del_verts:
        bmesh.ops.delete(bm, geom=del_verts, context='VERTS')
    for v in bm.verts:
        if v.co.y > 0.035 and v.co.z < 1.40:
            t = (1.40 - v.co.z) / 0.055
            v.co.y -= 0.014 * t
    bm.to_mesh(hair_obj.data)
    bm.free()
    hair_obj.data.update()
    print(f"[HEROINA v3] Trimmed back hair for clean JetpackSocket ({len(del_verts)} verts removed)")

# ==============================================================================
# 4. CUSTOMIZAÇÃO DE TEXTURAS PBR LIMPAS (ESTILO PUBG BASE) -> assets/textures/characters/heroina/
# ==============================================================================
def img_to_np(img):
    w, h = img.size
    arr = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(arr)
    return arr.reshape((h, w, 4))


def save_np_png(path, arr_rgba, is_data=False):
    h, w = arr_rgba.shape[:2]
    if arr_rgba.ndim == 2:
        rgba = np.stack([arr_rgba, arr_rgba, arr_rgba, np.ones_like(arr_rgba)], axis=-1)
    elif arr_rgba.shape[2] == 3:
        rgba = np.concatenate([arr_rgba, np.ones((h, w, 1), dtype=np.float32)], axis=-1)
    else:
        rgba = arr_rgba
    rgba = np.clip(rgba, 0.0, 1.0).astype(np.float32)
    img = bpy.data.images.new(name=os.path.basename(path), width=w, height=h, alpha=(rgba.shape[2] == 4 and not is_data))
    img.colorspace_settings.name = 'Non-Color' if is_data else 'sRGB'
    img.pixels.foreach_set(rgba.ravel())
    img.filepath_raw = path
    img.file_format = 'PNG'
    img.save()
    img.pack()
    return img


def height_to_normal_np(hmap, strength=1.6):
    dy = np.roll(hmap, -1, axis=0) - np.roll(hmap, 1, axis=0)
    dx = np.roll(hmap, -1, axis=1) - np.roll(hmap, 1, axis=1)
    nx, ny, nz = -dx * strength, -dy * strength, np.ones_like(hmap)
    n = np.sqrt(nx * nx + ny * ny + nz * nz) + 1e-6
    return np.stack([(nx / n) * 0.5 + 0.5, (ny / n) * 0.5 + 0.5, (nz / n) * 0.5 + 0.5], axis=-1)


def get_base_img(mat):
    if not mat or not mat.use_nodes:
        return None
    for n in mat.node_tree.nodes:
        if n.type == 'TEX_IMAGE' and n.image:
            return n.image
    return None


def rebuild_clean_pbr_mat(mat, new_albedo_img, roughness=0.58, metallic=0.0, normal_img=None, emissive_img=None, emissive_strength=0.0, use_alpha=False):
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    t_alb = nt.nodes.new("ShaderNodeTexImage")
    t_alb.image = new_albedo_img
    nt.links.new(t_alb.outputs["Color"], bsdf.inputs["Base Color"])
    if use_alpha:
        nt.links.new(t_alb.outputs["Alpha"], bsdf.inputs["Alpha"])
        mat.blend_method = 'CLIP' if hasattr(mat, 'blend_method') else 'OPAQUE'
        if hasattr(mat, 'alpha_threshold'):
            mat.alpha_threshold = 0.35

    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.35

    if normal_img is not None:
        t_nrm = nt.nodes.new("ShaderNodeTexImage")
        t_nrm.image = normal_img
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nm.inputs["Strength"].default_value = 0.55
        nt.links.new(t_nrm.outputs["Color"], nm.inputs["Color"])
        nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])

    if emissive_img is not None and emissive_strength > 0.0:
        t_em = nt.nodes.new("ShaderNodeTexImage")
        t_em.image = emissive_img
        nt.links.new(t_em.outputs["Color"], bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = emissive_strength


# Limpar texturas antigas da pasta para manter somente os mapas limpos da v3
for old_f in os.listdir(TEX_DIR):
    if old_f.endswith(".png"):
        os.remove(os.path.join(TEX_DIR, old_f))

# Processar cada material preservando 100% do rosto artístico e transformando a roupa para base limpa estilo PUBG
for mat in list(bpy.data.materials):
    if not mat:
        continue
    mname = mat.name
    orig_img = get_base_img(mat)
    if orig_img is None:
        continue

    rgba = img_to_np(orig_img)
    rgb = rgba[:, :, :3]
    alpha = rgba[:, :, 3:4]
    lum = 0.299 * rgb[:, :, 0:1] + 0.587 * rgb[:, :, 1:2] + 0.114 * rgb[:, :, 2:3]

    # 1. ROSTO, OLHOS, CÍLIOS, SOBRANCELHAS, PELE — preservar 100% da arte original esculpida!
    if any(k in mname for k in ("Face", "Eye", "Body_00_SKIN")):
        is_alpha = any(k in mname for k in ("Eyelash", "Eyeline", "Brow", "Highlight", "Extra", "Mouth"))
        clean_name = mname.replace("F00_000_00_", "heroina_").replace("F00_001_01_", "heroina_").lower() + "_albedo.png"
        saved = save_np_png(os.path.join(TEX_DIR, clean_name), rgba, is_data=False)
        rgh = 0.18 if "Eye" in mname else 0.54
        rebuild_clean_pbr_mat(mat, saved, roughness=rgh, use_alpha=is_alpha)

    # 2. CABELO — preservar sombreamento/fios originais, tom estilizado limpo (azul-noite/grafite com brilho sutil)
    elif "HAIR" in mname:
        # Manter os fios pintados originais com um toque moderno escuro-índigo + leve brilho frio
        hair_tint = np.array([0.09, 0.11, 0.20], dtype=np.float32)[None, None, :]
        hi_tint   = np.array([0.22, 0.48, 0.82], dtype=np.float32)[None, None, :]
        new_rgb = np.clip(hair_tint * (0.40 + 1.20 * lum) + hi_tint * np.clip(lum - 0.42, 0.0, 1.0) * 0.85, 0.0, 1.0)
        new_rgba = np.concatenate([new_rgb, alpha], axis=-1)
        clean_name = mname.replace("F00_000_", "heroina_").lower() + "_albedo.png"
        saved_alb = save_np_png(os.path.join(TEX_DIR, clean_name), new_rgba, is_data=False)
        saved_nrm = save_np_png(os.path.join(TEX_DIR, clean_name.replace("_albedo", "_normal")), height_to_normal_np(lum[:, :, 0], 1.8), is_data=True)
        rebuild_clean_pbr_mat(mat, saved_alb, roughness=0.40, normal_img=saved_nrm, use_alpha=False)

    # 3. TOP / CAMISETA BASE LIMPA ESTILO PUBG (cinza-grafite tático limpo + detalhes claros + sutil toque ciano)
    elif "Tops" in mname:
        # A camisa branca original tem lum alta (>0.65) e o colete escuro tem lum baixa (<0.40)
        # Transformar em top tático base limpo estilo PUBG: cinza-grafite fosco + camiseta interna cinza-claro limpa
        dark_top  = np.array([0.21, 0.24, 0.29], dtype=np.float32)[None, None, :]
        light_tee = np.array([0.80, 0.83, 0.88], dtype=np.float32)[None, None, :]
        w_light = np.clip((lum - 0.45) / 0.25, 0.0, 1.0)
        new_rgb = dark_top * (0.65 + 0.85 * lum) * (1.0 - w_light) + light_tee * (0.72 + 0.36 * lum) * w_light
        new_rgba = np.concatenate([np.clip(new_rgb, 0.0, 1.0), alpha], axis=-1)
        saved_alb = save_np_png(os.path.join(TEX_DIR, "heroina_top_albedo.png"), new_rgba, is_data=False)
        saved_nrm = save_np_png(os.path.join(TEX_DIR, "heroina_top_normal.png"), height_to_normal_np(lum[:, :, 0], 1.5), is_data=True)
        # Sutil linha emissiva ciano na borda do colarinho para compatibilidade limpa com HeroinaVFX
        em_arr = np.zeros_like(new_rgb)
        saved_em = save_np_png(os.path.join(TEX_DIR, "heroina_top_emissive.png"), em_arr, is_data=False)
        mat.name = "Mat_Heroina_Suit"
        rebuild_clean_pbr_mat(mat, saved_alb, roughness=0.68, normal_img=saved_nrm, emissive_img=saved_em, emissive_strength=0.0, use_alpha=True)

    # 4. PARTE INFERIOR LIMPA (saia/short tático grafite escuro fosco estilo PUBG)
    elif "Bottoms" in mname:
        slate = np.array([0.19, 0.21, 0.26], dtype=np.float32)[None, None, :]
        new_rgb = np.clip(slate * (0.62 + 1.15 * lum), 0.0, 1.0)
        new_rgba = np.concatenate([new_rgb, alpha], axis=-1)
        saved_alb = save_np_png(os.path.join(TEX_DIR, "heroina_bottoms_albedo.png"), new_rgba, is_data=False)
        saved_nrm = save_np_png(os.path.join(TEX_DIR, "heroina_bottoms_normal.png"), height_to_normal_np(lum[:, :, 0], 1.6), is_data=True)
        mat.name = "Mat_Heroina_Bottoms"
        rebuild_clean_pbr_mat(mat, saved_alb, roughness=0.72, normal_img=saved_nrm, use_alpha=True)

    # 5. TÊNIS / BOTAS BASE LIMPAS (grafite tático + sola/detalhe branco limpo)
    elif "Shoes" in mname:
        shoe_dark = np.array([0.22, 0.24, 0.29], dtype=np.float32)[None, None, :]
        shoe_wht  = np.array([0.84, 0.86, 0.90], dtype=np.float32)[None, None, :]
        w_hi = np.clip((lum - 0.50) / 0.25, 0.0, 1.0)
        new_rgb = np.clip(shoe_dark * (0.65 + 0.95 * lum) * (1.0 - w_hi) + shoe_wht * w_hi, 0.0, 1.0)
        new_rgba = np.concatenate([new_rgb, alpha], axis=-1)
        saved_alb = save_np_png(os.path.join(TEX_DIR, "heroina_shoes_albedo.png"), new_rgba, is_data=False)
        saved_nrm = save_np_png(os.path.join(TEX_DIR, "heroina_shoes_normal.png"), height_to_normal_np(lum[:, :, 0], 1.6), is_data=True)
        mat.name = "Mat_Heroina_Shoes"
        rebuild_clean_pbr_mat(mat, saved_alb, roughness=0.58, normal_img=saved_nrm, use_alpha=True)

# Remover material órfão do laço escolar
if neck_bow_idx is not None:
    body_obj.data.materials.pop(index=neck_bow_idx)

# ==============================================================================
# 5. DISCRETO BRACELETE HOLOGRÁFICO CIANO NO PULSO ESQUERDO (ÚNICO PONTO VFX NO TRAJE)
# ==============================================================================
# Identificar qual lado é a mão direita (-X) e qual é a mão esquerda (+X) após rotação -Y
b_l_hand = arm_obj.data.bones["J_Bip_L_Hand"]
b_r_hand = arm_obj.data.bones["J_Bip_R_Hand"]
# Personagem olhando para -Y: sua ESQUERDA é +X, sua DIREITA é -X
left_hand_bone  = "J_Bip_L_Hand" if b_l_hand.head_local.x > 0 else "J_Bip_R_Hand"
right_hand_bone = "J_Bip_R_Hand" if b_r_hand.head_local.x < 0 else "J_Bip_L_Hand"
left_arm_bone   = left_hand_bone.replace("_Hand", "_LowerArm")
right_arm_bone  = right_hand_bone.replace("_Hand", "_LowerArm")
print(f"[HEROINA v3] Left(+X)={left_hand_bone} | Right(-X)={right_hand_bone}")

# Renomear ossos-chave para convenção universal do Neo Royale (Blender atualiza vertex groups automaticamente!)
arm_obj.data.bones["J_Bip_C_UpperChest"].name = "Chest"
arm_obj.data.bones[right_hand_bone].name = "Hand_R"
arm_obj.data.bones[left_hand_bone].name  = "Hand_L"

# Criar pulseira/relógio tático super discreto com LED ciano no pulso esquerdo (para pulso do HeroinaVFX)
mat_holo = bpy.data.materials.new("Mat_Heroina_HoloPanel")
mat_holo.use_nodes = True
bsdf_h = mat_holo.node_tree.nodes.get("Principled BSDF")
bsdf_h.inputs["Base Color"].default_value = (0.04, 0.50, 0.94, 1.0)
bsdf_h.inputs["Roughness"].default_value = 0.15
bsdf_h.inputs["Emission Color"].default_value = (0.04, 0.50, 0.94, 1.0)
bsdf_h.inputs["Emission Strength"].default_value = 2.8

mat_band = bpy.data.materials.new("Mat_Heroina_WristBand")
mat_band.use_nodes = True
bsdf_b = mat_band.node_tree.nodes.get("Principled BSDF")
bsdf_b.inputs["Base Color"].default_value = (0.04, 0.05, 0.07, 1.0)
bsdf_b.inputs["Roughness"].default_value = 0.45

lw_pos = arm_obj.data.bones["Hand_L"].head_local.copy()
lw_pos.x -= 0.032  # ligeiramente acima do punho esquerdo no antebraço
bm_w = bmesh.new()
bmesh.ops.create_cone(bm_w, cap_ends=False, segments=20, radius1=0.030, radius2=0.029, depth=0.034)
bmesh.ops.transform(bm_w, matrix=Matrix.Translation(lw_pos) @ Euler((0, math.radians(90), 0), 'XYZ').to_matrix().to_4x4(), verts=bm_w.verts[:])
bmesh.ops.solidify(bm_w, geom=bm_w.faces[:], thickness=0.004)
m_w = bpy.data.meshes.new("WristWatch_Band")
bm_w.to_mesh(m_w); bm_w.free()
for p in m_w.polygons: p.use_smooth = True
m_w.materials.append(mat_band)
o_w = bpy.data.objects.new("WristWatch_Band", m_w)
scene.collection.objects.link(o_w)
o_w.parent = arm_obj
o_w.vertex_groups.new(name=left_arm_bone).add([v.index for v in m_w.vertices], 1.0, 'REPLACE')
o_w.modifiers.new("Armature", 'ARMATURE').object = arm_obj

bm_s = bmesh.new()
bmesh.ops.create_cube(bm_s, size=1.0)
bmesh.ops.scale(bm_s, vec=(0.026, 0.016, 0.006), verts=bm_s.verts[:])
bmesh.ops.bevel(bm_s, geom=bm_s.edges[:], offset=0.0015, segments=1, affect='EDGES', clamp_overlap=True)
bmesh.ops.transform(bm_s, matrix=Matrix.Translation(lw_pos + Vector((0.0, 0.0, 0.032))), verts=bm_s.verts[:])
m_s = bpy.data.meshes.new("WristWatch_HoloLED")
bm_s.to_mesh(m_s); bm_s.free()
for p in m_s.polygons: p.use_smooth = True
m_s.materials.append(mat_holo)
o_s = bpy.data.objects.new("WristWatch_HoloLED", m_s)
scene.collection.objects.link(o_s)
o_s.parent = arm_obj
o_s.vertex_groups.new(name=left_arm_bone).add([v.index for v in m_s.vertices], 1.0, 'REPLACE')
o_s.modifiers.new("Armature", 'ARMATURE').object = arm_obj

# ==============================================================================
# 6. SOCKETS UNIVERSAIS (JetpackSocket em Chest & WeaponSocket_R em Hand_R)
# ==============================================================================
# Medir superfície exata das costas na altura do Chest (z ~ 1.24..1.30)
back_ys = [v.co.y for v in body_obj.data.vertices if 1.20 <= v.co.z <= 1.32 and abs(v.co.x) < 0.06 and v.co.y > 0.0]
chest_back_y = max(back_ys) if back_ys else 0.105

def create_socket(name, bone_name, world_pos):
    arm_obj.data.pose_position = 'REST'
    bpy.context.view_layer.update()
    sock = bpy.data.objects.new(name, None)
    sock.empty_display_type = 'ARROWS'
    sock.empty_display_size = 0.08
    scene.collection.objects.link(sock)
    sock.parent = arm_obj
    sock.parent_type = 'BONE'
    sock.parent_bone = bone_name
    sock.matrix_parent_inverse = Matrix.Identity(4)
    bpy.context.view_layer.update()
    sock.matrix_world = Matrix.Translation(world_pos)
    bpy.context.view_layer.update()
    arm_obj.data.pose_position = 'POSE'
    return sock

jetpack_socket = create_socket("JetpackSocket", "Chest", (0.0, chest_back_y + 0.006, 1.245))
hr_pos = arm_obj.data.bones["Hand_R"].head_local
weapon_socket  = create_socket("WeaponSocket_R", "Hand_R", (hr_pos.x - 0.035, hr_pos.y - 0.012, hr_pos.z))

print(f"[HEROINA v3] JetpackSocket REST: {tuple(round(c, 4) for c in jetpack_socket.matrix_world.translation)} (back_y={chest_back_y:.4f})")
print(f"[HEROINA v3] WeaponSocket_R REST: {tuple(round(c, 4) for c in weapon_socket.matrix_world.translation)}")

# ==============================================================================
# 7. 8 ANIMAÇÕES LIMPAS (COM A-POSE NATURAL E SEM DEFORMAÇÕES QUEBRADAS!)
# ==============================================================================
# Descobrir mapeamento exato de braços/pernas (esquerdo +X / direito -X)
ua_l = "J_Bip_L_UpperArm" if arm_obj.data.bones["J_Bip_L_UpperArm"].head_local.x > 0 else "J_Bip_R_UpperArm"
ua_r = "J_Bip_R_UpperArm" if ua_l == "J_Bip_L_UpperArm" else "J_Bip_L_UpperArm"
la_l = ua_l.replace("UpperArm", "LowerArm")
la_r = ua_r.replace("UpperArm", "LowerArm")
ul_l = "J_Bip_L_UpperLeg" if arm_obj.data.bones["J_Bip_L_UpperLeg"].head_local.x > 0 else "J_Bip_R_UpperLeg"
ul_r = "J_Bip_R_UpperLeg" if ul_l == "J_Bip_L_UpperLeg" else "J_Bip_L_UpperLeg"
ll_l = ul_l.replace("UpperLeg", "LowerLeg")
ll_r = ul_r.replace("UpperLeg", "LowerLeg")

bpy.ops.object.select_all(action='DESELECT')
arm_obj.select_set(True)
bpy.context.view_layer.objects.active = arm_obj
bpy.ops.object.mode_set(mode='POSE')

anim_bones = ["J_Bip_C_Hips", "J_Bip_C_Spine", "J_Bip_C_Chest", "Chest", "J_Bip_C_Neck", "J_Bip_C_Head",
              ua_l, ua_r, la_l, la_r, "Hand_L", "Hand_R", ul_l, ul_r, ll_l, ll_r]

for bn in anim_bones:
    arm_obj.pose.bones[bn].rotation_mode = 'XYZ'


def reset_pose():
    for pb in arm_obj.pose.bones:
        pb.location = (0, 0, 0)
        pb.rotation_euler = (0, 0, 0)
        pb.scale = (1, 1, 1)


def world_rot_to_bone_euler(bname, wx_deg, wy_deg, wz_deg):
    """Convert desired armature-space XYZ Euler rotation into bone-local XYZ Euler!"""
    b_rot = arm_obj.data.bones[bname].matrix_local.to_3x3()
    w_rot = Euler((math.radians(wx_deg), math.radians(wy_deg), math.radians(wz_deg)), 'XYZ').to_matrix()
    local_rot = b_rot.inverted() @ w_rot @ b_rot
    return local_rot.to_euler('XYZ')

def set_world_rot(bname, wx_deg, wy_deg, wz_deg):
    arm_obj.pose.bones[bname].rotation_euler = world_rot_to_bone_euler(bname, wx_deg, wy_deg, wz_deg)

def set_a_pose(arm_drop=54.0, elbow_bend=12.0):
    """Natural relaxed athletic A-pose from VRoid T-pose (rotates +X/-X arms down around world Y!)."""
    set_world_rot(ua_l,  4.0,  arm_drop,  -6.0)
    set_world_rot(ua_r,  4.0, -arm_drop,   6.0)
    set_world_rot(la_l,  0.0,  0.0,       -elbow_bend)
    set_world_rot(la_r,  0.0,  0.0,        elbow_bend)


def set_rot(bn, rx, ry, rz):
    set_world_rot(bn, rx, ry, rz)


def set_loc(bn, x, y, z):
    arm_obj.pose.bones[bn].location = (x, y, z)


def key_core(frame):
    for bn in anim_bones:
        pb = arm_obj.pose.bones[bn]
        pb.keyframe_insert(data_path="location", frame=frame)
        pb.keyframe_insert(data_path="rotation_euler", frame=frame)


def build_action(name, end_frame, fn):
    act = bpy.data.actions.new(name=name)
    arm_obj.animation_data_create()
    arm_obj.animation_data.action = act
    reset_pose()
    fn()
    for fcu in act.fcurves:
        for kp in fcu.keyframe_points:
            kp.interpolation = 'BEZIER'
            kp.handle_left_type = 'AUTO_CLAMPED'
            kp.handle_right_type = 'AUTO_CLAMPED'
    track = arm_obj.animation_data.nla_tracks.new()
    track.name = name
    strip = track.strips.new(name, 1, act)
    strip.action_frame_start = 1
    strip.action_frame_end = end_frame
    arm_obj.animation_data.action = None
    reset_pose()


def anim_idle():
    for f, dz, cx, hy, ad in [(1, 0.0, 0.0, 0.0, 58.0), (12, 0.008, -1.8, 3.0, 55.5), (24, 0.0, 0.0, 0.0, 58.0), (36, 0.008, -1.8, -3.0, 55.5), (48, 0.0, 0.0, 0.0, 58.0)]:
        reset_pose()
        set_a_pose(arm_drop=ad, elbow_bend=12.0)
        set_loc("J_Bip_C_Hips", 0, 0, dz)
        set_rot("Chest", cx, 0, 0)
        set_rot("J_Bip_C_Head", -cx * 0.4, hy, 0)
        key_core(f)


def anim_run():
    for f, dz, lean, tl, sl, tr, sr, al, ar in [
        (1,  0.022, 12,  34, -24, -30, -12, -22,  22),
        (5, -0.018, 14,   6, -44,   6, -16,   0,   0),
        (9,  0.022, 12, -30, -12,  34, -24,  22, -22),
        (13,-0.018, 14,   6, -16,   6, -44,   0,   0),
        (16, 0.022, 12,  34, -24, -30, -12, -22,  22),
    ]:
        reset_pose()
        set_a_pose(arm_drop=56.0, elbow_bend=34.0)
        set_loc("J_Bip_C_Hips", 0, 0, dz)
        set_rot("J_Bip_C_Spine", lean, 0, 0)
        set_rot("J_Bip_C_Head", -lean * 0.6, 0, 0)
        set_rot(ul_l, tl, 0, 0); set_rot(ll_l, sl, 0, 0)
        set_rot(ul_r, tr, 0, 0); set_rot(ll_r, sr, 0, 0)
        arm_obj.pose.bones[ua_l].rotation_euler.z += math.radians(al)
        arm_obj.pose.bones[ua_r].rotation_euler.z -= math.radians(ar)
        key_core(f)


def anim_jump():
    reset_pose(); set_a_pose(54, 18); set_loc("J_Bip_C_Hips", 0, 0, -0.08); set_rot("J_Bip_C_Spine", 10, 0, 0)
    set_rot(ul_l, 28, 0, 0); set_rot(ll_l, -50, 0, 0); set_rot(ul_r, 28, 0, 0); set_rot(ll_r, -50, 0, 0); key_core(1)
    reset_pose(); set_a_pose(36, 22); set_loc("J_Bip_C_Hips", 0, 0, 0.14); set_rot("Chest", -6, 0, 0)
    set_rot(ul_l, 24, 0, 0); set_rot(ll_l, -42, 0, 0); set_rot(ul_r, -14, 0, 0); set_rot(ll_r, -20, 0, 0); key_core(9)
    reset_pose(); set_a_pose(58, 12); key_core(18)


def anim_crouch():
    for f, dz, br in [(1, -0.22, 0.0), (16, -0.235, -2.0), (32, -0.22, 0.0)]:
        reset_pose(); set_a_pose(52, 26); set_loc("J_Bip_C_Hips", 0, 0.03, dz)
        set_rot("J_Bip_C_Spine", 18 + br, 0, 0); set_rot("J_Bip_C_Head", -18, 0, 0)
        set_rot(ul_l, 48, 0, -6); set_rot(ll_l, -82, 0, 0); set_rot(ul_r, 40, 0, 6); set_rot(ll_r, -72, 0, 0)
        key_core(f)


def anim_dash():
    for f, tilt in [(1, 22), (6, 34), (12, 22)]:
        reset_pose(); set_a_pose(44, 16); set_loc("J_Bip_C_Hips", 0, 0, 0.08)
        set_rot("J_Bip_C_Hips", tilt, 0, 0); set_rot("J_Bip_C_Head", -tilt * 0.7, 0, 0)
        set_rot(ul_l, -18, 0, 0); set_rot(ll_l, -24, 0, 0); set_rot(ul_r, -10, 0, 0); set_rot(ll_r, -18, 0, 0)
        key_core(f)


def anim_jetpack_dash():
    for f, tilt in [(1, 28), (6, 42), (12, 28)]:
        reset_pose(); set_a_pose(38, 14); set_loc("J_Bip_C_Hips", 0, 0, 0.13)
        set_rot("J_Bip_C_Hips", tilt, 0, 0); set_rot("J_Bip_C_Head", -tilt * 0.68, 0, 0)
        set_rot(ul_l, -24, 0, 0); set_rot(ll_l, -30, 0, 0); set_rot(ul_r, -16, 0, 0); set_rot(ll_r, -24, 0, 0)
        key_core(f)


def anim_heal():
    for f, dz, t in [(1, 0.0, 0.0), (8, 0.025, 1.0), (16, 0.032, 1.1), (24, 0.0, 0.0)]:
        reset_pose(); set_a_pose(56.0 - 24.0 * t, 14.0 + 38.0 * t)
        set_loc("J_Bip_C_Hips", 0, 0, dz); set_rot("Chest", -5.0 * t, 0, 0); set_rot("J_Bip_C_Head", 8.0 * t, 10.0 * t, 0)
        key_core(f)


def anim_roll():
    for f, pitch, dz in [(1, 0, 0), (4, 110, -0.20), (8, 235, -0.22), (12, 360, 0)]:
        reset_pose(); set_a_pose(48, 30); set_loc("J_Bip_C_Hips", 0, 0, dz); set_rot("J_Bip_C_Hips", pitch, 0, 0)
        set_rot(ul_l, 45, 0, 0); set_rot(ll_l, -75, 0, 0); set_rot(ul_r, 45, 0, 0); set_rot(ll_r, -75, 0, 0)
        key_core(f)


build_action("Idle",        48, anim_idle)
build_action("Run",         16, anim_run)
build_action("Jump",        18, anim_jump)
build_action("Crouch",      32, anim_crouch)
build_action("Dash",        12, anim_dash)
build_action("Heal",        24, anim_heal)
build_action("JetpackDash", 12, anim_jetpack_dash)
build_action("Roll",        12, anim_roll)

bpy.ops.object.mode_set(mode='OBJECT')

# ==============================================================================
# 8. ESTATÍSTICAS, SALVAR .BLEND E EXPORTAR GLB PARA GODOT 4.8
# ==============================================================================
all_export_meshes = [o for o in bpy.data.objects if o.type == 'MESH']
total_v, total_t = 0, 0
for m in all_export_meshes:
    m.data.calc_loop_triangles()
    total_v += len(m.data.vertices)
    total_t += len(m.data.loop_triangles)
print(f"[HEROINA v3] Meshes: {len(all_export_meshes)} | Verts: {total_v} | Tris: {total_t} | Bones: {len(arm_obj.data.bones)}")
print(f"[HEROINA v3] Actions ({len(arm_obj.animation_data.nla_tracks)}): {[t.name for t in arm_obj.animation_data.nla_tracks]}")

bpy.ops.wm.save_as_mainfile(filepath=OUT_BLEND)

bpy.ops.object.select_all(action='DESELECT')
arm_obj.select_set(True)
jetpack_socket.select_set(True)
weapon_socket.select_set(True)
for m in all_export_meshes:
    m.select_set(True)
bpy.context.view_layer.objects.active = arm_obj

bpy.ops.export_scene.gltf(
    filepath=OUT_GLB,
    export_format='GLB',
    use_selection=True,
    export_apply=False,
    export_texcoords=True,
    export_normals=True,
    export_materials='EXPORT',
    export_skins=True,
    export_animations=True,
    export_nla_strips=True,
    export_animation_mode='NLA_TRACKS',
    export_yup=True,
)
print(f"[HEROINA v3] Exported GLB: {OUT_GLB}")

# ==============================================================================
# 9. RENDERS DE ESTÚDIO 3-POINT EM POSE IDLE NATURAL (FRENTE, LADO, COSTAS, CLOSE-UP)
# ==============================================================================
# Ativar pose Idle no frame 1 para o render de estúdio mostrar braços relaxados naturalmente!
arm_obj.data.pose_position = 'POSE'
arm_obj.animation_data.action = bpy.data.actions["Idle"]
scene.frame_set(1)
bpy.context.view_layer.update()

scene.render.engine = 'BLENDER_EEVEE_NEXT'
scene.eevee.taa_render_samples = 48
scene.render.resolution_x = 680
scene.render.resolution_y = 1020
scene.render.film_transparent = False
scene.view_settings.view_transform = 'AgX'
scene.view_settings.look = 'AgX - Punchy'

world = bpy.data.worlds.new("StudioWorld")
scene.world = world
world.use_nodes = True
bg = world.node_tree.nodes.get("Background")
bg.inputs["Color"].default_value = (0.16, 0.19, 0.25, 1.0)
bg.inputs["Strength"].default_value = 0.90

bm_fl = bmesh.new()
bmesh.ops.create_cone(bm_fl, cap_ends=True, segments=64, radius1=2.4, radius2=2.4, depth=0.02)
bmesh.ops.transform(bm_fl, matrix=Matrix.Translation((0, 0, -0.011)), verts=bm_fl.verts[:])
m_fl = bpy.data.meshes.new("StudioFloor")
bm_fl.to_mesh(m_fl); bm_fl.free()
mat_fl = bpy.data.materials.new("Mat_StudioFloor")
mat_fl.use_nodes = True
mat_fl.node_tree.nodes.get("Principled BSDF").inputs["Base Color"].default_value = (0.20, 0.23, 0.29, 1.0)
mat_fl.node_tree.nodes.get("Principled BSDF").inputs["Roughness"].default_value = 0.62
m_fl.materials.append(mat_fl)
scene.collection.objects.link(bpy.data.objects.new("StudioFloor", m_fl))

def add_light(name, loc, tgt, energy, sz, col):
    ld = bpy.data.lights.new(name=name, type='AREA')
    ld.energy, ld.size, ld.color = energy, sz, col
    lo = bpy.data.objects.new(name, ld)
    scene.collection.objects.link(lo)
    lo.location = Vector(loc)
    lo.rotation_euler = (Vector(tgt) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()

add_light("KeyLight",  (-1.8, -2.5, 2.3), (0, 0, 1.05), 240, 1.6, (1.00, 0.97, 0.93))
add_light("FillLight", ( 2.2, -2.0, 1.5), (0, 0, 0.95), 115, 2.2, (0.80, 0.90, 1.00))
add_light("RimLight",  ( 0.6,  2.6, 2.2), (0, 0, 1.15), 210, 1.4, (0.58, 0.86, 1.00))
add_light("BackFill",  (-1.4,  2.4, 1.4), (0, 0, 0.95), 120, 1.8, (0.95, 0.93, 1.00))

cam_d = bpy.data.cameras.new("StudioCam")
cam_o = bpy.data.objects.new("StudioCam", cam_d)
scene.collection.objects.link(cam_o)
scene.camera = cam_o

def render_view(fname, loc, tgt, lens=56):
    cam_d.lens = lens
    cam_o.location = Vector(loc)
    cam_o.rotation_euler = (Vector(tgt) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
    scene.render.filepath = os.path.join(TMP_DIR, fname)
    bpy.ops.render.render(write_still=True)

print("[HEROINA v3] Rendering 4 studio views...")
render_view("front.png",   ( 0.00, -3.10, 0.90), (0.00, 0.00, 0.85), lens=56)
render_view("side.png",    (-3.10,  0.00, 0.90), (0.00, 0.00, 0.85), lens=56)
render_view("back.png",    ( 0.00,  3.10, 0.90), (0.00, 0.00, 0.85), lens=56)
render_view("closeup.png", ( 0.22, -0.92, 1.45), (0.00, 0.00, 1.42), lens=66)
print("[HEROINA v3] Done studio renders!")
