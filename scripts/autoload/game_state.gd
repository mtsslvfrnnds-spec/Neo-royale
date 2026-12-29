extends Node
## Estado global do jogador, esquadrão, loja, inventário, missões, passe, modos, amigos, correio e configurações.

signal profile_updated
signal currency_updated
signal squad_updated
signal mode_updated
signal inventory_updated
signal missions_updated
signal battle_pass_updated
signal events_updated
signal mail_updated
signal settings_updated
signal match_mode_changed(mode_id: String)
signal account_updated
signal maintenance_changed(active: bool, message: String)

const PROFILE_SAVE_PATH: String = "user://neo_royale_profile.json"

var player_name: String = "Você"
var player_level: int = 28
var player_xp: int = 640
var player_xp_max: int = 1000
var equipped_hero: String = "Heroína"
var hero_title: String = "Paramédica Aventureira"
var rank_points: int = 0
var last_match_report: Dictionary = {}

# Moedas e Gemas (alinhado com a arte oficial do Lobby: 2.629 moedas e 180 gemas)
var coins: int = 2629
var gems: int = 180

# Modo de jogo atual
var selected_mode_id: String = "ranked"
var selected_mode: String = "MODO CLÁSSICO - RANQUEADA"
var team_size: String = "4 TPP"
var selected_map: String = "Ilha Verde"
var server_region: String = "SA"
var ping_ms: int = 24

# Configuração do servidor online Node.js + tela de manutenção
var server_http_url: String = "https://possess-cooling-silly-detection.trycloudflare.com"
var server_ws_url: String = "wss://estimated-early-proceedings-police.trycloudflare.com"
var maintenance_active: bool = false
var maintenance_mode: bool = false
var maintenance_message: String = "Servidores em manutenção programada para atualização da Temporada 05. Voltamos em breve!"
var maintenance_eta: String = "Previsão de retorno: 30 minutos"

# Slots de esquadrão no Lobby (até 4 jogadores; índice 0 é o jogador local)
var squad_slots: Array[Dictionary] = [
	{"name": "Você", "hero": "Heroína", "level": 28, "ready": true, "occupied": true},
	{"name": "", "hero": "", "level": 0, "ready": false, "occupied": false},
	{"name": "", "hero": "", "level": 0, "ready": false, "occupied": false},
	{"name": "", "hero": "", "level": 0, "ready": false, "occupied": false},
]

# Estatísticas de carreira
var career_stats: Dictionary = {
	"matches": 0,
	"wins": 0,
	"kills": 0,
	"deaths": 0,
	"assists": 0,
	"mvps": 0,
	"heals": 0,
	"total_damage": 0,
}

var match_history: Array[Dictionary] = []

# Configurações do jogador
var settings: Dictionary = {
	"graphics_quality": "Alto",
	"sensitivity": 62.0,
	"fov": 85.0,
	"music_volume": 70.0,
	"sfx_volume": 85.0,
	"control_mode": "Toque + Giroscópio",
	"auto_check_updates": true,
	"server_url": "https://estimated-early-proceedings-police.trycloudflare.com",
}

# Loja
var shop_items: Array[Dictionary] = [
	{"id": "skin_jade_cyber", "name": "Heroína Ciber-Médica", "category": "skins", "featured": true, "currency": "gems", "price": 120, "rarity": "Épico", "desc": "Traje futurista neon com visor holográfico EMS."},
	{"id": "skin_jade_solaris", "name": "Heroína Guarda Solar", "category": "skins", "featured": true, "currency": "coins", "price": 1400, "rarity": "Raro", "desc": "Uniforme branco e dourado para combates na Ilha Verde."},
	{"id": "jetpack_turbo_x", "name": "Jetpack Turbo-X Cyan", "category": "jetpacks", "featured": true, "currency": "coins", "price": 950, "rarity": "Épico", "desc": "Propulsores duplos com rastro azul-turquesa."},
	{"id": "jetpack_ems_gold", "name": "Jetpack EMS Dourado", "category": "jetpacks", "featured": false, "currency": "gems", "price": 90, "rarity": "Lendário", "desc": "Edição comemorativa da Temporada 05."},
	{"id": "emote_vitoria_neon", "name": "Dança Vitória Neon", "category": "skins", "featured": false, "currency": "coins", "price": 600, "rarity": "Raro", "desc": "Animação exclusiva para tela de MVP."},
	{"id": "weapon_neo_pulse", "name": "Rifle Pulso Neo", "category": "skins", "featured": false, "currency": "coins", "price": 1100, "rarity": "Épico", "desc": "Pintura ciano metálica com mira holográfica."},
	{"id": "pack_coins_1000", "name": "Pacote 1.000 Moedas", "category": "currency", "featured": false, "currency": "gems", "price": 40, "rarity": "Pacote", "desc": "Converta 40 Gemas em 1.000 Moedas Neo.", "grant_coins": 1000, "grant_gems": 0},
	{"id": "pack_gems_100", "name": "Bônus 100 Gemas", "category": "currency", "featured": true, "currency": "coins", "price": 1500, "rarity": "Oferta", "desc": "Troque 1.500 Moedas por 100 Gemas da Temporada.", "grant_coins": 0, "grant_gems": 100},
]

# Inventário do jogador
var inventory_items: Array[Dictionary] = [
	{"id": "skin_jade_default", "name": "Heroína Paramédica Padrão", "category": "skins", "rarity": "Comum", "desc": "Uniforme clássico verde-água, branco e rosa da Heroína."},
	{"id": "jetpack_ems_default", "name": "Jetpack Duplo EMS", "category": "jetpacks", "rarity": "Comum", "desc": "Propulsor duplo padrão com 2 cargas e recarga de 3s."},
	{"id": "emote_saudacao", "name": "Saudação Aventureira", "category": "emotes", "rarity": "Comum", "desc": "Gesto amigável no lobby e após abates."},
	{"id": "weapon_carabina_01", "name": "Carabina Neo MK-I", "category": "armas", "rarity": "Comum", "desc": "Rifle tático equilibrado de médio alcance."},
]

var equipped_items: Dictionary = {
	"skins": "skin_jade_default",
	"jetpacks": "jetpack_ems_default",
	"emotes": "emote_saudacao",
	"armas": "weapon_carabina_01",
}

# Missões (Diárias, Semanais e Temporada)
var missions: Array[Dictionary] = [
	{"id": "m_daily_1", "tab": "diarias", "title": "Voo Tático", "desc": "Use o Jetpack 10 vezes em partidas", "progress": 10, "target": 10, "reward_coins": 250, "reward_xp": 150, "claimed": false},
	{"id": "m_daily_2", "tab": "diarias", "title": "Médica de Campo", "desc": "Cure aliados ou a si mesmo 5 vezes com a Heroína", "progress": 5, "target": 5, "reward_coins": 300, "reward_xp": 200, "claimed": false},
	{"id": "m_daily_3", "tab": "diarias", "title": "Aquecimento na Ilha Verde", "desc": "Elimine 6 adversários no Modo Clássico", "progress": 4, "target": 6, "reward_coins": 400, "reward_xp": 220, "claimed": false},
	{"id": "m_week_1", "tab": "semanais", "title": "Esquadrão Imbatível", "desc": "Vença 3 partidas em Squad (4 TPP)", "progress": 3, "target": 3, "reward_coins": 800, "reward_xp": 450, "claimed": false},
	{"id": "m_week_2", "tab": "semanais", "title": "Mestre da Esquiva", "desc": "Execute 25 rolamentos táticos em combate", "progress": 18, "target": 25, "reward_coins": 650, "reward_xp": 350, "claimed": false},
	{"id": "m_season_1", "tab": "temporada", "title": "Rumo ao Diamante", "desc": "Alcance 400 PTS na Ranqueada Temporada 05", "progress": 285, "target": 400, "reward_coins": 1500, "reward_xp": 900, "claimed": false},
	{"id": "m_season_2", "tab": "temporada", "title": "Lenda da Temporada 05", "desc": "Conclua 10 missões diárias na temporada", "progress": 10, "target": 10, "reward_coins": 1200, "reward_xp": 600, "claimed": false},
]

# Passe de Batalha — Temporada 05
var battle_pass_level: int = 5
var battle_pass_xp: int = 680
var battle_pass_xp_max: int = 1000
var battle_pass_premium: bool = false
var battle_pass_tiers: Array[Dictionary] = [
	{"level": 1,  "free_name": "200 Moedas",            "free_coins": 200, "free_gems": 0,  "free_item": "",                  "free_claimed": true,  "prem_name": "Emblema Temp. 05",      "prem_coins": 150,  "prem_gems": 30,  "prem_item": "",                  "prem_claimed": false},
	{"level": 2,  "free_name": "250 Moedas",            "free_coins": 250, "free_gems": 0,  "free_item": "",                  "free_claimed": false, "prem_name": "50 Gemas",              "prem_coins": 0,    "prem_gems": 50,  "prem_item": "",                  "prem_claimed": false},
	{"level": 3,  "free_name": "300 Moedas",            "free_coins": 300, "free_gems": 0,  "free_item": "",                  "free_claimed": false, "prem_name": "Jetpack Onda Ciano",    "prem_coins": 250,  "prem_gems": 0,   "prem_item": "jetpack_bp_onda",   "prem_claimed": false},
	{"level": 4,  "free_name": "20 Gemas",              "free_coins": 0,   "free_gems": 20, "free_item": "",                  "free_claimed": false, "prem_name": "600 Moedas",            "prem_coins": 600,  "prem_gems": 0,   "prem_item": "",                  "prem_claimed": false},
	{"level": 5,  "free_name": "500 Moedas",            "free_coins": 500, "free_gems": 0,  "free_item": "",                  "free_claimed": false, "prem_name": "Traje Piloto Celeste",  "prem_coins": 0,    "prem_gems": 60,  "prem_item": "outfit_bp_celeste", "prem_claimed": false},
	{"level": 6,  "free_name": "350 Moedas",            "free_coins": 350, "free_gems": 0,  "free_item": "",                  "free_claimed": false, "prem_name": "75 Gemas",              "prem_coins": 0,    "prem_gems": 75,  "prem_item": "",                  "prem_claimed": false},
	{"level": 7,  "free_name": "30 Gemas",              "free_coins": 0,   "free_gems": 30, "free_item": "",                  "free_claimed": false, "prem_name": "800 Moedas",            "prem_coins": 800,  "prem_gems": 0,   "prem_item": "",                  "prem_claimed": false},
	{"level": 8,  "free_name": "450 Moedas",            "free_coins": 450, "free_gems": 0,  "free_item": "",                  "free_claimed": false, "prem_name": "Pintura AR-24 Ciano",   "prem_coins": 500,  "prem_gems": 25,  "prem_item": "",                  "prem_claimed": false},
	{"level": 9,  "free_name": "400 Moedas",            "free_coins": 400, "free_gems": 0,  "free_item": "",                  "free_claimed": false, "prem_name": "80 Gemas",              "prem_coins": 0,    "prem_gems": 80,  "prem_item": "",                  "prem_claimed": false},
	{"level": 10, "free_name": "Jetpack Onda (Grátis)", "free_coins": 300, "free_gems": 0,  "free_item": "jetpack_bp_onda",   "free_claimed": false, "prem_name": "1.000 Moedas + 50G",    "prem_coins": 1000, "prem_gems": 50,  "prem_item": "",                  "prem_claimed": false},
	{"level": 11, "free_name": "500 Moedas",            "free_coins": 500, "free_gems": 0,  "free_item": "",                  "free_claimed": false, "prem_name": "90 Gemas",              "prem_coins": 0,    "prem_gems": 90,  "prem_item": "",                  "prem_claimed": false},
	{"level": 12, "free_name": "35 Gemas",              "free_coins": 0,   "free_gems": 35, "free_item": "",                  "free_claimed": false, "prem_name": "1.100 Moedas",          "prem_coins": 1100, "prem_gems": 0,   "prem_item": "",                  "prem_claimed": false},
	{"level": 13, "free_name": "550 Moedas",            "free_coins": 550, "free_gems": 0,  "free_item": "",                  "free_claimed": false, "prem_name": "Emblema Predador",      "prem_coins": 450,  "prem_gems": 40,  "prem_item": "",                  "prem_claimed": false},
	{"level": 14, "free_name": "600 Moedas",            "free_coins": 600, "free_gems": 0,  "free_item": "",                  "free_claimed": false, "prem_name": "100 Gemas",             "prem_coins": 0,    "prem_gems": 100, "prem_item": "",                  "prem_claimed": false},
	{"level": 15, "free_name": "750 Moedas",            "free_coins": 750, "free_gems": 0,  "free_item": "",                  "free_claimed": false, "prem_name": "Pintura Nova-X Ouro",   "prem_coins": 900,  "prem_gems": 50,  "prem_item": "",                  "prem_claimed": false},
	{"level": 16, "free_name": "45 Gemas",              "free_coins": 0,   "free_gems": 45, "free_item": "",                  "free_claimed": false, "prem_name": "1.250 Moedas",          "prem_coins": 1250, "prem_gems": 0,   "prem_item": "",                  "prem_claimed": false},
	{"level": 17, "free_name": "700 Moedas",            "free_coins": 700, "free_gems": 0,  "free_item": "",                  "free_claimed": false, "prem_name": "110 Gemas",             "prem_coins": 0,    "prem_gems": 110, "prem_item": "",                  "prem_claimed": false},
	{"level": 18, "free_name": "800 Moedas",            "free_coins": 800, "free_gems": 0,  "free_item": "",                  "free_claimed": false, "prem_name": "1.500 Moedas",          "prem_coins": 1500, "prem_gems": 0,   "prem_item": "",                  "prem_claimed": false},
	{"level": 19, "free_name": "60 Gemas",              "free_coins": 0,   "free_gems": 60, "free_item": "",                  "free_claimed": false, "prem_name": "120 Gemas",             "prem_coins": 0,    "prem_gems": 120, "prem_item": "",                  "prem_claimed": false},
	{"level": 20, "free_name": "1.500 Moedas + 80G",    "free_coins": 1500,"free_gems": 80, "free_item": "",                  "free_claimed": false, "prem_name": "Jetpack Apex Dourado",  "prem_coins": 1000, "prem_gems": 150, "prem_item": "jetpack_bp_apex",   "prem_claimed": false},
]

# Eventos e Bônus de Login Diário
var daily_login_day: int = 3
var daily_login_claimed: bool = false
var events_list: Array[Dictionary] = [
	{"id": "ev_temp05", "title": "Festival Ilha Verde — Temp. 05", "badge": "ATIVO", "ends": "Termina em 6d 14h", "desc": "Ganhe +50% de XP e Moedas em todas as partidas Ranqueadas no mapa Ilha Verde.", "reward_coins": 500, "claimed": false},
	{"id": "ev_jetpack", "title": "Desafio Jetpack Duplo", "badge": "NOVO", "ends": "Termina em 3d 08h", "desc": "Domine o movimento aéreo clássico estilo Farlight 84 e desbloqueie recompensas exclusivas.", "reward_coins": 350, "claimed": false},
	{"id": "ev_squad", "title": "Fim de Semana em Equipe", "badge": "BÔNUS", "ends": "Termina em 2d 04h", "desc": "Convide amigos para o seu esquadrão no Lobby e receba proteção de patente na 1ª partida.", "reward_coins": 300, "claimed": false},
]

# Amigos online
var friends: Array[Dictionary] = [
	{"name": "LunaSky", "hero": "Heroína", "level": 31, "rank_pts": 430, "online": true, "in_squad": false},
	{"name": "VortexBR", "hero": "Kai", "level": 29, "rank_pts": 310, "online": true, "in_squad": false},
	{"name": "TitanX", "hero": "Rex", "level": 24, "rank_pts": 220, "online": true, "in_squad": false},
	{"name": "NekoPulse", "hero": "Nova", "level": 35, "rank_pts": 780, "online": false, "in_squad": false},
]

# Salas personalizadas e Torneios / Campeonatos
var custom_rooms: Array[Dictionary] = [
	{"code": "NEO84X", "name": "Treino Jetpack SA", "host": "VortexBR", "players": 12, "max_players": 40, "private": false},
	{"code": "ILHA05", "name": "Scrim Ranqueada BR", "host": "LunaSky", "players": 28, "max_players": 40, "private": true},
]
var active_room_code: String = ""

var tournaments: Array[Dictionary] = [
	{"id": "t_copa_neo", "name": "Copa Neo Royale — Temporada 05", "date": "Sábado • 20:00 (BRT)", "prize": "2.500 Gemas + Título Campeão", "slots": "48/64 Equipes", "registered": false},
	{"id": "t_liga_sa", "name": "Liga Sul-Americana 4 TPP", "date": "Domingo • 18:00 (BRT)", "prize": "1.200 Gemas + Skin Exclusiva", "slots": "31/32 Equipes", "registered": false},
	{"id": "t_jetpack_open", "name": "Aberto Jetpack Relâmpago (Solo)", "date": "Quarta • 21:00 (BRT)", "prize": "5.000 Moedas + 300 Gemas", "slots": "19/40 Jogadores", "registered": false},
]

# Correio (Inbox)
var mail_messages: Array[Dictionary] = [
	{"id": "mail_welcome", "sender": "Equipe Neo Royale", "date": "Hoje", "subject": "Presente de Boas-Vindas — Temporada 05!", "body": "Bem-vindo(a) ao novo Lobby oficial do Neo Royale! Resgate seu pacote inicial com 500 Moedas e 50 Gemas para testar a Loja.", "reward_coins": 500, "reward_gems": 50, "claimed": false, "read": false},
	{"id": "mail_rank", "sender": "Sistema Ranqueado", "date": "Ontem", "subject": "Temporada 05 — Patente Inicial BRONZE!", "body": "Todos os jogadores começam em Bronze (0 PTS) na Temporada 05. Jogue Ranqueada ou Salas Personalizadas com seus amigos para subir até Apex (1800+ PTS)!", "reward_coins": 200, "reward_gems": 0, "claimed": false, "read": false},
	{"id": "mail_patch", "sender": "Central de Atualizações", "date": "2 dias atrás", "subject": "Notas da Versão — Jetpack Clássico", "body": "Ajustamos o impulso aéreo da Heroína (2 cargas, 3s de recarga) e a habilidade de Cura (+20 HP / 25s). Bom jogo!", "reward_coins": 0, "reward_gems": 0, "claimed": true, "read": true},
]

# Resultado da última partida para a tela de Vitória / MVP
var last_match: Dictionary = {
	"victory": true,
	"team_score": 1,
	"enemy_score": 0,
	"rp_earned": 45,
	"squad": [
		{"hero": "KAI", "name": "VortexBR", "combat_score": 248, "kills": 6, "deaths": 2, "assists": 4, "mvp": false},
		{"hero": "HEROÍNA", "name": "Você", "combat_score": 342, "kills": 9, "deaths": 1, "assists": 6, "mvp": true},
		{"hero": "NOVA", "name": "LunaSky", "combat_score": 215, "kills": 5, "deaths": 2, "assists": 3, "mvp": false},
		{"hero": "REX", "name": "TitanX", "combat_score": 188, "kills": 4, "deaths": 3, "assists": 5, "mvp": false},
	],
}


func format_number(value: int) -> String:
	var s := str(abs(value))
	var out := ""
	var count := 0
	for i in range(s.length() - 1, -1, -1):
		if count > 0 and count % 3 == 0:
			out = "." + out
		out = s[i] + out
		count += 1
	if value < 0:
		out = "-" + out
	return out


func set_player_name(new_name: String) -> void:
	var clean := new_name.strip_edges()
	if clean == "":
		return
	player_name = clean.substr(0, 16)
	if squad_slots.size() > 0:
		squad_slots[0]["name"] = player_name
	save_profile()
	profile_updated.emit()
	squad_updated.emit()


func add_xp(amount: int) -> void:
	player_xp += amount
	while player_xp >= player_xp_max:
		player_xp -= player_xp_max
		player_level += 1
	battle_pass_xp += int(amount / 2)
	while battle_pass_xp >= battle_pass_xp_max and battle_pass_level < battle_pass_tiers.size():
		battle_pass_xp -= battle_pass_xp_max
		battle_pass_level += 1
	profile_updated.emit()
	battle_pass_updated.emit()


func get_squad_count() -> int:
	var c := 0
	for slot in squad_slots:
		if bool(slot.get("occupied", false)):
			c += 1
	return c


func toggle_squad_slot(slot_idx: int) -> bool:
	if slot_idx < 1 or slot_idx >= squad_slots.size():
		return false
	var slot := squad_slots[slot_idx]
	if bool(slot.get("occupied", false)):
		var old_name: String = str(slot.get("name", ""))
		slot["name"] = ""
		slot["hero"] = ""
		slot["level"] = 0
		slot["ready"] = false
		slot["occupied"] = false
		for f in friends:
			if str(f["name"]) == old_name:
				f["in_squad"] = false
		squad_updated.emit()
		return false
	else:
		var bot_names := ["", "LunaSky", "VortexBR", "TitanX"]
		var bot_heroes := ["", "Heroína", "Kai", "Rex"]
		var pick_name: String = str(bot_names[slot_idx])
		var pick_hero: String = str(bot_heroes[slot_idx])
		for f in friends:
			if bool(f["online"]) and not bool(f["in_squad"]):
				pick_name = str(f["name"])
				pick_hero = str(f["hero"])
				f["in_squad"] = true
				break
		slot["name"] = pick_name
		slot["hero"] = pick_hero
		slot["level"] = 25 + slot_idx * 2
		slot["ready"] = true
		slot["occupied"] = true
		squad_updated.emit()
		return true


func invite_friend_to_squad(friend_name: String) -> Dictionary:
	for f in friends:
		if str(f["name"]) == friend_name:
			if bool(f["in_squad"]):
				for i in range(1, squad_slots.size()):
					if str(squad_slots[i]["name"]) == friend_name:
						toggle_squad_slot(i)
						return {"ok": true, "action": "removed", "msg": "%s saiu do esquadrão." % friend_name}
			for i in range(1, squad_slots.size()):
				if not bool(squad_slots[i]["occupied"]):
					squad_slots[i] = {
						"name": str(f["name"]),
						"hero": str(f["hero"]),
						"level": int(f["level"]),
						"ready": true,
						"occupied": true,
					}
					f["in_squad"] = true
					squad_updated.emit()
					return {"ok": true, "action": "added", "msg": "%s entrou no esquadrão!" % friend_name}
			return {"ok": false, "action": "full", "msg": "Esquadrão cheio (4/4)."}
	return {"ok": false, "action": "missing", "msg": "Amigo não encontrado."}


func add_friend(nick: String) -> bool:
	var clean := nick.strip_edges()
	if clean == "":
		return false
	for f in friends:
		if str(f["name"]).to_lower() == clean.to_lower():
			return false
	friends.append({"name": clean.substr(0, 18), "hero": "Heroína", "level": 18, "rank_pts": 215, "online": true, "in_squad": false})
	squad_updated.emit()
	return true


func has_inventory_item(item_id: String) -> bool:
	for it in inventory_items:
		if str(it["id"]) == item_id:
			return true
	return false


func purchase_item(item_id: String) -> Dictionary:
	for item in shop_items:
		if str(item["id"]) == item_id:
			var cat: String = str(item["category"])
			if cat != "currency" and has_inventory_item(item_id):
				return {"ok": false, "msg": "Você já possui este item."}
			var curr: String = str(item["currency"])
			var price: int = int(item["price"])
			if curr == "coins":
				if coins < price:
					return {"ok": false, "msg": "Moedas insuficientes!"}
				coins -= price
			else:
				if gems < price:
					return {"ok": false, "msg": "Gemas insuficientes!"}
				gems -= price

			if cat == "currency":
				coins += int(item.get("grant_coins", 0))
				gems += int(item.get("grant_gems", 0))
				currency_updated.emit()
				return {"ok": true, "msg": "Pacote %s creditado!" % str(item["name"])}

			var inv_cat := "skins"
			if cat == "jetpacks":
				inv_cat = "jetpacks"
			elif item_id.begins_with("emote_"):
				inv_cat = "emotes"
			elif item_id.begins_with("weapon_"):
				inv_cat = "armas"

			inventory_items.append({
				"id": item_id,
				"name": str(item["name"]),
				"category": inv_cat,
				"rarity": str(item["rarity"]),
				"desc": str(item["desc"]),
			})
			currency_updated.emit()
			inventory_updated.emit()
			return {"ok": true, "msg": "%s adicionado ao Inventário!" % str(item["name"])}
	return {"ok": false, "msg": "Item não encontrado."}


func equip_item(item_id: String) -> bool:
	for it in inventory_items:
		if str(it["id"]) == item_id:
			var cat: String = str(it["category"])
			equipped_items[cat] = item_id
			inventory_updated.emit()
			return true
	return false


func claim_mission(mission_id: String) -> bool:
	for m in missions:
		if str(m["id"]) == mission_id:
			if bool(m["claimed"]) or int(m["progress"]) < int(m["target"]):
				return false
			m["claimed"] = true
			coins += int(m["reward_coins"])
			add_xp(int(m["reward_xp"]))
			currency_updated.emit()
			missions_updated.emit()
			return true
	return false


func claim_bp_reward(tier_index: int, is_premium: bool) -> bool:
	if tier_index < 0 or tier_index >= battle_pass_tiers.size():
		return false
	var tier := battle_pass_tiers[tier_index]
	if int(tier["level"]) > battle_pass_level:
		return false
	var reward_coins := 0
	var reward_gems := 0
	var reward_item := ""
	if is_premium:
		if not battle_pass_premium or bool(tier["prem_claimed"]):
			return false
		tier["prem_claimed"] = true
		reward_coins = int(tier.get("prem_coins", 0))
		reward_gems = int(tier.get("prem_gems", 0))
		reward_item = str(tier.get("prem_item", ""))
	else:
		if bool(tier["free_claimed"]):
			return false
		tier["free_claimed"] = true
		reward_coins = int(tier.get("free_coins", 0))
		reward_gems = int(tier.get("free_gems", 0))
		reward_item = str(tier.get("free_item", ""))
	coins += reward_coins
	gems += reward_gems
	var inv := get_node_or_null("/root/InventoryManager")
	if inv != null:
		if reward_coins > 0 and inv.has_method("add_coins"):
			inv.call("add_coins", reward_coins)
		if reward_item != "" and inv.has_method("grant_reward_item"):
			inv.call("grant_reward_item", reward_item)
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null and sm.has_method("play_sfx"):
		sm.call("play_sfx", "victory_fanfare" if reward_item != "" else "loot_pickup")
	save_profile()
	currency_updated.emit()
	battle_pass_updated.emit()
	return true


func unlock_premium_pass() -> Dictionary:
	if battle_pass_premium:
		return {"ok": false, "msg": "Passe Premium já está ativo!"}
	if gems < 150:
		return {"ok": false, "msg": "São necessárias 150 Gemas para ativar o Passe Premium."}
	gems -= 150
	battle_pass_premium = true
	currency_updated.emit()
	battle_pass_updated.emit()
	return {"ok": true, "msg": "Passe Premium Temporada 05 desbloqueado!"}


func get_claimable_bp_count() -> int:
	var count := 0
	for t in battle_pass_tiers:
		if int(t["level"]) <= battle_pass_level:
			if not bool(t["free_claimed"]):
				count += 1
			if battle_pass_premium and not bool(t["prem_claimed"]):
				count += 1
	return count


func claim_daily_login() -> bool:
	if daily_login_claimed:
		return false
	daily_login_claimed = true
	coins += 300
	gems += 15
	currency_updated.emit()
	events_updated.emit()
	return true


func claim_event_reward(event_id: String) -> bool:
	for ev in events_list:
		if str(ev["id"]) == event_id:
			if bool(ev["claimed"]):
				return false
			ev["claimed"] = true
			coins += int(ev["reward_coins"])
			currency_updated.emit()
			events_updated.emit()
			return true
	return false


func claim_mail_gift(mail_id: String) -> bool:
	for m in mail_messages:
		if str(m["id"]) == mail_id:
			m["read"] = true
			if bool(m["claimed"]):
				mail_updated.emit()
				return false
			m["claimed"] = true
			coins += int(m["reward_coins"])
			gems += int(m["reward_gems"])
			currency_updated.emit()
			mail_updated.emit()
			return true
	return false


func get_unread_mail_count() -> int:
	var c := 0
	for m in mail_messages:
		if not bool(m["read"]) or (not bool(m["claimed"]) and (int(m["reward_coins"]) > 0 or int(m["reward_gems"]) > 0)):
			c += 1
	return c


func set_game_mode(mode_id: String, mode_label: String, new_team_size: String, map_name: String) -> void:
	selected_mode_id = mode_id
	selected_mode = mode_label
	team_size = new_team_size
	selected_map = map_name
	mode_updated.emit()


func get_mode_subtitle() -> String:
	if selected_mode_id == "custom" and active_room_code != "":
		return "%s | Sala: %s" % [team_size, active_room_code]
	return "%s | Mapa: %s" % [team_size, selected_map]


func create_custom_room(room_name: String, is_private: bool) -> String:
	var alphabet := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
	var code := ""
	for _i in range(6):
		code += alphabet[randi() % alphabet.length()]
	var clean_name := room_name.strip_edges()
	if clean_name == "":
		clean_name = "Sala de %s" % player_name
	custom_rooms.insert(0, {
		"code": code,
		"name": clean_name,
		"host": player_name,
		"players": get_squad_count(),
		"max_players": 40,
		"private": is_private,
	})
	active_room_code = code
	set_game_mode("custom", "SALA PERSONALIZADA", team_size, selected_map)
	return code


func join_custom_room(code: String) -> Dictionary:
	var clean := code.strip_edges().to_upper()
	if clean.length() != 6:
		return {"ok": false, "msg": "Digite um código válido de 6 caracteres."}
	for r in custom_rooms:
		if str(r["code"]) == clean:
			active_room_code = clean
			set_game_mode("custom", "SALA PERSONALIZADA", team_size, selected_map)
			return {"ok": true, "msg": "Conectado à sala %s (%s)!" % [str(r["name"]), clean]}
	active_room_code = clean
	set_game_mode("custom", "SALA PERSONALIZADA", team_size, selected_map)
	return {"ok": true, "msg": "Sala %s pronta para iniciar!" % clean}


func register_tournament(tourney_id: String) -> bool:
	for t in tournaments:
		if str(t["id"]) == tourney_id:
			if bool(t["registered"]):
				return false
			t["registered"] = true
			set_game_mode("tournament", "TORNEIO - CAMPEONATO", team_size, selected_map)
			return true
	return false


func update_settings(new_settings: Dictionary) -> void:
	for k in new_settings.keys():
		settings[k] = new_settings[k]
	if settings.has("server_url"):
		server_http_url = str(settings["server_url"]).strip_edges()
		server_ws_url = server_http_url.replace("https://", "wss://").replace("http://", "ws://")
	save_profile()
	settings_updated.emit()


func record_victory(player_kills: int, player_assists: int, heals_used: int) -> void:
	var score := 180 + player_kills * 45 + player_assists * 18 + heals_used * 20
	var rp_gain := 35 + player_kills * 5
	rank_points += rp_gain
	coins += 220 + player_kills * 30
	career_stats["matches"] = int(career_stats["matches"]) + 1
	career_stats["wins"] = int(career_stats["wins"]) + 1
	career_stats["kills"] = int(career_stats["kills"]) + player_kills
	career_stats["assists"] = int(career_stats["assists"]) + player_assists
	career_stats["mvps"] = int(career_stats["mvps"]) + 1
	career_stats["heals"] = int(career_stats["heals"]) + heals_used
	last_match = {
		"victory": true,
		"team_score": 1,
		"enemy_score": 0,
		"rp_earned": rp_gain,
		"squad": [
			{"hero": "KAI", "name": "VortexBR", "combat_score": maxi(160, score - 74), "kills": maxi(2, player_kills - 2), "deaths": 2, "assists": 3, "mvp": false},
			{"hero": equipped_hero.to_upper(), "name": player_name, "combat_score": score, "kills": player_kills, "deaths": 0, "assists": player_assists, "mvp": true},
			{"hero": "NOVA", "name": "LunaSky", "combat_score": maxi(145, score - 98), "kills": maxi(1, player_kills - 3), "deaths": 2, "assists": 4, "mvp": false},
			{"hero": "REX", "name": "TitanX", "combat_score": maxi(120, score - 120), "kills": maxi(1, player_kills - 4), "deaths": 3, "assists": 2, "mvp": false},
		],
	}
	add_xp(180)
	currency_updated.emit()
	profile_updated.emit()


func set_maintenance(active: bool, msg: String = "", eta: String = "") -> void:
	maintenance_active = active
	maintenance_mode = active
	if msg != "":
		maintenance_message = msg
	if eta != "":
		maintenance_eta = eta
	maintenance_changed.emit(maintenance_active, maintenance_message)


func _ready() -> void:
	load_profile()
	load_account()


func save_profile() -> bool:
	var claimed_free: Array = []
	var claimed_prem: Array = []
	for t in battle_pass_tiers:
		claimed_free.append(bool(t.get("free_claimed", false)))
		claimed_prem.append(bool(t.get("prem_claimed", false)))
	var data := {
		"player_name": player_name,
		"player_level": player_level,
		"player_xp": player_xp,
		"rank_points": rank_points,
		"coins": coins,
		"gems": gems,
		"career_stats": career_stats,
		"match_history": match_history.slice(0, 12),
		"battle_pass_level": battle_pass_level,
		"battle_pass_xp": battle_pass_xp,
		"battle_pass_premium": battle_pass_premium,
		"bp_claimed_free": claimed_free,
		"bp_claimed_prem": claimed_prem,
		"settings": settings,
	}
	var f := FileAccess.open(PROFILE_SAVE_PATH, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data, "	"))
	f.close()
	return true


func load_profile() -> bool:
	if not FileAccess.file_exists(PROFILE_SAVE_PATH):
		return false
	var f := FileAccess.open(PROFILE_SAVE_PATH, FileAccess.READ)
	if f == null:
		return false
	var raw := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(raw)
	if typeof(parsed) != TYPE_DICTIONARY:
		return false
	var d := parsed as Dictionary
	if d.has("player_name") and str(d["player_name"]).strip_edges() != "":
		player_name = str(d["player_name"]).strip_edges().substr(0, 16)
		if squad_slots.size() > 0:
			squad_slots[0]["name"] = player_name
	if d.has("player_level"):
		player_level = maxi(1, int(d["player_level"]))
	if d.has("player_xp"):
		player_xp = maxi(0, int(d["player_xp"]))
	if d.has("rank_points"):
		rank_points = maxi(0, int(d["rank_points"]))
	# Migração v9: limpa pontuação de debug antiga (285 PTS Ouro) de contas sem partidas reais
	var loaded_matches := int(d.get("career_stats", {}).get("matches", 0)) if typeof(d.get("career_stats", null)) == TYPE_DICTIONARY else 0
	if rank_points > 0 and (loaded_matches == 0 or (loaded_matches == 142 and rank_points == 285)):
		rank_points = 0
	if d.has("coins"):
		coins = maxi(0, int(d["coins"]))
	if d.has("gems"):
		gems = maxi(0, int(d["gems"]))
	if d.has("career_stats") and typeof(d["career_stats"]) == TYPE_DICTIONARY:
		var cs := d["career_stats"] as Dictionary
		for k in cs.keys():
			career_stats[k] = cs[k]
	if d.has("match_history") and typeof(d["match_history"]) == TYPE_ARRAY:
		var mh: Array[Dictionary] = []
		for item in (d["match_history"] as Array):
			if typeof(item) == TYPE_DICTIONARY:
				mh.append(item as Dictionary)
		if mh.size() > 0:
			match_history = mh
	if d.has("battle_pass_level"):
		battle_pass_level = clampi(int(d["battle_pass_level"]), 1, battle_pass_tiers.size())
	if d.has("battle_pass_xp"):
		battle_pass_xp = maxi(0, int(d["battle_pass_xp"]))
	if d.has("battle_pass_premium"):
		battle_pass_premium = bool(d["battle_pass_premium"])
	if d.has("bp_claimed_free") and typeof(d["bp_claimed_free"]) == TYPE_ARRAY:
		var cf := d["bp_claimed_free"] as Array
		for i in range(mini(cf.size(), battle_pass_tiers.size())):
			battle_pass_tiers[i]["free_claimed"] = bool(cf[i])
	if d.has("bp_claimed_prem") and typeof(d["bp_claimed_prem"]) == TYPE_ARRAY:
		var cp := d["bp_claimed_prem"] as Array
		for i in range(mini(cp.size(), battle_pass_tiers.size())):
			battle_pass_tiers[i]["prem_claimed"] = bool(cp[i])
	if d.has("settings") and typeof(d["settings"]) == TYPE_DICTIONARY:
		var saved_settings := d["settings"] as Dictionary
		for sk in saved_settings.keys():
			settings[sk] = saved_settings[sk]
		if settings.has("server_url"):
			var su := str(settings["server_url"]).strip_edges()
			if su != "" and su != "http://127.0.0.1:3000" and su != "http://localhost:3000":
				server_http_url = su
				server_ws_url = su.replace("https://", "wss://").replace("http://", "ws://")
	return true


func add_battle_pass_xp(amount: int) -> void:
	if amount <= 0:
		return
	battle_pass_xp += amount
	while battle_pass_xp >= battle_pass_xp_max and battle_pass_level < battle_pass_tiers.size():
		battle_pass_xp -= battle_pass_xp_max
		battle_pass_level += 1
	if battle_pass_level >= battle_pass_tiers.size():
		battle_pass_xp = mini(battle_pass_xp, battle_pass_xp_max)
	save_profile()
	battle_pass_updated.emit()


func record_match_summary(report: Dictionary) -> Dictionary:
	var placement := clampi(int(report.get("placement", 10)), 1, int(report.get("total_players", 40)))
	var kills := maxi(0, int(report.get("kills", 0)))
	var damage := maxi(0, int(report.get("damage", 0)))
	var survival_sec := maxi(0, int(report.get("survival_sec", 0)))
	var rp_delta := int(report.get("delta", report.get("raw_delta", 0)))

	var placement_coins := 220 if placement == 1 else (140 if placement <= 5 else (90 if placement <= 15 else 50))
	var coins_earned := placement_coins + kills * 35 + int(damage / 25)
	var bp_xp_earned := (260 if placement == 1 else (180 if placement <= 5 else 110)) + kills * 30 + int(survival_sec / 10)

	career_stats["matches"] = int(career_stats.get("matches", 0)) + 1
	if placement == 1:
		career_stats["wins"] = int(career_stats.get("wins", 0)) + 1
	else:
		career_stats["deaths"] = int(career_stats.get("deaths", 0)) + 1
	career_stats["kills"] = int(career_stats.get("kills", 0)) + kills
	career_stats["total_damage"] = int(career_stats.get("total_damage", 0)) + damage
	if bool(report.get("is_mvp", false)):
		career_stats["mvps"] = int(career_stats.get("mvps", 0)) + 1

	var entry := {
		"placement": placement,
		"total_players": int(report.get("total_players", 40)),
		"kills": kills,
		"damage": damage,
		"survival_sec": survival_sec,
		"rp_delta": rp_delta,
		"coins_earned": coins_earned,
		"bp_xp_earned": bp_xp_earned,
		"mode": str(report.get("mode", selected_mode)),
		"map": str(report.get("map_name", selected_map)),
		"date_label": "Agora",
	}
	match_history.insert(0, entry)
	if match_history.size() > 12:
		match_history.resize(12)

	coins += coins_earned
	var inv := get_node_or_null("/root/InventoryManager")
	if inv != null and inv.has_method("add_coins"):
		inv.call("add_coins", coins_earned)
	add_xp(bp_xp_earned)
	add_battle_pass_xp(bp_xp_earned)
	save_profile()
	currency_updated.emit()
	profile_updated.emit()

	report["coins_earned"] = coins_earned
	report["bp_xp_earned"] = bp_xp_earned
	report["bp_level"] = battle_pass_level
	report["bp_xp"] = battle_pass_xp
	report["bp_xp_max"] = battle_pass_xp_max
	return report


# ── Modo de Partida & Ranqueada Duo (v11) ──
var selected_match_mode: String = "solo" # "solo" ou "duo_ranked"
var duo_party: Dictionary = {}
var duo_team_id: String = ""
var duo_ai_partner_enabled: bool = true

func is_duo_mode() -> bool:
	return selected_match_mode == "duo_ranked"

func set_match_mode(mode_id: String) -> void:
	var clean := "duo_ranked" if mode_id == "duo_ranked" else "solo"
	if selected_match_mode == clean:
		return
	selected_match_mode = clean
	match_mode_changed.emit(clean)


# ── Sistema de Conta, Espectador, Mapa Personalizado & Parceiro Duo (v12) ──
const ACCOUNT_SAVE_PATH: String = "user://account.cfg"

var account_username: String = ""
var account_id: String = ""
var auth_token: String = ""
var auto_login: bool = false
var is_guest_account: bool = false
var is_logged_in: bool = false

var is_spectator: bool = false
var selected_custom_map: String = "ilha_verde" # "ilha_verde" ou "arena_x1"
var duo_partner: Dictionary = {}


func generate_account_id() -> String:
	var alphabet := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var code := "NR-"
	for _i in range(4):
		code += alphabet[rng.randi_range(0, alphabet.length() - 1)]
	return code


func save_account() -> bool:
	var cfg := ConfigFile.new()
	cfg.set_value("account", "username", account_username)
	cfg.set_value("account", "account_id", account_id)
	cfg.set_value("account", "auth_token", auth_token)
	cfg.set_value("account", "auto_login", auto_login)
	cfg.set_value("account", "is_guest", is_guest_account)
	return cfg.save(ACCOUNT_SAVE_PATH) == OK


func load_account() -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(ACCOUNT_SAVE_PATH) != OK:
		return false
	account_username = str(cfg.get_value("account", "username", "")).strip_edges()
	account_id = str(cfg.get_value("account", "account_id", "")).strip_edges().to_upper()
	auth_token = str(cfg.get_value("account", "auth_token", ""))
	auto_login = bool(cfg.get_value("account", "auto_login", false))
	is_guest_account = bool(cfg.get_value("account", "is_guest", false))
	if auto_login and account_username != "" and account_id != "":
		is_logged_in = true
		player_name = account_username.substr(0, 16)
		if squad_slots.size() > 0:
			squad_slots[0]["name"] = player_name
		return true
	return false


func has_saved_account() -> bool:
	return is_logged_in and account_username != "" and account_id != ""


func set_logged_in_account(username: String, acc_id: String, token: String = "", guest: bool = false, keep_auto_login: bool = true) -> void:
	var clean_name := username.strip_edges().substr(0, 16)
	if clean_name == "":
		clean_name = "Jogador"
	var clean_id := acc_id.strip_edges().to_upper()
	if clean_id == "":
		clean_id = account_id if account_id != "" else generate_account_id()
	account_username = clean_name
	account_id = clean_id
	auth_token = token
	is_guest_account = guest
	auto_login = keep_auto_login
	is_logged_in = true
	player_name = clean_name
	if squad_slots.size() > 0:
		squad_slots[0]["name"] = player_name
	save_account()
	save_profile()
	var oc := get_node_or_null("/root/OnlineClient")
	if oc != null:
		oc.set("local_friend_code", account_id)
	account_updated.emit()
	profile_updated.emit()


func logout_account() -> void:
	auth_token = ""
	auto_login = false
	is_logged_in = false
	save_account()
	account_updated.emit()


func set_duo_partner(partner: Dictionary) -> void:
	duo_partner = partner.duplicate(true)
	squad_updated.emit()


func clear_duo_partner() -> void:
	if duo_partner.is_empty():
		return
	duo_partner = {}
	squad_updated.emit()


func get_selected_custom_map_scene() -> String:
	if selected_custom_map == "arena_x1" and ResourceLoader.exists("res://scenes/arena/arena_x1.tscn"):
		return "res://scenes/arena/arena_x1.tscn"
	return "res://scenes/arena/ilha_verde.tscn"
