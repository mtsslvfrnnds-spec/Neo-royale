extends Node
## Sistema persistente de Inventário, Personagens, Itens com Raridades e Missões Diárias do Neo Royale (v5).
## Salva e carrega em user://neo_royale_inventory.json.

signal inventory_changed
signal equipment_changed(slot: String, item_id: String)
signal coins_changed(new_coins: int)
signal missions_changed

const SAVE_PATH: String = "user://neo_royale_inventory.json"
const DEFAULT_COINS: int = 2500
const JETPACK_UNIVERSAL_ID: String = "jetpack_universal"
const JETPACK_UNIVERSAL_MODEL: String = "res://assets/equipment/jetpack_universal.glb"
const HEROINA_MODEL: String = "res://assets/characters/heroina.glb"

## Slots oficiais da arquitetura Neo Royale v5
const EQUIPMENT_SLOTS: Array[Dictionary] = [
	{"id": "character", "label": "Personagem", "tab": "PERSONAGENS", "empty_label": "Ayla"},
	{"id": "jetpack_skin", "label": "Skin de Jetpack", "tab": "JETPACKS", "empty_label": "Sem Jetpack"},
	{"id": "weapon_skin", "label": "Skin de Arma", "tab": "ARMAS", "empty_label": "Carbono Padrão"},
	{"id": "emblem", "label": "Emblema", "tab": "EMBLEMAS", "empty_label": "Recruta"},
]

## Catálogo oficial v5 com raridades (comum / raro / epico / lendario)
const CATALOG: Dictionary = {
	# === 4 PERSONAGENS JOGÁVEIS (Rig Heroína v3 + 20 animações + física de cabelo) ===
	"char_ayla": {
		"id": "char_ayla",
		"name": "Ayla",
		"subtitle": "Patrulheira Tática",
		"category": "character",
		"slot": "character",
		"shop_tab": "characters",
		"rarity": "comum",
		"price": 0,
		"price_coins": 0,
		"icon_path": "res://assets/ui/catalog/char_ayla.png",
		"model_path": HEROINA_MODEL,
		"tag": "AYLA",
		"role": "Assalto / Mobilidade",
		"passive": "Recarga do Jetpack +8% mais rápida após Slide.",
		"desc": "Base oficial do Neo Royale: cabelo azul-safira e uniforme tático clássico da vanguarda da Ilha Verde.",
		"description": "Base oficial do Neo Royale: cabelo azul-safira e uniforme tático clássico da vanguarda da Ilha Verde.",
	},
	"char_kira": {
		"id": "char_kira",
		"name": "Kira Neon",
		"subtitle": "Infiltradora Cyberpunk",
		"category": "character",
		"slot": "character",
		"shop_tab": "characters",
		"rarity": "raro",
		"price": 800,
		"price_coins": 800,
		"icon_path": "res://assets/ui/catalog/char_kira.png",
		"model_path": HEROINA_MODEL,
		"tag": "KIRA",
		"role": "Reconhecimento / Veloz",
		"passive": "Visor ciano destaca suprimentos e inimigos próximos.",
		"desc": "Cabelo prata-gelo com brilho ciano e traje tático cyberpunk calibrado para combates urbanos.",
		"description": "Cabelo prata-gelo com brilho ciano e traje tático cyberpunk calibrado para combates urbanos.",
	},
	"char_sora": {
		"id": "char_sora",
		"name": "Sora Solar",
		"subtitle": "Valquíria Dourada",
		"category": "character",
		"slot": "character",
		"shop_tab": "characters",
		"rarity": "epico",
		"price": 1500,
		"price_coins": 1500,
		"icon_path": "res://assets/ui/catalog/char_sora.png",
		"model_path": HEROINA_MODEL,
		"tag": "SORA",
		"role": "Suporte Aéreo",
		"passive": "Recuperação de escudo aprimorada após pousar de voo.",
		"desc": "Cabelo ruivo-dourado vibrante com armadura leve branca & dourada inspirada em unidades orbitais.",
		"description": "Cabelo ruivo-dourado vibrante com armadura leve branca & dourada inspirada em unidades orbitais.",
	},
	"char_nyx": {
		"id": "char_nyx",
		"name": "Nyx Eclipse",
		"subtitle": "Agente NOVA STUDIO",
		"category": "character",
		"slot": "character",
		"shop_tab": "characters",
		"rarity": "lendario",
		"price": 2400,
		"price_coins": 2400,
		"icon_path": "res://assets/ui/catalog/char_nyx.png",
		"model_path": HEROINA_MODEL,
		"tag": "NYX",
		"role": "Elite Lendária",
		"passive": "Aura Eclipse dourada nos propulsores e interface de combate.",
		"desc": "Cabelo branco-platinado e traje preto fosco & prata com emblema oficial Eclipse da NOVA STUDIO.",
		"description": "Cabelo branco-platinado e traje preto fosco & prata com emblema oficial Eclipse da NOVA STUDIO.",
	},

	# === 4 SKINS 3D DE JETPACK ===
	"jetpack_universal": {
		"id": "jetpack_universal",
		"name": "Jetpack Padrão",
		"category": "jetpack",
		"slot": "jetpack_skin",
		"shop_tab": "jetpack_skins",
		"rarity": "comum",
		"price": 0,
		"price_coins": 0,
		"icon_path": "res://assets/ui/catalog/jetpack_padrao.png",
		"model_path": JETPACK_UNIVERSAL_MODEL,
		"desc": "Propulsor tático padrão com 4 bicos e asas retráteis. Encaixa no JetpackSocket.",
		"description": "Propulsor tático padrão com 4 bicos e asas retráteis. Encaixa no JetpackSocket.",
	},
	"jetpack_onda_ciano": {
		"id": "jetpack_onda_ciano",
		"name": "Jetpack Onda Ciano",
		"category": "jetpack",
		"slot": "jetpack_skin",
		"shop_tab": "jetpack_skins",
		"rarity": "raro",
		"price": 650,
		"price_coins": 650,
		"icon_path": "res://assets/ui/catalog/jetpack_onda_ciano.png",
		"model_path": JETPACK_UNIVERSAL_MODEL,
		"desc": "Chassi azul-marinho com núcleo de plasma ciano de alta luminosidade.",
		"description": "Chassi azul-marinho com núcleo de plasma ciano de alta luminosidade.",
	},
	"jetpack_valkiria": {
		"id": "jetpack_valkiria",
		"name": "Jetpack Valquíria",
		"category": "jetpack",
		"slot": "jetpack_skin",
		"shop_tab": "jetpack_skins",
		"rarity": "epico",
		"price": 1200,
		"price_coins": 1200,
		"icon_path": "res://assets/ui/catalog/jetpack_valkiria.png",
		"model_path": JETPACK_UNIVERSAL_MODEL,
		"desc": "Acabamento pérola e violeta neon com propulsores magenta de alta altitude.",
		"description": "Acabamento pérola e violeta neon com propulsores magenta de alta altitude.",
	},
	"jetpack_eclipse_nova": {
		"id": "jetpack_eclipse_nova",
		"name": "Jetpack Eclipse Nova",
		"category": "jetpack",
		"slot": "jetpack_skin",
		"shop_tab": "jetpack_skins",
		"rarity": "lendario",
		"price": 2000,
		"price_coins": 2000,
		"icon_path": "res://assets/ui/catalog/jetpack_eclipse_nova.png",
		"model_path": JETPACK_UNIVERSAL_MODEL,
		"desc": "Edição Lendária NOVA STUDIO em obsidiana fosca e ouro solar.",
		"description": "Edição Lendária NOVA STUDIO em obsidiana fosca e ouro solar.",
	},

	# === 4 SKINS DE ARMAS ===
	"weapon_carbono": {
		"id": "weapon_carbono",
		"name": "Acabamento Carbono",
		"category": "weapon_skin",
		"slot": "weapon_skin",
		"shop_tab": "weapon_skins",
		"rarity": "comum",
		"price": 0,
		"price_coins": 0,
		"icon_path": "res://assets/ui/catalog/weapon_carbono.png",
		"desc": "Revestimento tático em fibra de carbono fosca para todo o arsenal.",
		"description": "Revestimento tático em fibra de carbono fosca para todo o arsenal.",
	},
	"weapon_pulso_ciano": {
		"id": "weapon_pulso_ciano",
		"name": "Pulso Ciano",
		"category": "weapon_skin",
		"slot": "weapon_skin",
		"shop_tab": "weapon_skins",
		"rarity": "raro",
		"price": 600,
		"price_coins": 600,
		"icon_path": "res://assets/ui/catalog/weapon_pulso_ciano.png",
		"desc": "Trilhos energizados em azul ciano com mira holográfica sincronizada.",
		"description": "Trilhos energizados em azul ciano com mira holográfica sincronizada.",
	},
	"weapon_ambar_solar": {
		"id": "weapon_ambar_solar",
		"name": "Âmbar Solar",
		"category": "weapon_skin",
		"slot": "weapon_skin",
		"shop_tab": "weapon_skins",
		"rarity": "epico",
		"price": 1100,
		"price_coins": 1100,
		"icon_path": "res://assets/ui/catalog/weapon_ambar_solar.png",
		"desc": "Liga ametista com circuitos dourados reativos durante disparos contínuos.",
		"description": "Liga ametista com circuitos dourados reativos durante disparos contínuos.",
	},
	"weapon_supernova": {
		"id": "weapon_supernova",
		"name": "Supernova Eclipse",
		"category": "weapon_skin",
		"slot": "weapon_skin",
		"shop_tab": "weapon_skins",
		"rarity": "lendario",
		"price": 1900,
		"price_coins": 1900,
		"icon_path": "res://assets/ui/catalog/weapon_supernova.png",
		"desc": "Armamento Lendário forjado em titânio negro com núcleo solar incandescente.",
		"description": "Armamento Lendário forjado em titânio negro com núcleo solar incandescente.",
	},

	# === 4 EMBLEMAS / MOCHILAS ===
	"badge_recruta": {
		"id": "badge_recruta",
		"name": "Emblema Recruta",
		"category": "emblem",
		"slot": "emblem",
		"shop_tab": "emblems",
		"rarity": "comum",
		"price": 0,
		"price_coins": 0,
		"icon_path": "res://assets/ui/catalog/badge_recruta.png",
		"desc": "Insígnia padrão de ingresso na operação Ilha Verde.",
		"description": "Insígnia padrão de ingresso na operação Ilha Verde.",
	},
	"badge_tatico": {
		"id": "badge_tatico",
		"name": "Emblema Tático",
		"category": "emblem",
		"slot": "emblem",
		"shop_tab": "emblems",
		"rarity": "raro",
		"price": 450,
		"price_coins": 450,
		"icon_path": "res://assets/ui/catalog/badge_tatico.png",
		"desc": "Distintivo de precisão com retícula ciano para esquadrões ranqueados.",
		"description": "Distintivo de precisão com retícula ciano para esquadrões ranqueados.",
	},
	"badge_valkiria": {
		"id": "badge_valkiria",
		"name": "Emblema Valquíria",
		"category": "emblem",
		"slot": "emblem",
		"shop_tab": "emblems",
		"rarity": "epico",
		"price": 900,
		"price_coins": 900,
		"icon_path": "res://assets/ui/catalog/badge_valkiria.png",
		"desc": "Asas cibernéticas roxas concedidas a especialistas em combate aéreo.",
		"description": "Asas cibernéticas roxas concedidas a especialistas em combate aéreo.",
	},
	"badge_eclipse": {
		"id": "badge_eclipse",
		"name": "Emblema Eclipse",
		"category": "emblem",
		"slot": "emblem",
		"shop_tab": "emblems",
		"rarity": "lendario",
		"price": 1600,
		"price_coins": 1600,
		"icon_path": "res://assets/ui/catalog/badge_eclipse.png",
		"desc": "Símbolo Lendário do Eclipse da NOVA STUDIO em ouro luminoso.",
		"description": "Símbolo Lendário do Eclipse da NOVA STUDIO em ouro luminoso.",
	},

	# === COMPATIBILIDADE COM RECOMPENSAS DO PASSE T05 ===
	"jetpack_bp_onda": {
		"id": "jetpack_bp_onda",
		"name": "Jetpack Onda Ciano (Passe T05)",
		"category": "jetpack",
		"slot": "jetpack_skin",
		"shop_tab": "battle_pass",
		"rarity": "epico",
		"price": 0,
		"price_coins": 0,
		"icon_path": "res://assets/ui/catalog/jetpack_onda_ciano.png",
		"model_path": JETPACK_UNIVERSAL_MODEL,
		"desc": "Recompensa exclusiva do Passe de Batalha Temporada 05.",
		"description": "Recompensa exclusiva do Passe de Batalha Temporada 05.",
	},
	"jetpack_bp_apex": {
		"id": "jetpack_bp_apex",
		"name": "Jetpack Apex Dourado (Passe T05)",
		"category": "jetpack",
		"slot": "jetpack_skin",
		"shop_tab": "battle_pass",
		"rarity": "lendario",
		"price": 0,
		"price_coins": 0,
		"icon_path": "res://assets/ui/catalog/jetpack_eclipse_nova.png",
		"model_path": JETPACK_UNIVERSAL_MODEL,
		"desc": "Edição Lendária nível 20 do Passe de Batalha com propulsores dourados.",
		"description": "Edição Lendária nível 20 do Passe de Batalha com propulsores dourados.",
	},
}

var coins: int = DEFAULT_COINS
var equipped: Dictionary = {}
var owned: Array[String] = []
var daily_missions: Array[Dictionary] = []


func _ready() -> void:
	_reset_defaults()
	load_inventory()


func _reset_defaults() -> void:
	coins = DEFAULT_COINS
	equipped = {
		"character": "char_ayla",
		"jetpack_skin": JETPACK_UNIVERSAL_ID,
		"weapon_skin": "weapon_carbono",
		"emblem": "badge_recruta",
		"outfit_top": "none",
		"outfit_bottom": "none",
		"boots": "none",
		"accessory": "none",
	}
	owned = ["char_ayla", JETPACK_UNIVERSAL_ID, "weapon_carbono", "badge_recruta"]
	daily_missions = [
		{
			"id": "dm_play_match",
			"title": "Jogar 1 partida na Ilha Verde",
			"desc": "Entre na Ilha Verde em qualquer modo clássico ou ranqueado.",
			"progress": 1,
			"target": 1,
			"reward_coins": 150,
			"claimed": false,
		},
		{
			"id": "dm_open_crates",
			"title": "Abrir 2 Baús de Loot",
			"desc": "Abra baús táticos de suprimentos espalhados pelos POIs.",
			"progress": 1,
			"target": 2,
			"reward_coins": 150,
			"claimed": false,
		},
		{
			"id": "dm_eliminations",
			"title": "Fazer 3 eliminações",
			"desc": "Elimine adversários durante partidas na Ilha Verde.",
			"progress": 2,
			"target": 3,
			"reward_coins": 200,
			"claimed": false,
		},
		{
			"id": "dm_jetpack_uses",
			"title": "Usar o Jetpack 5 vezes",
			"desc": "Ative impulsos ou dashes com o Jetpack Universal em combate.",
			"progress": 3,
			"target": 5,
			"reward_coins": 150,
			"claimed": false,
		},
	]


func load_inventory() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		save_inventory()
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var txt := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(txt)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var data: Dictionary = parsed

	if data.has("coins"):
		coins = maxi(0, int(data["coins"]))

	if data.has("equipped") and typeof(data["equipped"]) == TYPE_DICTIONARY:
		var eq_in: Dictionary = data["equipped"]
		for k in equipped.keys():
			if eq_in.has(k):
				var val := str(eq_in[k])
				if k == "character" and (val == "base_default" or not CATALOG.has(val)):
					val = "char_ayla"
				equipped[k] = val

	if data.has("owned") and typeof(data["owned"]) == TYPE_ARRAY:
		var owned_arr: Array[String] = []
		for item in data["owned"]:
			var sid := str(item)
			if sid == "base_default":
				sid = "char_ayla"
			if sid != "" and not owned_arr.has(sid):
				owned_arr.append(sid)
		for base_id in ["char_ayla", JETPACK_UNIVERSAL_ID, "weapon_carbono", "badge_recruta"]:
			if not owned_arr.has(base_id):
				owned_arr.append(base_id)
		owned = owned_arr

	if data.has("daily_missions") and typeof(data["daily_missions"]) == TYPE_ARRAY:
		var saved_map: Dictionary = {}
		for m in data["daily_missions"]:
			if typeof(m) == TYPE_DICTIONARY and m.has("id"):
				saved_map[str(m["id"])] = m
		for i in range(daily_missions.size()):
			var mid: String = str(daily_missions[i]["id"])
			if saved_map.has(mid):
				var sm: Dictionary = saved_map[mid]
				daily_missions[i]["progress"] = clampi(int(sm.get("progress", daily_missions[i]["progress"])), 0, int(daily_missions[i]["target"]))
				daily_missions[i]["claimed"] = bool(sm.get("claimed", false))


func save_inventory() -> bool:
	var payload := {
		"coins": coins,
		"equipped": equipped.duplicate(true),
		"owned": owned.duplicate(),
		"daily_missions": daily_missions.duplicate(true),
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(payload, "	"))
	f.close()
	return true


func is_owned(item_id: String) -> bool:
	return owned.has(item_id)


func get_item(item_id: String) -> Dictionary:
	if CATALOG.has(item_id):
		return (CATALOG[item_id] as Dictionary).duplicate(true)
	return {}


func get_equipped(slot: String) -> String:
	return str(equipped.get(slot, "none"))


func get_equipped_character_id() -> String:
	var cid := get_equipped("character")
	return cid if CATALOG.has(cid) else "char_ayla"


func get_equipped_character_tag() -> String:
	var cid := get_equipped_character_id()
	if CATALOG.has(cid):
		return str((CATALOG[cid] as Dictionary).get("tag", "AYLA"))
	return "AYLA"


func get_equipped_jetpack_skin_id() -> String:
	var jp := get_equipped("jetpack_skin")
	return jp if jp != "" and jp != "none" else JETPACK_UNIVERSAL_ID


func is_jetpack_equipped() -> bool:
	var jp := get_equipped("jetpack_skin")
	return jp != "" and jp != "none"


func get_equipped_jetpack_model_path() -> String:
	var jp := get_equipped("jetpack_skin")
	if jp == "" or jp == "none":
		return ""
	if CATALOG.has(jp):
		return str((CATALOG[jp] as Dictionary).get("model_path", JETPACK_UNIVERSAL_MODEL))
	return JETPACK_UNIVERSAL_MODEL


func get_characters() -> Array[Dictionary]:
	var order := ["char_ayla", "char_kira", "char_sora", "char_nyx"]
	var out: Array[Dictionary] = []
	for cid in order:
		if CATALOG.has(cid):
			out.append((CATALOG[cid] as Dictionary).duplicate(true))
	return out


func get_owned_items_for_slot(slot: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for oid in owned:
		if CATALOG.has(oid):
			var entry: Dictionary = CATALOG[oid]
			if str(entry.get("slot", "")) == slot:
				out.append(entry.duplicate(true))
	return out


func get_catalog_items_for_shop_tab(tab_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var order: Array[String] = []
	match tab_id:
		"characters":
			order = ["char_ayla", "char_kira", "char_sora", "char_nyx"]
		"jetpack_skins":
			order = ["jetpack_universal", "jetpack_onda_ciano", "jetpack_valkiria", "jetpack_eclipse_nova"]
		"weapon_skins":
			order = ["weapon_carbono", "weapon_pulso_ciano", "weapon_ambar_solar", "weapon_supernova"]
		"emblems":
			order = ["badge_recruta", "badge_tatico", "badge_valkiria", "badge_eclipse"]
		"all":
			order = [
				"char_kira", "char_sora", "char_nyx",
				"jetpack_onda_ciano", "jetpack_valkiria", "jetpack_eclipse_nova",
				"weapon_pulso_ciano", "weapon_ambar_solar", "weapon_supernova",
				"badge_tatico", "badge_valkiria", "badge_eclipse",
			]
		_:
			for cid in CATALOG.keys():
				var entry: Dictionary = CATALOG[cid]
				if str(entry.get("shop_tab", "")) == tab_id:
					out.append(entry.duplicate(true))
			return out
	for cid in order:
		if CATALOG.has(cid):
			out.append((CATALOG[cid] as Dictionary).duplicate(true))
	return out


func equip_slot(slot: String, item_id: String) -> bool:
	if not equipped.has(slot):
		equipped[slot] = item_id
	if item_id != "none" and not is_owned(item_id):
		return false
	equipped[slot] = item_id
	save_inventory()
	equipment_changed.emit(slot, item_id)
	inventory_changed.emit()
	return true


func unequip_slot(slot: String) -> bool:
	return equip_slot(slot, "none")


func toggle_jetpack_universal() -> bool:
	if is_jetpack_equipped():
		unequip_slot("jetpack_skin")
		return false
	equip_slot("jetpack_skin", JETPACK_UNIVERSAL_ID)
	return true


func add_coins(amount: int) -> void:
	if amount == 0:
		return
	coins = maxi(0, coins + amount)
	save_inventory()
	coins_changed.emit(coins)
	var gs := get_node_or_null("/root/GameState")
	if gs != null:
		gs.coins = maxi(0, int(gs.coins) + amount)
		gs.currency_updated.emit()


func purchase_catalog_item(item_id: String) -> Dictionary:
	if not CATALOG.has(item_id):
		return {"ok": false, "msg": "Item não encontrado no catálogo."}
	if is_owned(item_id):
		return {"ok": false, "msg": "Você já possui este item."}
	var item: Dictionary = CATALOG[item_id]
	var price: int = int(item.get("price", 0))
	if coins < price:
		return {"ok": false, "msg": "Moedas insuficientes (%d necessárias)." % price}
	coins -= price
	owned.append(item_id)
	save_inventory()
	coins_changed.emit(coins)
	inventory_changed.emit()
	var gs := get_node_or_null("/root/GameState")
	if gs != null:
		gs.coins = maxi(0, int(gs.coins) - price)
		gs.currency_updated.emit()
	return {"ok": true, "msg": "%s adquirido com sucesso!" % str(item.get("name", item_id))}


func record_mission_progress(mission_id: String, delta: int = 1) -> void:
	if delta <= 0:
		return
	for i in range(daily_missions.size()):
		var m := daily_missions[i]
		if str(m.get("id", "")) == mission_id:
			var target: int = int(m.get("target", 1))
			var cur: int = int(m.get("progress", 0))
			if cur < target:
				m["progress"] = mini(target, cur + delta)
				daily_missions[i] = m
				save_inventory()
				missions_changed.emit()
			return


func claim_daily_mission(mission_id: String) -> Dictionary:
	for i in range(daily_missions.size()):
		var m := daily_missions[i]
		if str(m.get("id", "")) == mission_id:
			if bool(m.get("claimed", false)):
				return {"ok": false, "msg": "Recompensa já resgatada."}
			if int(m.get("progress", 0)) < int(m.get("target", 1)):
				return {"ok": false, "msg": "Missão ainda em andamento."}
			m["claimed"] = true
			daily_missions[i] = m
			var reward: int = int(m.get("reward_coins", 150))
			add_coins(reward)
			missions_changed.emit()
			return {"ok": true, "reward": reward, "msg": "+%d Moedas resgatadas!" % reward}
	return {"ok": false, "msg": "Missão não encontrada."}


func get_claimable_daily_count() -> int:
	var c := 0
	for m in daily_missions:
		if not bool(m.get("claimed", false)) and int(m.get("progress", 0)) >= int(m.get("target", 1)):
			c += 1
	return c


func grant_reward_item(item_id: String) -> bool:
	if item_id == "":
		return false
	if not owned.has(item_id):
		owned.append(item_id)
		save_inventory()
		inventory_changed.emit()
		return true
	return false
