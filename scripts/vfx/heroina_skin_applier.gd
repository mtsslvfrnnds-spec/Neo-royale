class_name HeroinaSkinApplier
extends Object
## v6: Aplica paletas PBR + acessórios 3D exclusivos (BoneAttachment3D) para as 4 Heroínas,
## addons 3D exclusivos nas Skins de Jetpack e Skins PBR ao vivo nas 5 Armas 3D,
## além de centralizar os metadados das Habilidades Únicas (Passiva + Ativa).

class _EclipseHaloRotator extends Node3D:
	var spin_speed: float = 0.55

	func _process(delta: float) -> void:
		rotate_z(spin_speed * delta)


const CHARACTER_ACCESSORIES: Dictionary = {
	"char_ayla": "res://assets/characters/accessories/ayla_headset.glb",
	"char_kira": "res://assets/characters/accessories/kira_cyber_kit.glb",
	"char_sora": "res://assets/characters/accessories/sora_valkyrie_kit.glb",
	"char_nyx": "res://assets/characters/accessories/nyx_eclipse_kit.glb",
}

const JETPACK_ADDONS: Dictionary = {
	"jetpack_universal": "",
	"jetpack_onda_ciano": "res://assets/equipment/accessories/jetpack_addon_onda.glb",
	"jetpack_bp_onda": "res://assets/equipment/accessories/jetpack_addon_onda.glb",
	"jetpack_valkiria": "res://assets/equipment/accessories/jetpack_addon_valkiria.glb",
	"jetpack_eclipse_nova": "res://assets/equipment/accessories/jetpack_addon_eclipse.glb",
	"jetpack_bp_apex": "res://assets/equipment/accessories/jetpack_addon_eclipse.glb",
}

const CHARACTER_ABILITIES: Dictionary = {
	"char_ayla": {
		"passive_name": "Recarga Dinâmica",
		"passive_desc": "Recarga do Jetpack +15% mais rápida após Slide ou Esquiva.",
		"active_name": "Sprint Turbo",
		"active_short": "TURBO",
		"active_cd": 18.0,
		"active_duration": 5.0,
		"active_desc": "+35% velocidade por 5s e restaura 1 carga de Jetpack imediatamente.",
		"accent": Color("#38BDF8"),
	},
	"char_kira": {
		"passive_name": "Mãos Rápidas",
		"passive_desc": "Recarga de arma +15% mais rápida e +12% velocidade agachada.",
		"active_name": "Pulso Radar",
		"active_short": "RADAR",
		"active_cd": 20.0,
		"active_duration": 6.0,
		"active_desc": "Pulso ciano (65m) revela inimigos no minimapa e destaca bots por 6s.",
		"accent": Color("#22F2E8"),
	},
	"char_sora": {
		"passive_name": "Asas Solares",
		"passive_desc": "+20% duração do voo de Jetpack e +10 Escudo ao pousar.",
		"active_name": "Escudo Solar",
		"active_short": "ESCUDO",
		"active_cd": 22.0,
		"active_duration": 2.5,
		"active_desc": "Concede imediatamente +45 de Escudo com aura dourada.",
		"accent": Color("#F59E0B"),
	},
	"char_nyx": {
		"passive_name": "Ceifadora Eclipse",
		"passive_desc": "Cada eliminação restaura automaticamente +25 HP e +25 Escudo.",
		"active_name": "Salto Eclipse",
		"active_short": "ECLIPSE",
		"active_cd": 20.0,
		"active_duration": 4.0,
		"active_desc": "Dash tático (~14m) com 0,6s invulnerável e +15% dano por 4s.",
		"accent": Color("#FACC15"),
	},
}

const CHARACTER_PALETTES: Dictionary = {
	"char_ayla": {
		"tag": "AYLA",
		"hair": Color("#2E5CB8"),
		"hair_rough": 0.42,
		"iris": Color("#38BDF8"),
		"suit": Color("#1E304D"),
		"bottoms": Color("#162338"),
		"shoes": Color("#1E293B"),
		"wrist": Color("#38BDF8"),
		"holo": Color("#38BDF8"),
		"emissive": Color("#16D3C9"),
		"emissive_energy": 0.45,
	},
	"char_kira": {
		"tag": "KIRA",
		"hair": Color("#67E8F9"),
		"hair_rough": 0.32,
		"iris": Color("#22F2E8"),
		"suit": Color("#0F243B"),
		"bottoms": Color("#091526"),
		"shoes": Color("#0E2238"),
		"wrist": Color("#16D3C9"),
		"holo": Color("#46F4EA"),
		"emissive": Color("#22F2E8"),
		"emissive_energy": 1.15,
	},
	"char_sora": {
		"tag": "SORA",
		"hair": Color("#D96B27"),
		"hair_rough": 0.34,
		"iris": Color("#F59E0B"),
		"suit": Color("#F4F6FA"),
		"bottoms": Color("#D8C39E"),
		"shoes": Color("#C28A2E"),
		"wrist": Color("#F59E0B"),
		"holo": Color("#FBBF24"),
		"emissive": Color("#F59E0B"),
		"emissive_energy": 0.95,
	},
	"char_nyx": {
		"tag": "NYX",
		"hair": Color("#E8EDF7"),
		"hair_rough": 0.28,
		"iris": Color("#FACC15"),
		"suit": Color("#0F121B"),
		"bottoms": Color("#0A0C14"),
		"shoes": Color("#161A26"),
		"wrist": Color("#FACC15"),
		"holo": Color("#FACC15"),
		"emissive": Color("#FACC15"),
		"emissive_energy": 1.45,
	},
}

const JETPACK_PALETTES: Dictionary = {
	"jetpack_universal": {
		"white": Color("#E8EEF5"),
		"dark": Color("#273447"),
		"glow": Color("#38BDF8"),
		"orange": Color("#F97316"),
		"straps": Color("#1E293B"),
		"energy": 1.4,
	},
	"jetpack_onda_ciano": {
		"white": Color("#142C4A"),
		"dark": Color("#0A1626"),
		"glow": Color("#46F4EA"),
		"orange": Color("#0EA5E9"),
		"straps": Color("#0F243A"),
		"energy": 2.2,
	},
	"jetpack_bp_onda": {
		"white": Color("#142C4A"),
		"dark": Color("#0A1626"),
		"glow": Color("#46F4EA"),
		"orange": Color("#0EA5E9"),
		"straps": Color("#0F243A"),
		"energy": 2.2,
	},
	"jetpack_valkiria": {
		"white": Color("#F5F3FF"),
		"dark": Color("#3B1663"),
		"glow": Color("#E879F9"),
		"orange": Color("#F59E0B"),
		"straps": Color("#2B1148"),
		"energy": 2.3,
	},
	"jetpack_eclipse_nova": {
		"white": Color("#121620"),
		"dark": Color("#080B12"),
		"glow": Color("#FACC15"),
		"orange": Color("#EAB308"),
		"straps": Color("#1C202C"),
		"energy": 2.8,
	},
	"jetpack_bp_apex": {
		"white": Color("#121620"),
		"dark": Color("#080B12"),
		"glow": Color("#FACC15"),
		"orange": Color("#EAB308"),
		"straps": Color("#1C202C"),
		"energy": 2.8,
	},
}

const WEAPON_PALETTES: Dictionary = {
	"weapon_carbono": {
		"armor": Color("#252B36"),
		"gunmetal": Color("#141820"),
		"frame": Color("#343E4E"),
		"rubber": Color("#0E1117"),
		"accent": Color("#94A3B8"),
		"glow": Color("#38BDF8"),
		"lens": Color("#38BDF8"),
		"metallic": 0.62,
		"roughness": 0.38,
		"energy": 0.9,
	},
	"weapon_pulso_ciano": {
		"armor": Color("#122B4A"),
		"gunmetal": Color("#0A1626"),
		"frame": Color("#1D436E"),
		"rubber": Color("#0B1320"),
		"accent": Color("#22F2E8"),
		"glow": Color("#22F2E8"),
		"lens": Color("#38BDF8"),
		"metallic": 0.58,
		"roughness": 0.28,
		"energy": 2.5,
	},
	"weapon_ambar_solar": {
		"armor": Color("#F3F5FA"),
		"gunmetal": Color("#2E2418"),
		"frame": Color("#D99B26"),
		"rubber": Color("#1E1A16"),
		"accent": Color("#F59E0B"),
		"glow": Color("#FBBF24"),
		"lens": Color("#F59E0B"),
		"metallic": 0.78,
		"roughness": 0.24,
		"energy": 2.7,
	},
	"weapon_supernova": {
		"armor": Color("#10131C"),
		"gunmetal": Color("#080A10"),
		"frame": Color("#3A2A52"),
		"rubber": Color("#090B11"),
		"accent": Color("#FACC15"),
		"glow": Color("#FACC15"),
		"lens": Color("#F59E0B"),
		"metallic": 0.85,
		"roughness": 0.20,
		"energy": 3.4,
	},
}


static func get_character_tag(char_id: String) -> String:
	if CHARACTER_PALETTES.has(char_id):
		return str((CHARACTER_PALETTES[char_id] as Dictionary).get("tag", "AYLA"))
	return "AYLA"


static func get_character_ability(char_id: String) -> Dictionary:
	var key := char_id if CHARACTER_ABILITIES.has(char_id) else "char_ayla"
	return (CHARACTER_ABILITIES[key] as Dictionary).duplicate(true)


static func apply_character_skin(hero_root: Node, char_id: String) -> void:
	if hero_root == null:
		return
	var key := char_id if CHARACTER_PALETTES.has(char_id) else "char_ayla"
	var pal: Dictionary = CHARACTER_PALETTES[key]

	_clear_tagged_nodes(hero_root, "V6SkinAccessory")

	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(hero_root, meshes, "V6SkinAccessory")
	for mi in meshes:
		if mi.mesh == null:
			continue
		var surf_count := mi.mesh.get_surface_count()
		for i in range(surf_count):
			var base_mat := mi.get_active_material(i)
			if base_mat == null:
				continue
			var mname := base_mat.resource_name
			if mname == "" and mi.mesh != null:
				var sm := mi.mesh.surface_get_material(i)
				if sm != null:
					mname = sm.resource_name
			if not (base_mat is StandardMaterial3D):
				continue
			var smat := (base_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
			var changed := false
			if mname.contains("HAIR") or mname.contains("Hair"):
				smat.albedo_color = pal["hair"]
				smat.roughness = float(pal["hair_rough"])
				if key == "char_sora" or key == "char_nyx":
					smat.albedo_texture = null
					smat.metallic = 0.14 if key == "char_nyx" else 0.08
				if key == "char_kira":
					smat.emission_enabled = true
					smat.emission = pal["emissive"]
					smat.emission_energy_multiplier = 0.18
				elif key == "char_nyx":
					smat.emission_enabled = true
					smat.emission = Color("#CBD5E1")
					smat.emission_energy_multiplier = 0.08
				else:
					smat.emission_enabled = false
				changed = true
			elif mname.contains("EyeIris"):
				smat.albedo_color = pal["iris"]
				smat.emission_enabled = true
				smat.emission = pal["iris"]
				smat.emission_energy_multiplier = 0.28
				changed = true
			elif mname == "Mat_Heroina_Suit":
				smat.albedo_color = pal["suit"]
				smat.metallic = 0.28 if key == "char_nyx" else 0.12
				changed = true
			elif mname == "Mat_Heroina_Bottoms":
				smat.albedo_color = pal["bottoms"]
				changed = true
			elif mname == "Mat_Heroina_Shoes":
				smat.albedo_color = pal["shoes"]
				changed = true
			elif mname == "Mat_Heroina_WristBand":
				smat.albedo_color = pal["wrist"]
				changed = true
			elif mname == "Mat_Heroina_HoloPanel":
				smat.albedo_color = pal["holo"]
				smat.emission_enabled = true
				smat.emission = pal["emissive"]
				smat.emission_energy_multiplier = float(pal["emissive_energy"])
				changed = true
			if changed:
				mi.set_surface_override_material(i, smat)

	var acc_path := str(CHARACTER_ACCESSORIES.get(key, ""))
	if acc_path == "" or not ResourceLoader.exists(acc_path):
		return
	var skel := _find_skeleton(hero_root)
	if skel == null:
		return
	var ps := load(acc_path) as PackedScene
	if ps == null:
		return
	var kit_root := ps.instantiate()
	if kit_root == null:
		return

	var attach_children: Array[Node] = []
	for c in kit_root.get_children():
		attach_children.append(c)

	for group_node in attach_children:
		var gname := str(group_node.name)
		if not gname.begins_with("Attach_"):
			continue
		var bone_name := gname.substr("Attach_".length())
		if skel.find_bone(bone_name) == -1:
			continue
		var ba := BoneAttachment3D.new()
		ba.name = "V6SkinAccessory_" + bone_name
		ba.bone_name = bone_name
		skel.add_child(ba)

		kit_root.remove_child(group_node)
		_clear_owners_recursive(group_node)
		ba.add_child(group_node)
		if group_node is Node3D:
			(group_node as Node3D).transform = Transform3D.IDENTITY

		var halo := group_node.find_child("EclipseHaloSpinner", true, false) as Node3D
		if halo != null:
			var rot := _EclipseHaloRotator.new()
			rot.name = "EclipseHaloRotator"
			rot.transform = halo.transform
			var halo_parent := halo.get_parent()
			var halo_children: Array[Node] = []
			for hc in halo.get_children():
				halo_children.append(hc)
			for hc in halo_children:
				halo.remove_child(hc)
				_clear_owners_recursive(hc)
				rot.add_child(hc)
			halo_parent.add_child(rot)
			halo_parent.remove_child(halo)
			halo.free()

	kit_root.free()


static func apply_jetpack_skin(jetpack_root: Node, skin_id: String) -> void:
	if jetpack_root == null:
		return
	var key := skin_id if JETPACK_PALETTES.has(skin_id) else "jetpack_universal"
	var pal: Dictionary = JETPACK_PALETTES[key]

	_clear_tagged_nodes(jetpack_root, "V6JetpackAddon")

	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(jetpack_root, meshes, "V6JetpackAddon")
	for mi in meshes:
		if mi.mesh == null:
			continue
		var surf_count := mi.mesh.get_surface_count()
		for i in range(surf_count):
			var base_mat := mi.get_active_material(i)
			if base_mat == null or not (base_mat is StandardMaterial3D):
				continue
			var mname := base_mat.resource_name
			if mname == "" and mi.mesh != null:
				var sm := mi.mesh.surface_get_material(i)
				if sm != null:
					mname = sm.resource_name
			var smat := (base_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
			var changed := false
			if mname == "Mat_Jetpack_White":
				smat.albedo_color = pal["white"]
				smat.metallic = 0.48 if (key == "jetpack_eclipse_nova" or key == "jetpack_bp_apex") else 0.22
				smat.roughness = 0.26 if key != "jetpack_universal" else 0.42
				changed = true
			elif mname == "Mat_Jetpack_DarkMetal":
				smat.albedo_color = pal["dark"]
				smat.metallic = 0.68
				changed = true
			elif mname == "Mat_Jetpack_CyanGlow":
				smat.albedo_color = pal["glow"]
				smat.emission_enabled = true
				smat.emission = pal["glow"]
				smat.emission_energy_multiplier = float(pal["energy"])
				changed = true
			elif mname == "Mat_Jetpack_Orange":
				smat.albedo_color = pal["orange"]
				changed = true
			elif mname == "Mat_Jetpack_Straps":
				smat.albedo_color = pal["straps"]
				changed = true
			if changed:
				mi.set_surface_override_material(i, smat)

	var addon_path := str(JETPACK_ADDONS.get(key, ""))
	if addon_path != "" and ResourceLoader.exists(addon_path):
		var ps := load(addon_path) as PackedScene
		if ps != null:
			var inst := ps.instantiate() as Node3D
			if inst != null:
				inst.name = "V6JetpackAddon"
				jetpack_root.add_child(inst)
				inst.transform = Transform3D.IDENTITY


static func apply_weapon_skin(weapon_root: Node, weapon_skin_id: String) -> void:
	if weapon_root == null:
		return
	var key := weapon_skin_id if WEAPON_PALETTES.has(weapon_skin_id) else "weapon_carbono"
	var pal: Dictionary = WEAPON_PALETTES[key]
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(weapon_root, meshes, "")
	for mi in meshes:
		if mi.mesh == null:
			continue
		var surf_count := mi.mesh.get_surface_count()
		for i in range(surf_count):
			var base_mat := mi.get_active_material(i)
			if base_mat == null or not (base_mat is StandardMaterial3D):
				continue
			var mname := base_mat.resource_name
			if mname == "" and mi.mesh != null:
				var sm := mi.mesh.surface_get_material(i)
				if sm != null:
					mname = sm.resource_name
			var smat := (base_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
			var changed := false
			if mname == "Mat_ArmorWhite":
				smat.albedo_color = pal["armor"]
				smat.metallic = float(pal["metallic"]) * 0.65
				smat.roughness = float(pal["roughness"])
				changed = true
			elif mname == "Mat_GunmetalDark":
				smat.albedo_color = pal["gunmetal"]
				smat.metallic = float(pal["metallic"])
				smat.roughness = float(pal["roughness"]) + 0.08
				changed = true
			elif mname == "Mat_FrameSlate":
				smat.albedo_color = pal["frame"]
				smat.metallic = float(pal["metallic"])
				smat.roughness = float(pal["roughness"])
				changed = true
			elif mname == "Mat_RubberDark":
				smat.albedo_color = pal["rubber"]
				smat.roughness = 0.72
				changed = true
			elif mname == "Mat_AccentOrange":
				smat.albedo_color = pal["accent"]
				smat.metallic = 0.45
				smat.roughness = 0.25
				if key != "weapon_carbono":
					smat.emission_enabled = true
					smat.emission = pal["accent"]
					smat.emission_energy_multiplier = float(pal["energy"]) * 0.45
				else:
					smat.emission_enabled = false
				changed = true
			elif mname == "Mat_GlowCyan":
				smat.albedo_color = pal["glow"]
				smat.emission_enabled = true
				smat.emission = pal["glow"]
				smat.emission_energy_multiplier = float(pal["energy"])
				changed = true
			elif mname == "Mat_OpticLens":
				smat.albedo_color = pal["lens"]
				smat.emission_enabled = true
				smat.emission = pal["lens"]
				smat.emission_energy_multiplier = float(pal["energy"]) * 0.75
				changed = true
			if changed:
				mi.set_surface_override_material(i, smat)


static func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for c in node.get_children():
		var found := _find_skeleton(c)
		if found != null:
			return found
	return null


static func _clear_tagged_nodes(node: Node, prefix: String) -> void:
	var to_remove: Array[Node] = []
	_find_tagged(node, prefix, to_remove)
	for n in to_remove:
		if is_instance_valid(n):
			var p := n.get_parent()
			if p != null:
				p.remove_child(n)
			n.free()


static func _find_tagged(node: Node, prefix: String, out: Array[Node]) -> void:
	for c in node.get_children():
		if str(c.name).begins_with(prefix):
			out.append(c)
		else:
			_find_tagged(c, prefix, out)


static func _collect_meshes(node: Node, out: Array[MeshInstance3D], skip_prefix: String = "") -> void:
	if skip_prefix != "" and str(node.name).begins_with(skip_prefix):
		return
	if node is MeshInstance3D:
		out.append(node as MeshInstance3D)
	for c in node.get_children():
		_collect_meshes(c, out, skip_prefix)


static func _clear_owners_recursive(node: Node) -> void:
	node.owner = null
	for c in node.get_children():
		_clear_owners_recursive(c)
