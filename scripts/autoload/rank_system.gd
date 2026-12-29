extends Node
## Sistema Completo de Ranqueada do Neo Royale (Temporada 05).
## 7 patentes oficiais (Bronze até Apex 1800+ PTS), pontuação real de Battle Royale (40 jogadores),
## taxa de entrada por patente, escudo de proteção contra queda, recompensas resgatáveis e histórico persistente.

signal ranked_updated
signal reward_claimed(tier_id: String, reward: Dictionary)

const SAVE_PATH := "user://neo_royale_ranked.json"
const MAX_HISTORY_ENTRIES := 20
const KILL_RP_EACH := 10
const KILL_RP_CAP := 10
const DAMAGE_PER_RP := 150
const DAMAGE_RP_CAP := 12
const SURVIVAL_SEC_PER_RP := 45
const SURVIVAL_RP_CAP := 15
const MVP_BONUS_RP := 12

const TIERS: Array[Dictionary] = [
	{
		"id": "bronze",
		"name": "Bronze",
		"min_pts": 0,
		"max_pts": 100,
		"range_label": "0 - 100 PTS",
		"color": Color("#CD7F4A"),
		"entry_cost": 0,
		"reward_coins": 300,
		"reward_gems": 0,
		"reward_title": "Recruta da Ilha",
		"badge_path": "res://assets/ui/ranks/bronze.png",
	},
	{
		"id": "prata",
		"name": "Prata",
		"min_pts": 100,
		"max_pts": 200,
		"range_label": "100 - 200 PTS",
		"color": Color("#C0C8D4"),
		"entry_cost": -8,
		"reward_coins": 500,
		"reward_gems": 15,
		"reward_title": "Explorador de Prata",
		"badge_path": "res://assets/ui/ranks/prata.png",
	},
	{
		"id": "ouro",
		"name": "Ouro",
		"min_pts": 200,
		"max_pts": 400,
		"range_label": "200 - 400 PTS",
		"color": Color("#F5C542"),
		"entry_cost": -16,
		"reward_coins": 800,
		"reward_gems": 30,
		"reward_title": "Guardião Dourado",
		"badge_path": "res://assets/ui/ranks/ouro.png",
	},
	{
		"id": "diamante",
		"name": "Diamante",
		"min_pts": 400,
		"max_pts": 700,
		"range_label": "400 - 700 PTS",
		"color": Color("#5CE1E6"),
		"entry_cost": -24,
		"reward_coins": 1200,
		"reward_gems": 50,
		"reward_title": "Estrategista Diamante",
		"badge_path": "res://assets/ui/ranks/diamante.png",
	},
	{
		"id": "mitico",
		"name": "Mítico",
		"min_pts": 700,
		"max_pts": 1100,
		"range_label": "700 - 1100 PTS",
		"color": Color("#B86BFF"),
		"entry_cost": -32,
		"reward_coins": 1800,
		"reward_gems": 80,
		"reward_title": "Lenda Mítica",
		"badge_path": "res://assets/ui/ranks/mitico.png",
	},
	{
		"id": "radiante",
		"name": "Radiante",
		"min_pts": 1100,
		"max_pts": 1800,
		"range_label": "1100 - 1800 PTS",
		"color": Color("#FFE082"),
		"entry_cost": -40,
		"reward_coins": 2500,
		"reward_gems": 120,
		"reward_title": "Estrela Radiante",
		"badge_path": "res://assets/ui/ranks/radiante.png",
	},
	{
		"id": "apex",
		"name": "Apex",
		"min_pts": 1800,
		"max_pts": -1,
		"range_label": "1800+ PTS (∞)",
		"color": Color("#FF5A36"),
		"entry_cost": -48,
		"reward_coins": 4000,
		"reward_gems": 200,
		"reward_title": "Soberano Apex T05",
		"badge_path": "res://assets/ui/ranks/apex.png",
	},
]

const PLACEMENT_TABLE: Array[Dictionary] = [
	{"min_pos": 1,  "max_pos": 1,  "label": "#1 Vitória", "rp": 65},
	{"min_pos": 2,  "max_pos": 2,  "label": "#2 Lugar",   "rp": 48},
	{"min_pos": 3,  "max_pos": 3,  "label": "#3 Lugar",   "rp": 38},
	{"min_pos": 4,  "max_pos": 5,  "label": "#4 – #5",    "rp": 28},
	{"min_pos": 6,  "max_pos": 10, "label": "#6 – #10",   "rp": 18},
	{"min_pos": 11, "max_pos": 15, "label": "#11 – #15",  "rp": 10},
	{"min_pos": 16, "max_pos": 25, "label": "#16 – #25",  "rp": 4},
	{"min_pos": 26, "max_pos": 40, "label": "#26 – #40",  "rp": 0},
]

var season_name: String = "Temporada 05 — Ilha Verde"
var demotion_shields: int = 1
var highest_tier_index: int = 0 # Bronze por padrão (0 PTS)
var claimed_rewards: Dictionary = {} # tier_id -> true
var match_history: Array[Dictionary] = []
var season_stats: Dictionary = {
	"matches": 0,
	"wins": 0,
	"kills": 0,
	"deaths": 0,
	"damage_total": 0,
	"placement_sum": 0,
	"best_rp": 0,
	"current_streak": 0,
	"best_streak": 0,
	"mvps": 0,
}
var _badge_cache: Dictionary = {}


func _ready() -> void:
	_seed_default_history()
	load_ranked_data()
	var cur_pts := int(GameState.rank_points) if GameState else 0
	highest_tier_index = maxi(highest_tier_index, get_tier_index(cur_pts))
	season_stats["best_rp"] = maxi(int(season_stats.get("best_rp", 0)), cur_pts)


func _seed_default_history() -> void:
	# v9: todos os novos jogadores começam em Bronze (0 PTS) sem histórico fake.
	pass


func get_tier(points: int) -> Dictionary:
	var clamped := maxi(points, 0)
	for i in range(TIERS.size() - 1, -1, -1):
		if clamped >= int(TIERS[i]["min_pts"]):
			return TIERS[i]
	return TIERS[0]


func get_tier_index(points: int) -> int:
	var clamped := maxi(points, 0)
	for i in range(TIERS.size() - 1, -1, -1):
		if clamped >= int(TIERS[i]["min_pts"]):
			return i
	return 0


func get_tier_by_id(tier_id: String) -> Dictionary:
	for t in TIERS:
		if str(t["id"]) == tier_id:
			return t
	return TIERS[0]


func get_tier_name(points: int) -> String:
	return str(get_tier(points)["name"])


func get_tier_color(points: int) -> Color:
	return get_tier(points)["color"]


func get_tier_entry_cost(points: int) -> int:
	return int(get_tier(points).get("entry_cost", 0))


func get_progress_to_next(points: int) -> float:
	var tier := get_tier(points)
	var min_pts := int(tier["min_pts"])
	var max_pts := int(tier["max_pts"])
	if max_pts < 0:
		return 1.0
	return clampf(float(points - min_pts) / float(max_pts - min_pts), 0.0, 1.0)


func format_rank_badge(points: int) -> String:
	var tier := get_tier(points)
	return "%s • %d PTS" % [str(tier["name"]).to_upper(), maxi(points, 0)]


func get_tier_badge_texture(tier_id: String) -> Texture2D:
	if _badge_cache.has(tier_id):
		return _badge_cache[tier_id]
	var tier := get_tier_by_id(tier_id)
	var path := str(tier.get("badge_path", ""))
	if path != "":
		if ResourceLoader.exists(path):
			var res := load(path)
			if res is Texture2D:
				_badge_cache[tier_id] = res
				return res
		var abs_path := ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(abs_path):
			var img := Image.load_from_file(abs_path)
			if img != null and not img.is_empty():
				var tex := ImageTexture.create_from_image(img)
				_badge_cache[tier_id] = tex
				return tex
	return null


func get_placement_rp(placement: int) -> int:
	var pos := clampi(placement, 1, 40)
	for row in PLACEMENT_TABLE:
		if pos >= int(row["min_pos"]) and pos <= int(row["max_pos"]):
			return int(row["rp"])
	return 0


func calculate_match_rp(result_dict: Dictionary) -> Dictionary:
	var placement := clampi(int(result_dict.get("placement", 20)), 1, 40)
	var total_players := maxi(int(result_dict.get("total_players", 40)), placement)
	var kills := maxi(int(result_dict.get("kills", 0)), 0)
	var damage := maxi(int(result_dict.get("damage", 0)), 0)
	var survival_sec := maxf(float(result_dict.get("survival_sec", 0.0)), 0.0)
	var is_mvp := bool(result_dict.get("is_mvp", placement == 1))
	var cur_pts := maxi(
		int(result_dict.get("current_points", GameState.rank_points if GameState else 285)),
		0
	)

	var tier_before := get_tier(cur_pts)
	var tier_before_idx := get_tier_index(cur_pts)
	var entry_cost := int(tier_before.get("entry_cost", 0))

	var placement_rp := get_placement_rp(placement)
	var kill_rp := mini(kills, KILL_RP_CAP) * KILL_RP_EACH
	var damage_rp := mini(int(floor(float(damage) / float(DAMAGE_PER_RP))), DAMAGE_RP_CAP)
	var survival_rp := mini(int(floor(survival_sec / float(SURVIVAL_SEC_PER_RP))), SURVIVAL_RP_CAP)
	var mvp_rp := MVP_BONUS_RP if is_mvp else 0

	var gross_rp := placement_rp + kill_rp + damage_rp + survival_rp + mvp_rp
	var raw_delta := gross_rp + entry_cost
	var projected_points := maxi(0, cur_pts + raw_delta)

	return {
		"placement": placement,
		"total_players": total_players,
		"kills": kills,
		"damage": damage,
		"survival_sec": int(round(survival_sec)),
		"is_mvp": is_mvp,
		"map_name": str(result_dict.get("map_name", GameState.selected_map if GameState else "Ilha Verde")),
		"mode": str(result_dict.get("mode", GameState.selected_mode if GameState else "MODO CLÁSSICO - RANQUEADA")),
		"hero": str(result_dict.get("hero", GameState.equipped_hero if GameState else "Heroína")),
		"points_before": cur_pts,
		"tier_before_id": str(tier_before["id"]),
		"tier_before_name": str(tier_before["name"]),
		"tier_before_index": tier_before_idx,
		"tier_floor_pts": int(tier_before["min_pts"]),
		"placement_rp": placement_rp,
		"kill_rp": kill_rp,
		"damage_rp": damage_rp,
		"survival_rp": survival_rp,
		"mvp_rp": mvp_rp,
		"entry_cost": entry_cost,
		"gross_rp": gross_rp,
		"raw_delta": raw_delta,
		"projected_points": projected_points,
	}


func apply_ranked_match(result_dict: Dictionary, persist: bool = true) -> Dictionary:
	var calc_input := result_dict.duplicate()
	if not calc_input.has("current_points") and GameState:
		calc_input["current_points"] = GameState.rank_points
	var bd := calculate_match_rp(calc_input)

	var before_pts := int(bd["points_before"])
	var tier_before_idx := int(bd["tier_before_index"])
	var floor_pts := int(bd["tier_floor_pts"])
	var raw_delta := int(bd["raw_delta"])
	var target_pts := maxi(0, before_pts + raw_delta)

	var shield_used := false
	var after_pts := target_pts
	if target_pts < floor_pts and tier_before_idx > 0:
		if demotion_shields > 0:
			shield_used = true
			demotion_shields -= 1
			after_pts = floor_pts

	var final_delta := after_pts - before_pts
	var tier_after := get_tier(after_pts)
	var tier_after_idx := get_tier_index(after_pts)
	var promoted := tier_after_idx > tier_before_idx
	var demoted := tier_after_idx < tier_before_idx

	if promoted:
		demotion_shields = 1
		highest_tier_index = maxi(highest_tier_index, tier_after_idx)

	if GameState:
		GameState.rank_points = after_pts
		GameState.career_stats["matches"] = int(GameState.career_stats.get("matches", 0)) + 1
		GameState.career_stats["kills"] = int(GameState.career_stats.get("kills", 0)) + int(bd["kills"])
		if int(bd["placement"]) == 1:
			GameState.career_stats["wins"] = int(GameState.career_stats.get("wins", 0)) + 1
		else:
			GameState.career_stats["deaths"] = int(GameState.career_stats.get("deaths", 0)) + 1
		if bool(bd["is_mvp"]):
			GameState.career_stats["mvps"] = int(GameState.career_stats.get("mvps", 0)) + 1

	# Update Season 05 stats
	season_stats["matches"] = int(season_stats.get("matches", 0)) + 1
	season_stats["kills"] = int(season_stats.get("kills", 0)) + int(bd["kills"])
	season_stats["damage_total"] = int(season_stats.get("damage_total", 0)) + int(bd["damage"])
	season_stats["placement_sum"] = int(season_stats.get("placement_sum", 0)) + int(bd["placement"])
	season_stats["best_rp"] = maxi(int(season_stats.get("best_rp", 0)), after_pts)
	if int(bd["placement"]) == 1:
		season_stats["wins"] = int(season_stats.get("wins", 0)) + 1
		season_stats["current_streak"] = int(season_stats.get("current_streak", 0)) + 1
		season_stats["best_streak"] = maxi(int(season_stats.get("best_streak", 0)), int(season_stats["current_streak"]))
	else:
		season_stats["deaths"] = int(season_stats.get("deaths", 0)) + 1
		if int(bd["placement"]) > 5:
			season_stats["current_streak"] = 0
	if bool(bd["is_mvp"]):
		season_stats["mvps"] = int(season_stats.get("mvps", 0)) + 1

	var dt := Time.get_datetime_dict_from_system()
	var ts_label := "%02d/%02d • %02d:%02d" % [int(dt.get("day", 1)), int(dt.get("month", 1)), int(dt.get("hour", 0)), int(dt.get("minute", 0))]

	var report := bd.duplicate()
	report["points_after"] = after_pts
	report["rp_delta"] = final_delta
	report["tier_after_id"] = str(tier_after["id"])
	report["tier_after_name"] = str(tier_after["name"])
	report["tier_after_index"] = tier_after_idx
	report["promoted"] = promoted
	report["demoted"] = demoted
	report["shield_used"] = shield_used
	report["shields_remaining"] = demotion_shields
	report["timestamp"] = ts_label

	match_history.push_front({
		"placement": int(report["placement"]),
		"total_players": int(report["total_players"]),
		"kills": int(report["kills"]),
		"damage": int(report["damage"]),
		"survival_sec": int(report["survival_sec"]),
		"rp_delta": final_delta,
		"points_before": before_pts,
		"points_after": after_pts,
		"rank_before": str(report["tier_before_name"]),
		"rank_after": str(report["tier_after_name"]),
		"is_mvp": bool(report["is_mvp"]),
		"promoted": promoted,
		"demoted": demoted,
		"shield_used": shield_used,
		"map_name": str(report["map_name"]),
		"hero": str(report["hero"]),
		"timestamp": ts_label,
	})
	while match_history.size() > MAX_HISTORY_ENTRIES:
		match_history.pop_back()

	if GameState:
		GameState.last_match_report = report
		GameState.profile_updated.emit()

	if persist:
		save_ranked_data()

	ranked_updated.emit()
	var integrity_input := result_dict.duplicate(true)
	if not integrity_input.has("match_id"):
		integrity_input["match_id"] = "nr_%d_%d" % [Time.get_unix_time_from_system(), randi() % 100000]
	if not integrity_input.has("player_id"):
		integrity_input["player_id"] = GameState.player_name if GameState else "player_local"
	var integrity_res: Dictionary = RankedIntegrity.validate(integrity_input)
	report["integrity"] = integrity_res
	report["payload_hash"] = str(integrity_res.get("payload_hash", ""))
	if not match_history.is_empty():
		match_history[0]["payload_hash"] = report["payload_hash"]
		match_history[0]["integrity_valid"] = bool(integrity_res.get("valid", true))
	if persist:
		var oc := get_node_or_null("/root/OnlineClient")
		if oc != null and oc.has_method("submit_ranked_match"):
			var pname := str(GameState.player_name) if GameState != null else "Jogador"
			var pid := str(integrity_input.get("player_id", pname))
			oc.call("submit_ranked_match", {
				"playerId": pid,
				"playerName": pname,
				"matchId": str(integrity_input.get("match_id", "")),
				"placement": int(report["placement"]),
				"totalPlayers": int(report["total_players"]),
				"kills": int(report["kills"]),
				"damage": int(report["damage"]),
				"survivalSeconds": int(report["survival_sec"]),
				"mvp": bool(report["is_mvp"]),
				"payload_hash": str(report["payload_hash"]),
			})
	return report


func is_tier_unlocked(tier_id: String) -> bool:
	var idx := 0
	for i in range(TIERS.size()):
		if str(TIERS[i]["id"]) == tier_id:
			idx = i
			break
	var cur_pts := int(GameState.rank_points) if GameState else 0
	var max_idx := maxi(highest_tier_index, get_tier_index(cur_pts))
	return idx <= max_idx


func is_tier_reward_claimed(tier_id: String) -> bool:
	return bool(claimed_rewards.get(tier_id, false))


func can_claim_tier_reward(tier_id: String) -> bool:
	return is_tier_unlocked(tier_id) and not is_tier_reward_claimed(tier_id)


func claim_tier_reward(tier_id: String, persist: bool = true) -> Dictionary:
	if not is_tier_unlocked(tier_id):
		return {"ok": false, "msg": "Alcance esta patente primeiro para desbloquear."}
	if is_tier_reward_claimed(tier_id):
		return {"ok": false, "msg": "Recompensa já resgatada na Temporada 05."}
	var tier := get_tier_by_id(tier_id)
	var coins_gain := int(tier.get("reward_coins", 0))
	var gems_gain := int(tier.get("reward_gems", 0))
	var title_name := str(tier.get("reward_title", ""))
	claimed_rewards[tier_id] = true
	if GameState:
		GameState.coins += coins_gain
		GameState.gems += gems_gain
		GameState.currency_updated.emit()
	if persist:
		save_ranked_data()
	var res := {
		"ok": true,
		"tier_id": tier_id,
		"coins": coins_gain,
		"gems": gems_gain,
		"title": title_name,
		"msg": "Resgatado: +%d Moedas%s • Título '%s'" % [
			coins_gain,
			(" +%d Gemas" % gems_gain) if gems_gain > 0 else "",
			title_name,
		],
	}
	reward_claimed.emit(tier_id, res)
	ranked_updated.emit()
	return res


func get_season_summary() -> Dictionary:
	var matches := maxi(int(season_stats.get("matches", 0)), 0)
	var wins := int(season_stats.get("wins", 0))
	var kills := int(season_stats.get("kills", 0))
	var deaths := maxi(int(season_stats.get("deaths", 1)), 1)
	var p_sum := int(season_stats.get("placement_sum", 0))
	var win_rate := (float(wins) / float(maxi(matches, 1))) * 100.0
	var kd := float(kills) / float(deaths)
	var avg_place := float(p_sum) / float(maxi(matches, 1))
	var best_rp := maxi(int(season_stats.get("best_rp", 0)), int(GameState.rank_points) if GameState else 0)
	return {
		"matches": matches,
		"wins": wins,
		"win_rate": win_rate,
		"kills": kills,
		"kd": kd,
		"avg_placement": avg_place,
		"best_rp": best_rp,
		"best_tier_name": get_tier_name(best_rp),
		"current_streak": int(season_stats.get("current_streak", 0)),
		"best_streak": int(season_stats.get("best_streak", 0)),
		"mvps": int(season_stats.get("mvps", 0)),
		"damage_total": int(season_stats.get("damage_total", 0)),
	}


func save_ranked_data(path: String = SAVE_PATH) -> bool:
	var payload := {
		"rank_points": int(GameState.rank_points) if GameState else 0,
		"demotion_shields": demotion_shields,
		"highest_tier_index": highest_tier_index,
		"claimed_rewards": claimed_rewards,
		"season_stats": season_stats,
		"match_history": match_history,
	}
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(payload, "\t"))
	f.close()
	return true


func load_ranked_data(path: String = SAVE_PATH) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var raw := f.get_as_text()
	f.close()
	# JSON.new() evita erro no log quando o arquivo está corrompido.
	var json := JSON.new()
	if json.parse(raw) != OK:
		return false
	var parsed: Variant = json.data
	if typeof(parsed) != TYPE_DICTIONARY:
		return false
	var d := parsed as Dictionary
	# Cada campo só é aplicado se tiver tipo numérico/estrutural válido; campo corrompido
	# mantém o valor atual em memória (nunca zera nem corrompe o RP local).
	if GameState and _is_number(d.get("rank_points", null)):
		GameState.rank_points = maxi(0, int(d["rank_points"]))
	if _is_number(d.get("demotion_shields", null)):
		demotion_shields = clampi(int(d["demotion_shields"]), 0, 3)
	if _is_number(d.get("highest_tier_index", null)):
		highest_tier_index = clampi(int(d["highest_tier_index"]), 0, TIERS.size() - 1)
	if typeof(d.get("claimed_rewards", null)) == TYPE_DICTIONARY:
		claimed_rewards = (d["claimed_rewards"] as Dictionary).duplicate(true)
	if typeof(d.get("season_stats", null)) == TYPE_DICTIONARY:
		var saved_stats := d["season_stats"] as Dictionary
		for k in saved_stats.keys():
			var v: Variant = saved_stats[k]
			if season_stats.has(k) and not _is_number(v):
				continue
			season_stats[k] = v
	if typeof(d.get("match_history", null)) == TYPE_ARRAY:
		var clean_history: Array[Dictionary] = []
		for entry in (d["match_history"] as Array):
			if typeof(entry) == TYPE_DICTIONARY:
				clean_history.append((entry as Dictionary).duplicate(true))
		match_history = clean_history
	# Migração v9: se o save antigo tiver 0 partidas (ou seed v8 de 18 partidas / 285 PTS), reseta para Bronze (0 PTS)
	var saved_matches := int(season_stats.get("matches", 0))
	var cur_rp := int(GameState.rank_points) if GameState else 0
	if cur_rp > 0 and (saved_matches == 0 or (saved_matches == 18 and cur_rp == 285)):
		if GameState:
			GameState.rank_points = 0
		highest_tier_index = 0
		season_stats["matches"] = 0
		season_stats["best_rp"] = 0
		match_history.clear()
	return true


func _is_number(v: Variant) -> bool:
	var t := typeof(v)
	if t == TYPE_INT or t == TYPE_FLOAT:
		return true
	if t == TYPE_STRING:
		return (v as String).strip_edges().is_valid_float()
	return false
