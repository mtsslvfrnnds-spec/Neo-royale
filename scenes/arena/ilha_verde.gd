extends Node3D
const MapChunkCullerScript := preload("res://scripts/arena/map_chunk_culler.gd")
const HudLayoutEditorScript := preload("res://scenes/ui/hud_layout_editor.gd")
const RemotePlayerManagerScript := preload("res://scripts/arena/remote_player_manager.gd")
const FortniteCitiesBuilderScript := preload("res://scripts/arena/fortnite_cities_builder.gd")
const SpectatorCameraScript := preload("res://scripts/arena/spectator_camera.gd")
## Ilha Verde (1600x1600m) — Mapa Oficial Battle Royale Ranqueado do Neo Royale.
## Integra o mapa 3D completo (ilha_verde_1600m.glb), 29 spawns de equipe (>= 70m),
## Zona Segura determinística de 8 fases (800m -> 8m), Avião + Paraquedas,
## Sistema de Loot 3D (5 armas, 4 raridades, consumíveis), 16 Bots Inimigos 3D,
## Escudo + Combate com Tracers, Hitmarker, Números de Dano 3D->2D e Vitória/MVP.

const SAFE_ZONE_PHASES: Array[Dictionary] = [
	{"phase": 1, "wait": 90.0, "shrink": 60.0, "r_start": 800.0, "r_end": 520.0, "dps": 1.0},
	{"phase": 2, "wait": 70.0, "shrink": 50.0, "r_start": 520.0, "r_end": 340.0, "dps": 2.0},
	{"phase": 3, "wait": 55.0, "shrink": 45.0, "r_start": 340.0, "r_end": 220.0, "dps": 3.0},
	{"phase": 4, "wait": 45.0, "shrink": 40.0, "r_start": 220.0, "r_end": 140.0, "dps": 5.0},
	{"phase": 5, "wait": 35.0, "shrink": 30.0, "r_start": 140.0, "r_end": 84.0,  "dps": 7.0},
	{"phase": 6, "wait": 25.0, "shrink": 25.0, "r_start": 84.0,  "r_end": 48.0,  "dps": 10.0},
	{"phase": 7, "wait": 20.0, "shrink": 20.0, "r_start": 48.0,  "r_end": 24.0,  "dps": 14.0},
	{"phase": 8, "wait": 15.0, "shrink": 20.0, "r_start": 24.0,  "r_end": 8.0,   "dps": 18.0},
]

const POIS: Array[Dictionary] = [
	{"id": "lago_azul",    "name": "LAGO AZUL",          "pos": Vector2(-25.0, -40.0),  "radius": 155.0},
	{"id": "porto_velho",  "name": "PORTO VELHO",        "pos": Vector2(-492.0, -255.0),"radius": 135.0},
	{"id": "vila",         "name": "VILA ABANDONADA",    "pos": Vector2(-375.0, -120.0),"radius": 145.0},
	{"id": "galpao",       "name": "GALPÃO VELHO",       "pos": Vector2(-105.0, -365.0),"radius": 130.0},
	{"id": "mina",         "name": "MINA ABANDONADA",    "pos": Vector2(195.0, -395.0), "radius": 150.0},
	{"id": "torre",        "name": "TORRE CAÍDA",        "pos": Vector2(475.0, -305.0), "radius": 125.0},
	{"id": "ruinas",       "name": "RUÍNAS",             "pos": Vector2(315.0, -110.0), "radius": 140.0},
	{"id": "floresta",     "name": "FLORESTA",           "pos": Vector2(-345.0, 130.0), "radius": 185.0},
	{"id": "praia",        "name": "PRAIA",              "pos": Vector2(-460.0, 310.0), "radius": 135.0},
	{"id": "campo",        "name": "CAMPO ABERTO",       "pos": Vector2(95.0, 255.0),   "radius": 165.0},
	{"id": "fazenda",      "name": "FAZENDA ABANDONADA", "pos": Vector2(410.0, 170.0),  "radius": 160.0},
	{"id": "aviao",        "name": "AVIÃO CAÍDO",        "pos": Vector2(-185.0, 485.0), "radius": 135.0},
	{"id": "torres_solares","name": "TORRES SOLARES",    "pos": Vector2(210.0, 75.0),   "radius": 135.0},
	{"id": "cidade_neon",  "name": "CIDADE NEON",        "pos": Vector2(-190.0, -230.0),"radius": 135.0},
	{"id": "vila_central", "name": "VILA CENTRAL",       "pos": Vector2(-145.0, 260.0), "radius": 130.0},
]

const BOT_NAMES: Array[String] = [
	"Kael_BR", "Vex77", "LumaX", "RafaJet", "Nyx_SA", "Trovão99", "SoraBR",
	"Draco_05", "Mila_Pro", "Kira_GG", "ZenoBR", "Bia_Neo", "TigasX", "Fluxo24",
	"Yuri_OP", "Gabi_Ace", "Léo_Jet", "PietroX", "ViniBR", "Aninha_GG",
]

const KILL_PLANE_Y: float = -25.0
const PERIMETER_RADIUS: float = 860.0
const STORM_TICK_INTERVAL: float = 0.5
const MAP_WORLD_HALF: float = 800.0
const TOTAL_PLAYERS: int = 40
const TacticalCompassScript := preload("res://scripts/arena/tactical_compass.gd")
const TacticalMapOverlayScript := preload("res://scripts/arena/tactical_map_overlay.gd")
const DamageDirectionHUDScript := preload("res://scripts/arena/damage_direction_hud.gd")
const KillStreakBannerScript := preload("res://scripts/arena/kill_streak_banner.gd")
const QuickBackpackOverlayScript := preload("res://scripts/arena/quick_backpack_overlay.gd")

@onready var player: CharacterBody3D = $JadePlayer
@onready var zone_wall: MeshInstance3D = $SafeZoneWall
@onready var spawn_points_root: Node3D = $SpawnPoints
@onready var hud_root: Control = $HUD/Root
@onready var drop_ship_system: DropShipSystem = get_node_or_null("DropShipSystem") as DropShipSystem

var loot_system: LootSystem = null
var bot_manager: BotManager = null
var remote_player_manager: Node3D = null
var _is_mp_match: bool = false
const WARMUP_DURATION_SEC: float = 15.0
var warmup_active: bool = false
var _is_spectator_mode: bool = false
var _spectator_cam: Node3D = null
var warmup_remaining: float = WARMUP_DURATION_SEC
var _warmup_qa_freeze: bool = false
var _warmup_banner: PanelContainer = null
var _warmup_label: Label = null
var foliage_field: FoliageField = null
var map_chunk_culler: Node = null
var _terrain_shader_mat: ShaderMaterial = null

var match_start_msec: int = 0
var elapsed_override_sec: float = -1.0

# Safe Zone + Next Safe Zone state
var _phase_centers: Array[Vector2] = []
var zone_center: Vector2 = Vector2.ZERO
var zone_radius: float = 800.0
var next_zone_center: Vector2 = Vector2(90.0, 45.0)
var next_zone_radius: float = 520.0
var zone_phase: int = 1
var zone_is_shrinking: bool = false
var zone_dps: float = 1.0
var zone_state_text: String = "FASE 1/8 • ÁREA SEGURA EM 01:30"
var _last_alert_key: String = ""
var _was_outside_zone: bool = false
var storm_tick_accum: float = 0.0
var storm_damage_frac: float = 0.0
var _vignette_pulse: float = 0.0

# 40-player Ranked Match state
var alive_count: int = TOTAL_PLAYERS
var player_kills: int = 0
var player_damage: int = 0
var is_eliminated: bool = false
var _match_finished: bool = false
var _sim_kill_timer: float = 6.5
var _sim_rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _kill_feed_entries: Array[Dictionary] = []

# Combat VFX & Damage Numbers
var _active_tracers: Array[Dictionary] = []
var _floating_dmgs: Array[Dictionary] = []
var _nearest_pickup: Dictionary = {}

# HUD refs
var shield_bar: ProgressBar
var shield_label: Label
var hp_bar: ProgressBar
var hp_label: Label
var zone_label: Label
var zone_dist_label: Label
var storm_warning_label: Label
var storm_vignette: Control
var phase_alert_panel: PanelContainer
var phase_alert_label: Label
var _alert_tween: Tween
var poi_label: Label
var _cities_builder: Node3D = null
var _duo_hud_panel: PanelContainer = null
var _duo_name_lbl: Label = null
var _duo_hp_bar: ProgressBar = null
var _duo_sh_bar: ProgressBar = null
var _duo_status_lbl: Label = null
var _is_duo_match: bool = false
var _duo_teammate_id: String = ""
var _duo_teammate_state: Dictionary = {}
var alive_label: Label
var kills_label: Label
var damage_label: Label
var rank_pill_label: Label
var kill_feed_box: VBoxContainer
var jetpack_label: Label
var heal_label: Label
var roll_label: Label
var minimap_overlay: Control
var tactical_compass: Control = null
var tactical_map_overlay: Control = null
var damage_dir_hud: Control = null
var kill_streak_banner: Control = null
var quick_backpack: Control = null
var backpack_hud_btn: Button = null
var _auto_loot_toast: Label = null
var _auto_loot_toast_ttl: float = 0.0
var _waypoint_active: bool = false
var _waypoint_world: Vector2 = Vector2.ZERO
var defeat_overlay: Control

# Combat HUD refs
var crosshair_overlay: Control
var damage_numbers_layer: Control
var pickup_prompt_panel: PanelContainer
var pickup_prompt_label: Label
var weapon_slot_panels: Array[PanelContainer] = []
var weapon_slot_names: Array[Label] = []
var weapon_slot_ammos: Array[Label] = []
var weapon_slot_icons: Array[TextureRect] = []
var weapon_slot_bars: Array[ColorRect] = []
var _pause_menu_overlay: Control = null
var consumable_panel: PanelContainer
var mobile_touch_hud: MobileTouchHUD = null
const HUD_TEXT_INTERVAL := 0.1
var _hud_text_accum: float = 1.0
var _hud_drop_state_cache: int = -99
var _hud_drop_can_jump_cache: bool = false
var _hud_drop_visible_cache: bool = false
var fps_badge_label: Label = null
var _arena_fps_accum: float = 0.0
var desktop_ctrl_hint_label: Label = null
var vitals_panel: PanelContainer = null
var bottom_right_combat_stack: VBoxContainer = null
var ability_cards_row: HBoxContainer = null
var consumable_label: Label


class MinimapOverlay extends Control:
	var arena_ref: Node = null

	func _world_to_px(w: Vector2, sz: Vector2) -> Vector2:
		var center_px := Vector2(sz.x * 0.5, sz.y * 0.5)
		var scale_x := (sz.x * 0.28) / 800.0
		var scale_y := (sz.y * 0.45) / 800.0
		return center_px + Vector2(w.x * scale_x, w.y * scale_y)

	func _draw_world_circle(center_w: Vector2, radius_w: float, col: Color, width: float) -> void:
		var sz := size
		var center_px := Vector2(sz.x * 0.5, sz.y * 0.5)
		var scale_x := (sz.x * 0.28) / 800.0
		var scale_y := (sz.y * 0.45) / 800.0
		var pts := PackedVector2Array()
		var segs := 64
		for i in range(segs + 1):
			var a := TAU * float(i) / float(segs)
			var wx := center_w.x + cos(a) * radius_w
			var wy := center_w.y + sin(a) * radius_w
			pts.append(center_px + Vector2(wx * scale_x, wy * scale_y))
		draw_polyline(pts, col, width, true)

	func _draw_dashed_line_2d(from_pt: Vector2, to_pt: Vector2, col: Color, width: float = 1.6, dash_len: float = 5.0, gap_len: float = 4.0) -> void:
		var delta := to_pt - from_pt
		var total := delta.length()
		if total <= 2.0:
			return
		var dir := delta / total
		var d := 0.0
		while d < total:
			var seg_end := minf(d + dash_len, total)
			draw_line(from_pt + dir * d, from_pt + dir * seg_end, col, width, true)
			d += dash_len + gap_len

	func _draw() -> void:
		if arena_ref == null:
			return
		var sz := size
		if sz.x <= 1.0 or sz.y <= 1.0:
			return

		# 1. Current Storm / Safe Zone boundary (glowing cyan/blue)
		var zc: Vector2 = arena_ref.zone_center
		var zr: float = arena_ref.zone_radius
		_draw_world_circle(zc, zr, Color(0.18, 0.85, 1.0, 0.96), 2.4)

		# 2. Next Safe Zone circle (crisp white — Próxima Área Segura)
		var nzc: Vector2 = arena_ref.next_zone_center
		var nzr: float = arena_ref.next_zone_radius
		if nzr > 1.0:
			_draw_world_circle(nzc, nzr, Color(1.0, 1.0, 1.0, 0.94), 1.9)

		# 2b. Drop Ship dashed golden trajectory + live airplane chevron
		if arena_ref.drop_ship_system != null:
			var route: Dictionary = arena_ref.drop_ship_system.get_route_2d()
			if bool(route.get("active", false)):
				var s_px := _world_to_px(route["start"] as Vector2, sz)
				var e_px := _world_to_px(route["end"] as Vector2, sz)
				_draw_dashed_line_2d(s_px, e_px, Color(1.0, 0.90, 0.30, 0.96), 2.6, 7.0, 4.5)
				var ship_px := _world_to_px(route["ship_pos"] as Vector2, sz)
				var sdir: Vector2 = (route["ship_dir"] as Vector2).normalized()
				var sright := Vector2(-sdir.y, sdir.x)
				var nose := ship_px + sdir * 9.5
				var wing_l := ship_px - sdir * 2.0 - sright * 8.5
				var tail := ship_px - sdir * 6.5
				var wing_r := ship_px - sdir * 2.0 + sright * 8.5
				var plane_poly := PackedVector2Array([nose, wing_l, tail, wing_r])
				draw_colored_polygon(plane_poly, Color("#FFF7D6"))
				draw_polyline(PackedVector2Array([nose, wing_l, tail, wing_r, nose]), Color("#F59E0B"), 1.8, true)

		# 2c. Inimigos revelados pelo Pulso Radar (Kira Neon) — marcadores vermelhos pulsantes
		if arena_ref.bot_manager != null and arena_ref.bot_manager.has_method("get_radar_revealed_positions"):
			var r_positions: Array = arena_ref.bot_manager.call("get_radar_revealed_positions")
			var pulse := 0.5 + 0.5 * sin(float(Time.get_ticks_msec()) * 0.012)
			for rpos_v in r_positions:
				var rpos: Vector3 = rpos_v
				var rpx := _world_to_px(Vector2(clampf(rpos.x, -840.0, 840.0), clampf(rpos.z, -840.0, 840.0)), sz)
				draw_arc(rpx, 4.5 + pulse * 4.5, 0.0, TAU, 16, Color(1.0, 0.22, 0.28, 0.85 - pulse * 0.45), 1.6, true)
				draw_circle(rpx, 3.2, Color("#FB7185"))

		# 3. Player arrow + dashed guide line when outside Next Safe Zone
		if arena_ref.player != null:
			var p3: Vector3 = arena_ref.player.global_position
			var p_w := Vector2(clampf(p3.x, -840.0, 840.0), clampf(p3.z, -840.0, 840.0))
			var p_px := _world_to_px(p_w, sz)

			var to_next := nzc - p_w
			var dist_next := to_next.length()
			if nzr > 1.0 and dist_next > nzr:
				var edge_w := nzc - to_next.normalized() * nzr
				var edge_px := _world_to_px(edge_w, sz)
				_draw_dashed_line_2d(p_px, edge_px, Color(1.0, 1.0, 1.0, 0.85), 1.6, 5.0, 4.0)

			var yaw := 0.0
			var vr := arena_ref.player.get_node_or_null("VisualRoot") as Node3D
			if vr:
				yaw = vr.rotation.y
			var fwd := Vector2(sin(yaw), cos(yaw)).normalized()
			var right := Vector2(-fwd.y, fwd.x)
			var tip := p_px + fwd * 8.0
			var left_pt := p_px - fwd * 5.0 - right * 5.0
			var right_pt := p_px - fwd * 5.0 + right * 5.0
			draw_colored_polygon(PackedVector2Array([tip, left_pt, right_pt]), Color("#FFEE58"))
			draw_polyline(PackedVector2Array([tip, left_pt, right_pt, tip]), Color("#0D1B2A"), 1.6, true)


class CrosshairOverlay extends Control:
	var spread_px: float = 7.0
	var hitmarker_timer: float = 0.0
	var hitmarker_duration: float = 0.18
	var hitmarker_is_headshot: bool = false
	var hitmarker_is_kill: bool = false

	func trigger_fire_kick() -> void:
		spread_px = minf(20.0, spread_px + 5.5)
		queue_redraw()

	## Hitmarker em X: branco/ciano no acerto normal, dourado (headshot) ou vermelho (eliminacao), maior.
	func trigger_hitmarker(is_headshot: bool, duration: float = 0.18, is_kill: bool = false) -> void:
		hitmarker_timer = duration
		hitmarker_duration = maxf(duration, 0.01)
		hitmarker_is_headshot = is_headshot
		hitmarker_is_kill = is_kill
		queue_redraw()

	func _process(delta: float) -> void:
		var dirty := false
		if spread_px > 7.01:
			spread_px = lerpf(spread_px, 7.0, clampf(delta * 14.0, 0.0, 1.0))
			dirty = true
		if hitmarker_timer > 0.0:
			hitmarker_timer = maxf(0.0, hitmarker_timer - delta)
			dirty = true
		if dirty:
			queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var gap := spread_px
		var tick := 9.0
		var outline := Color(0.04, 0.07, 0.12, 0.85)
		var white := Color(1.0, 1.0, 1.0, 0.95)

		# 4 clean crosshair ticks with dark outline
		var dirs: Array[Vector2] = [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]
		for d in dirs:
			var p0 := c + d * gap
			var p1 := c + d * (gap + tick)
			draw_line(p0, p1, outline, 4.2, true)
			draw_line(p0, p1, white, 2.0, true)
		draw_circle(c, 1.8, white)

		# Hitmarker X animado (expande levemente e some em ~0.18 s)
		if hitmarker_timer > 0.0:
			var prog := 1.0 - clampf(hitmarker_timer / hitmarker_duration, 0.0, 1.0)
			var alpha := clampf(hitmarker_timer / hitmarker_duration, 0.0, 1.0)
			alpha = sqrt(alpha)
			var strong := hitmarker_is_headshot or hitmarker_is_kill
			var hm_col := Color("#E0FBFF")
			if hitmarker_is_kill:
				hm_col = Color("#FF4D5E")
			elif hitmarker_is_headshot:
				hm_col = Color("#FBBF24")
			hm_col.a = alpha
			var hm_out := Color(0.05, 0.05, 0.08, alpha * 0.9)
			var pop := 1.0 + 0.35 * (1.0 - prog) * (1.0 - prog)
			var inner := (7.0 if strong else 5.5) * pop
			var outer := (19.0 if strong else 14.0) * pop
			var diags: Array[Vector2] = [
				Vector2(-1, -1).normalized(),
				Vector2(1, -1).normalized(),
				Vector2(-1, 1).normalized(),
				Vector2(1, 1).normalized(),
			]
			for dg in diags:
				draw_line(c + dg * inner, c + dg * outer, hm_out, 5.0 if strong else 4.4, true)
				draw_line(c + dg * inner, c + dg * outer, hm_col, 2.8 if strong else 2.3, true)
			if not strong:
				# leve toque ciano nas pontas do X normal
				var cy := Color("#22D3EE")
				cy.a = alpha * 0.9
				for dg in diags:
					draw_line(c + dg * lerpf(inner, outer, 0.6), c + dg * outer, cy, 2.3, true)


func _ready() -> void:
	if SoundManager:
		SoundManager.stop_bgm()
	match_start_msec = Time.get_ticks_msec()
	_sim_rng.seed = 20260511
	_generate_deterministic_zone_centers()
	_apply_painterly_terrain_shader()
	_build_hud()
	_spawn_player_at_poi("Spawn_LagoAzul_N")

	var spawn_positions := _collect_spawn_marker_positions()
	loot_system = LootSystem.new()
	loot_system.name = "LootSystem"
	add_child(loot_system)
	loot_system.setup(POIS, spawn_positions)

	# Coesão de direção de arte: materiais dos POIs + balizas táticas (laranja/ciano)
	var poi_cohesion: Node = (load("res://scripts/arena/poi_cohesion_upgrader.gd") as GDScript).new()
	poi_cohesion.name = "PoiCohesionUpgrader"
	add_child(poi_cohesion)
	poi_cohesion.apply(get_node_or_null("IlhaVerdeMap"), loot_system.get_terrain_height)

	var oc_init := get_node_or_null("/root/OnlineClient")
	_is_mp_match = oc_init != null and oc_init.has_method("is_in_multiplayer_match") and bool(oc_init.call("is_in_multiplayer_match"))
	var spawn_bots_count := BotManager.DEFAULT_BOT_COUNT
	if _is_mp_match:
		var mdata: Dictionary = oc_init.get("active_match")
		if mdata.has("match_seed"):
			_sim_rng.seed = int(mdata.get("match_seed", 424242))
		if not bool(mdata.get("fill_bots", true)):
			spawn_bots_count = 0

	# Constrói as 3 Cidades Estilo Fortnite (Torres Solares, Cidade Neon, Vila Central) + Props da Pré-Partida
	_cities_builder = FortniteCitiesBuilderScript.new()
	_cities_builder.name = "FortniteCitiesBuilder"
	add_child(_cities_builder)
	_cities_builder.call("build_all", Callable(loot_system, "get_terrain_height"), loot_system)

	bot_manager = BotManager.new()
	bot_manager.name = "BotManager"
	add_child(bot_manager)
	bot_manager.setup(POIS, player, loot_system, spawn_positions, spawn_bots_count)

	# Modo Ranqueada Duo (com amigo online OU parceiro IA personagem real)
	_is_duo_match = (GameState != null and GameState.is_duo_mode())
	if _is_mp_match and oc_init != null:
		var mdata_duo: Dictionary = oc_init.get("active_match")
		if str(mdata_duo.get("mode", "")).to_lower().find("duo") != -1 or bool(mdata_duo.get("is_duo", false)):
			_is_duo_match = true
			var my_id := str(oc_init.get("local_player_id"))
			var my_team := str(mdata_duo.get("team_id", ""))
			var plist: Array = mdata_duo.get("players", []) if typeof(mdata_duo.get("players")) == TYPE_ARRAY else []
			for pe in plist:
				if typeof(pe) == TYPE_DICTIONARY:
					var pd := pe as Dictionary
					var pid := str(pd.get("player_id", pd.get("playerId", "")))
					if pid != "" and pid != my_id and (my_team == "" or str(pd.get("team_id", "")) == my_team):
						_duo_teammate_id = pid
						_duo_teammate_state = pd.duplicate(true)
						break
	if _is_duo_match:
		_build_duo_teammate_hud()
		if _duo_teammate_id == "":
			var inv_m := get_node_or_null("/root/InventoryManager")
			var my_cid := str(inv_m.call("get_equipped_character_id")) if (inv_m != null and inv_m.has_method("get_equipped_character_id")) else "char_ayla"
			var ally_pos := player.global_position + Vector3(3.5, 0.0, -2.5)
			bot_manager.spawn_duo_ai_partner(ally_pos, my_cid)

	remote_player_manager = RemotePlayerManagerScript.new()
	remote_player_manager.name = "RemotePlayerManager"
	add_child(remote_player_manager)
	if _is_mp_match:
		_setup_multiplayer_match()
	bot_manager.bot_hit.connect(_on_bot_hit)
	bot_manager.bot_eliminated.connect(_on_bot_eliminated)
	bot_manager.bot_fired.connect(_on_bot_fired)

	var init_foliage_scale := float(GraphicsSettings.current.get("foliage_distance", 1.0)) if GraphicsSettings != null else 1.0
	foliage_field = FoliageField.new()
	foliage_field.name = "FoliageField"
	add_child(foliage_field)
	foliage_field.setup(loot_system, init_foliage_scale)
	var _tree_map := get_node_or_null("IlhaVerdeMap")
	if is_instance_valid(_tree_map) and foliage_field.has_method("upgrade_tree_foliage"):
		foliage_field.upgrade_tree_foliage(_tree_map)

	# Culling ativo de tudo que fica atrás da câmera + distância espacial (MapChunkCuller)
	map_chunk_culler = MapChunkCullerScript.new()
	map_chunk_culler.name = "MapChunkCuller"
	add_child(map_chunk_culler)
	map_chunk_culler.setup(self)

	if player:
		if player.has_signal("hud_updated"):
			player.hud_updated.connect(_on_player_hud_updated)
		if player.has_signal("loadout_updated"):
			player.loadout_updated.connect(_on_player_loadout_updated)
		if player.has_signal("weapon_fired"):
			player.weapon_fired.connect(_on_player_weapon_fired)
		if player.has_signal("pickup_requested"):
			player.pickup_requested.connect(_on_player_pickup_requested)
		if player.has_signal("player_eliminated"):
			player.player_eliminated.connect(_on_player_eliminated)
		if player.has_signal("damage_taken_from"):
			player.damage_taken_from.connect(func(atk_pos: Vector3, _amt: int) -> void:
				if damage_dir_hud != null:
					damage_dir_hud.add_damage_direction(atk_pos)
			)
		if player.has_signal("radar_pulse_triggered"):
			player.radar_pulse_triggered.connect(_on_player_radar_pulse)
		if player.has_signal("unique_ability_triggered"):
			player.unique_ability_triggered.connect(_on_player_unique_ability)
		if player.has_method("_emit_hud"):
			player._emit_hud()
		if player.has_method("_emit_loadout"):
			player._emit_loadout()

	if GraphicsSettings != null:
		GraphicsSettings.apply_to_scene(self)
		if not GraphicsSettings.settings_changed.is_connected(_on_graphics_settings_changed):
			GraphicsSettings.settings_changed.connect(_on_graphics_settings_changed)
	if drop_ship_system != null:
		drop_ship_system.setup(player, hud_root)
	if mobile_touch_hud != null:
		mobile_touch_hud.move_to_front()
	var touch_on := OS.has_feature("android") or OS.has_feature("mobile") or OS.has_feature("ios") or (GraphicsSettings != null and GraphicsSettings.touch_controls_enabled)
	set_mobile_touch_enabled(touch_on)

	_update_safe_zone_deterministic(0.0)
	_refresh_ranked_hud()
	if GameState != null and GameState.is_spectator:
		_enter_spectator_mode()
	else:
		_start_warmup()


func _exit_tree() -> void:
	_disconnect_multiplayer_signals()
	if GraphicsSettings != null and GraphicsSettings.settings_changed.is_connected(_on_graphics_settings_changed):
		GraphicsSettings.settings_changed.disconnect(_on_graphics_settings_changed)
	for tr in _active_tracers:
		var n := tr.get("node") as Node3D
		if is_instance_valid(n):
			if n.get_parent() == self:
				remove_child(n)
			n.free()
	_active_tracers.clear()
	for fd in _floating_dmgs:
		var lbl := fd.get("label") as Label
		if is_instance_valid(lbl):
			if lbl.get_parent() != null:
				lbl.get_parent().remove_child(lbl)
			lbl.free()
	_floating_dmgs.clear()
	_terrain_shader_mat = null


func _collect_spawn_marker_positions() -> Array[Vector3]:
	var pts: Array[Vector3] = []
	if spawn_points_root != null:
		for ch in spawn_points_root.get_children():
			if ch is Marker3D:
				pts.append((ch as Marker3D).global_position)
	return pts


func _generate_deterministic_zone_centers() -> void:
	_phase_centers.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 202605
	var prev_center := Vector2.ZERO
	_phase_centers.append(prev_center)
	for ph in SAFE_ZONE_PHASES:
		var r0 := float(ph["r_start"])
		var r1 := float(ph["r_end"])
		var max_shift := maxf(0.0, (r0 - r1) * 0.58)
		var angle := rng.randf_range(0.0, TAU)
		var dist := rng.randf_range(max_shift * 0.25, max_shift)
		var next_c := prev_center + Vector2(cos(angle), sin(angle)) * dist
		if next_c.length() > 420.0:
			next_c = next_c.normalized() * 420.0
		_phase_centers.append(next_c)
		prev_center = next_c


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var kc := (event as InputEventKey).keycode
		if kc == KEY_M and tactical_map_overlay != null:
			if tactical_map_overlay.visible:
				tactical_map_overlay.close_map()
			else:
				if quick_backpack != null and quick_backpack.visible:
					quick_backpack.close_backpack()
				tactical_map_overlay.open_map()
			return
		elif kc == KEY_B and quick_backpack != null:
			if quick_backpack.visible:
				quick_backpack.close_backpack()
			else:
				if tactical_map_overlay != null and tactical_map_overlay.visible:
					tactical_map_overlay.close_map()
				quick_backpack.open_backpack()
			return
	if _match_finished:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var kc := (event as InputEventKey).keycode
		if OS.is_debug_build() and kc == KEY_F8:
			register_player_kill()
		elif OS.is_debug_build() and kc == KEY_F9:
			_finish_ranked_match(1, true)
		elif OS.is_debug_build() and kc == KEY_F10:
			_finish_ranked_match(maxi(2, alive_count), false)


func _spawn_player_at_poi(marker_name: String) -> void:
	if player == null or spawn_points_root == null:
		return
	var marker := spawn_points_root.get_node_or_null(marker_name) as Marker3D
	if marker == null and spawn_points_root.get_child_count() > 0:
		marker = spawn_points_root.get_child(0) as Marker3D
	if marker:
		player.global_position = marker.global_position
		player.velocity = Vector3.ZERO


func _process(delta: float) -> void:
	_tick_tracers(delta)
	_tick_floating_damage(delta)


func _physics_process(delta: float) -> void:
	if warmup_active:
		_tick_warmup(delta)
		return

	var elapsed := elapsed_override_sec if elapsed_override_sec >= 0.0 else float(Time.get_ticks_msec() - match_start_msec) / 1000.0
	_update_safe_zone_deterministic(elapsed)

	if _is_spectator_mode:
		if bot_manager != null:
			bot_manager.update_zone(zone_center, zone_radius, zone_dps, true)
		return

	if player == null or is_eliminated or _match_finished:
		return

	var drop_active := drop_ship_system != null and drop_ship_system.is_drop_active()
	if mobile_touch_hud != null and mobile_touch_hud.visible and drop_ship_system != null:
		# v0.13: só recalcula o botão contextual quando o estado/permissão de salto muda (evita Dictionary por frame).
		var ds_state: int = int(drop_ship_system.state)
		var can_jump_now: bool = ds_state == DropShipSystem.DropState.IN_PLANE and drop_ship_system.flight_progress >= DropShipSystem.JUMP_START_PROGRESS and drop_ship_system.flight_progress <= DropShipSystem.AUTO_EJECT_PROGRESS
		if ds_state != _hud_drop_state_cache or can_jump_now != _hud_drop_can_jump_cache or mobile_touch_hud.visible != _hud_drop_visible_cache:
			_hud_drop_state_cache = ds_state
			_hud_drop_can_jump_cache = can_jump_now
			_hud_drop_visible_cache = mobile_touch_hud.visible
			mobile_touch_hud.set_drop_phase(
				ds_state == DropShipSystem.DropState.IN_PLANE,
				ds_state == DropShipSystem.DropState.FREEFALL,
				ds_state == DropShipSystem.DropState.PARACHUTE,
				can_jump_now
			)
	if fps_badge_label != null:
		_arena_fps_accum += delta
		if _arena_fps_accum >= 0.25:
			_arena_fps_accum = 0.0
			var fps_val := int(round(Engine.get_frames_per_second()))
			fps_badge_label.text = "%d FPS" % fps_val
			if fps_val >= 50:
				fps_badge_label.add_theme_color_override("font_color", Color("#4ADE80"))
			elif fps_val >= 28:
				fps_badge_label.add_theme_color_override("font_color", Color("#FACC15"))
			else:
				fps_badge_label.add_theme_color_override("font_color", Color("#F87171"))
	if crosshair_overlay:
		crosshair_overlay.visible = not drop_active

	if bot_manager != null:
		bot_manager.update_zone(zone_center, zone_radius, zone_dps, not drop_active)

	_tick_match_simulation(delta)

	var p := player.global_position
	if _is_duo_match:
		_update_duo_teammate_hud()
	if drop_active:
		if _warmup_banner != null and _warmup_banner.visible:
			_warmup_banner.visible = false
		if pickup_prompt_panel:
			pickup_prompt_panel.visible = false
		_hud_text_accum += delta
		if _hud_text_accum >= HUD_TEXT_INTERVAL:
			_hud_text_accum = 0.0
			if poi_label:
				poi_label.text = "✈ " + get_current_poi_name(p)
			if minimap_overlay:
				minimap_overlay.queue_redraw()
		return

	# Atualiza prompt [F] Pegar Loot quando perto de algum item no chão
	_update_pickup_prompt(p)

	# Kill-plane & island perimeter safety
	var dist_origin := Vector2(p.x, p.z).length()
	if p.y < KILL_PLANE_Y or dist_origin > PERIMETER_RADIUS:
		if player.has_method("take_damage"):
			player.take_damage(999, true)
		return

	# Storm DPS check every 0.5s
	var p2 := Vector2(p.x, p.z)
	var dist_zone := p2.distance_to(zone_center)
	var outside_zone := dist_zone > zone_radius

	var dist_to_next_edge := maxf(0.0, p2.distance_to(next_zone_center) - next_zone_radius)
	_hud_text_accum += delta
	var hud_text_tick := _hud_text_accum >= HUD_TEXT_INTERVAL
	if hud_text_tick:
		_hud_text_accum = 0.0
	if zone_dist_label and hud_text_tick:
		if dist_to_next_edge <= 0.5:
			zone_dist_label.text = "✓ DENTRO DA PRÓXIMA ÁREA SEGURA"
			zone_dist_label.add_theme_color_override("font_color", Color("#4ADE80"))
		else:
			zone_dist_label.text = "➜ %.0f m para a Próxima Área Segura" % dist_to_next_edge
			zone_dist_label.add_theme_color_override("font_color", Color("#FDE047"))

	if outside_zone and not _was_outside_zone:
		if SoundManager:
			SoundManager.play_sfx("storm_warning")
	_was_outside_zone = outside_zone

	if storm_warning_label:
		storm_warning_label.visible = outside_zone
		if outside_zone and hud_text_tick:
			storm_warning_label.text = "⚠ FORA DA ÁREA SEGURA! (-%.0f HP/s)" % zone_dps

	if storm_vignette:
		storm_vignette.visible = outside_zone
		if outside_zone:
			_vignette_pulse += delta * 4.2
			storm_vignette.modulate.a = 0.55 + 0.35 * sin(_vignette_pulse)

	if outside_zone:
		storm_tick_accum += delta
		while storm_tick_accum >= STORM_TICK_INTERVAL:
			storm_tick_accum -= STORM_TICK_INTERVAL
			storm_damage_frac += zone_dps * STORM_TICK_INTERVAL
			var dmg_int := int(floor(storm_damage_frac))
			if dmg_int >= 1:
				storm_damage_frac -= float(dmg_int)
				if player.has_method("take_damage"):
					player.take_damage(dmg_int, true)
	else:
		storm_tick_accum = 0.0

	if poi_label and hud_text_tick:
		poi_label.text = "📍 " + get_current_poi_name(p)
	if minimap_overlay and hud_text_tick:
		minimap_overlay.queue_redraw()
	if player != null and is_instance_valid(player):
		var pyaw := 0.0
		if "camera_pivot" in player and player.camera_pivot != null:
			pyaw = player.camera_pivot.rotation.y
		if tactical_compass != null:
			tactical_compass.update_compass(pyaw, Vector2(player.global_position.x, player.global_position.z), next_zone_center, _waypoint_active, _waypoint_world)
		if damage_dir_hud != null:
			var php := int(player.get("hp")) if "hp" in player else 100
			damage_dir_hud.update_player_state(php, pyaw, player.global_position)
	if _auto_loot_toast_ttl > 0.0:
		_auto_loot_toast_ttl -= delta
		if _auto_loot_toast_ttl <= 0.0 and _auto_loot_toast != null:
			_auto_loot_toast.visible = false


func _update_pickup_prompt(player_pos: Vector3) -> void:
	if loot_system == null or pickup_prompt_panel == null or pickup_prompt_label == null:
		return
	_nearest_pickup = loot_system.find_nearest_pickup(player_pos, 3.8)
	if not _nearest_pickup.is_empty():
		var auto_on := GraphicsSettings.is_auto_loot_enabled() if GraphicsSettings and GraphicsSettings.has_method("is_auto_loot_enabled") else true
		var p_dist := player_pos.distance_to(_nearest_pickup.get("pos", player_pos + Vector3(10, 0, 10)))
		var p_kind := str(_nearest_pickup.get("kind", ""))
		if auto_on and p_dist <= 2.6 and (p_kind == "ammo" or p_kind == "medkit" or p_kind == "shield" or p_kind == "consumable"):
			var collected := loot_system.collect_pickup(int(_nearest_pickup["id"]))
			if not collected.is_empty() and player != null and player.has_method("equip_pickup"):
				player.call("equip_pickup", collected)
				if SoundManager != null and SoundManager.has_method("play_sfx"):
					SoundManager.play_sfx("loot_pickup")
				_show_auto_loot_toast("AUTO-LOOT: +%s" % str(collected.get("label_text", "Suprimento")))
				_nearest_pickup = loot_system.find_nearest_pickup(player_pos, 3.8)
	if _nearest_pickup.is_empty():
		pickup_prompt_panel.visible = false
		if mobile_touch_hud != null:
			mobile_touch_hud.set_loot_prompt(false)
		return
	var label_txt: String = str(_nearest_pickup.get("label_text", "Item"))
	var col: Color = _nearest_pickup.get("rarity_color", Color("#38BDF8"))
	var touch_active := mobile_touch_hud != null and mobile_touch_hud.visible
	if mobile_touch_hud != null:
		mobile_touch_hud.set_loot_prompt(touch_active, label_txt, col)
	pickup_prompt_label.text = "[F] Pegar %s" % label_txt
	var sb := pickup_prompt_panel.get_theme_stylebox("panel") as StyleBoxFlat
	if sb != null:
		sb.border_color = col
	pickup_prompt_panel.visible = not touch_active


func _on_player_pickup_requested() -> void:
	if loot_system == null or player == null:
		return
	var near := loot_system.find_nearest_pickup(player.global_position, 3.8)
	if near.is_empty():
		return
	var collected := loot_system.collect_pickup(int(near["id"]))
	if not collected.is_empty() and player.has_method("equip_pickup"):
		player.call("equip_pickup", collected)
		_update_pickup_prompt(player.global_position)


func _on_player_weapon_fired(origin: Vector3, direction: Vector3, weapon: Dictionary) -> void:
	if crosshair_overlay and crosshair_overlay.has_method("trigger_fire_kick"):
		crosshair_overlay.call("trigger_fire_kick")

	var world := get_world_3d()
	var space := world.direct_space_state if world != null else null
	var pellets: int = maxi(1, int(weapon.get("pellets", 1)))
	var spread: float = float(weapon.get("spread", 0.012))
	var max_range: float = float(weapon.get("range", 120.0))
	var base_dmg: float = float(weapon.get("damage", 24.0))
	var hs_mult: float = float(weapon.get("headshot_mult", 1.6))
	var w_name: String = str(weapon.get("name", "AR-24 Neo"))
	var t_col: Color = weapon.get("tracer_color", Color("#38BDF8"))

	# Origem visual do tracer na mão direita da Jade (mais bonito que sair do centro da câmera)
	var muzzle_pos := origin + direction * 1.4 + Vector3(0.0, -0.18, 0.0)
	if player != null:
		var cp_node := player.get_node_or_null("CameraPivot") as Node3D
		var cam_right: Vector3 = cp_node.global_transform.basis.x if cp_node != null else Vector3.RIGHT
		muzzle_pos = player.global_position + Vector3(0.0, 1.38, 0.0) + cam_right * 0.34 + direction * 0.55

	var any_hit := false
	var any_hs := false
	var total_dmg_this_shot := 0
	var last_hit_pos := Vector3.ZERO
	var any_shield := false
	var any_kill := false
	if _is_mp_match:
		var oc_sh := get_node_or_null("/root/OnlineClient")
		if oc_sh != null:
			oc_sh.call("send_player_shoot", muzzle_pos, direction, str(weapon.get("id", "ar")), w_name)

	for i in range(pellets):
		var shot_dir := direction
		if pellets > 1 or spread > 0.004:
			shot_dir = (direction + Vector3(
				_sim_rng.randf_range(-spread, spread),
				_sim_rng.randf_range(-spread * 0.8, spread * 0.8),
				_sim_rng.randf_range(-spread, spread)
			)).normalized()
		var end_pt := origin + shot_dir * max_range
		if space != null:
			var q := PhysicsRayQueryParameters3D.create(origin, end_pt)
			q.collision_mask = 1 | 4 # World (layer 1) + Bot Hitboxes (layer 3)
			if player != null:
				q.exclude = [player.get_rid()]
			var hit := space.intersect_ray(q)
			if not hit.is_empty():
				end_pt = hit["position"] as Vector3
				var collider: Object = hit.get("collider")
				if collider != null and collider.has_meta("bot_id") and bot_manager != null:
					var bid: int = int(collider.get_meta("bot_id"))
					var is_hs: bool = bool(collider.get_meta("is_headshot", false))
					var ab_dmg_mult := float(player.call("get_damage_multiplier")) if (player != null and player.has_method("get_damage_multiplier")) else 1.0
					var dmg_f := base_dmg * (hs_mult if is_hs else 1.0) * ab_dmg_mult
					if warmup_active:
						any_hit = true
						any_hs = any_hs or is_hs
						last_hit_pos = end_pt
						continue
					var res := bot_manager.apply_damage(bid, dmg_f, is_hs, true, w_name, "VOCÊ")
					if bool(res.get("hit", false)):
						any_hit = true
						any_hs = any_hs or is_hs
						total_dmg_this_shot += int(res.get("damage", 0))
						last_hit_pos = end_pt
						any_shield = any_shield or int(res.get("shield_damage", 0)) > 0
						if bool(res.get("shield_broken", false)) and SoundManager:
							SoundManager.play_sfx("shield_break")
						any_kill = any_kill or bool(res.get("eliminated", false))
				elif collider != null and collider.has_meta("remote_player_id"):
					var r_pid := str(collider.get_meta("remote_player_id"))
					var r_hs := bool(collider.get_meta("is_headshot", false))
					var ab_mult := float(player.call("get_damage_multiplier")) if (player != null and player.has_method("get_damage_multiplier")) else 1.0
					var r_dmg := base_dmg * (hs_mult if r_hs else 1.0) * ab_mult
					any_hit = true
					any_hs = any_hs or r_hs
					total_dmg_this_shot += int(round(r_dmg))
					last_hit_pos = end_pt
					if not warmup_active:
						var oc_hit := get_node_or_null("/root/OnlineClient")
						if oc_hit != null and player != null:
							oc_hit.call("send_player_hit", r_pid, r_dmg, r_hs, w_name, player.global_position)
		spawn_bullet_tracer(muzzle_pos, end_pt, t_col, 0.14)

	if any_hit:
		if not warmup_active:
			player_damage += total_dmg_this_shot
		_refresh_ranked_hud()
		if crosshair_overlay and crosshair_overlay.has_method("trigger_hitmarker"):
			crosshair_overlay.call("trigger_hitmarker", any_hs, 0.18, any_kill)
		if SoundManager:
			if any_hs:
				SoundManager.play_sfx("headshot")
			else:
				SoundManager.play_sfx("hitmarker", 0.04)
		spawn_floating_damage(last_hit_pos, total_dmg_this_shot, any_hs, 0.75, any_shield)


func _on_player_radar_pulse(origin: Vector3, radius: float, duration: float) -> void:
	var detected := 0
	if bot_manager != null and bot_manager.has_method("apply_radar_highlight"):
		detected = int(bot_manager.call("apply_radar_highlight", origin, radius, duration))
	_push_kill_feed("📡 PULSO RADAR: %d inimigo(s) detectado(s) em %.0fm!" % [detected, radius], true)
	if minimap_overlay:
		minimap_overlay.queue_redraw()


func _on_player_unique_ability(char_id: String, ability_name: String, _info: Dictionary) -> void:
	var msg := "✦ %s ATIVADO!" % ability_name.to_upper()
	if char_id == "char_ayla":
		msg = "⚡ SPRINT TURBO: +35%% VELOCIDADE +1 JETPACK!"
	elif char_id == "char_sora":
		msg = "☀ ESCUDO SOLAR: +45 ESCUDO!"
	elif char_id == "char_nyx":
		msg = "☾ SALTO ECLIPSE: DASH INVULNERÁVEL +15%% DANO!"
	elif char_id == "char_kira":
		return
	_push_kill_feed(msg, true)


func _on_bot_hit(_bot_id: int, _damage: int, _is_headshot: bool, _world_pos: Vector3, _hp_left: int, _shield_left: int) -> void:
	pass


func _on_bot_eliminated(bot_name: String, weapon_name: String, killer_name: String, world_pos: Vector3, attacker_is_player: bool) -> void:
	if _match_finished:
		return
	alive_count = maxi(1, alive_count - 1)
	var poi_name := get_current_poi_name(world_pos)
	if attacker_is_player:
		player_kills += 1
		if player != null and player.has_method("on_enemy_eliminated"):
			player.call("on_enemy_eliminated")
		_push_kill_feed("★ %s eliminou %s [%s] • %s" % [_hud_player_tag(), bot_name, weapon_name, poi_name], true)
		if kill_streak_banner != null:
			kill_streak_banner.trigger_kill(player_kills, bot_name)
		elif SoundManager:
			SoundManager.play_sfx("kill_confirm")
	else:
		_push_kill_feed("%s eliminou %s [%s] • %s" % [killer_name, bot_name, weapon_name, poi_name], false)
	_refresh_ranked_hud()
	if alive_count <= 1:
		_finish_ranked_match(1, true)


func _on_bot_fired(origin: Vector3, target: Vector3, color: Color) -> void:
	spawn_bullet_tracer(origin, target, color, 0.14)


func spawn_bullet_tracer(from_pos: Vector3, to_pos: Vector3, col: Color, duration: float = 0.14) -> void:
	var diff := to_pos - from_pos
	var dist := diff.length()
	if dist < 0.2:
		return
	var holder := Node3D.new()
	add_child(holder)
	var mid := (from_pos + to_pos) * 0.5
	holder.global_position = mid
	if absf(diff.normalized().dot(Vector3.UP)) > 0.99:
		holder.look_at(to_pos, Vector3.RIGHT)
	else:
		holder.look_at(to_pos, Vector3.UP)

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(col.r, col.g, col.b, 0.95)

	var beam := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.032
	cm.bottom_radius = 0.048
	cm.height = minf(dist, 180.0)
	cm.radial_segments = 8
	beam.mesh = cm
	beam.material_override = mat
	beam.rotation.x = PI * 0.5
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(beam)

	# Muzzle / impact core flash
	var flash := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.14
	sm.height = 0.28
	flash.mesh = sm
	flash.material_override = mat
	flash.position = Vector3(0.0, 0.0, minf(dist, 180.0) * 0.5)
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(flash)

	_active_tracers.append({"node": holder, "life": duration, "max_life": duration})


func _tick_tracers(delta: float) -> void:
	var i := _active_tracers.size() - 1
	while i >= 0:
		var tr := _active_tracers[i]
		var life: float = float(tr["life"]) - delta
		tr["life"] = life
		if life <= 0.0:
			var n := tr.get("node") as Node3D
			if is_instance_valid(n):
				remove_child(n)
				n.free()
			_active_tracers.remove_at(i)
		i -= 1


func spawn_floating_damage(world_pos: Vector3, amount: int, is_headshot: bool, duration: float = 0.75, hit_shield: bool = false) -> void:
	## Numero de dano flutuante 3D->2D: ciano (escudo), branco (corpo), dourado maior "CRÍTICO!" (headshot).
	if damage_numbers_layer == null:
		return
	# Limite de seguranca: nunca acumula labels demais em rajadas longas.
	while _floating_dmgs.size() >= 24:
		var oldest := _floating_dmgs.pop_front() as Dictionary
		var old_lbl := oldest.get("label") as Label
		if is_instance_valid(old_lbl):
			old_lbl.queue_free()
	var lbl := Label.new()
	var col := Color("#FFFFFF")
	var fsize := 19
	if is_headshot:
		lbl.text = "-%d CRÍTICO!" % amount
		col = Color("#FBBF24")
		fsize = 26
	elif hit_shield:
		lbl.text = "-%d" % amount
		col = Color("#22D3EE")
		fsize = 20
	else:
		lbl.text = "-%d" % amount
	lbl.add_theme_font_size_override("font_size", fsize)
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_outline_color", Color("#090D16"))
	lbl.add_theme_constant_override("outline_size", 5)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	damage_numbers_layer.add_child(lbl)

	var entry := {
		"label": lbl,
		"world_pos": world_pos + Vector3(0.0, 0.35, 0.0),
		"life": duration,
		"max_life": duration,
		"offset_y": 0.0,
		"drift_x": _sim_rng.randf_range(-14.0, 14.0),
	}
	_position_damage_label(entry)
	_floating_dmgs.append(entry)


func _position_damage_label(entry: Dictionary) -> void:
	var lbl := entry.get("label") as Label
	if not is_instance_valid(lbl):
		return
	var cam := get_viewport().get_camera_3d() if get_viewport() else null
	var wpos: Vector3 = entry.get("world_pos", Vector3.ZERO)
	var oy: float = float(entry.get("offset_y", 0.0))
	if cam != null and not cam.is_position_behind(wpos):
		var sp := cam.unproject_position(wpos)
		var half_w := lbl.size.x * 0.5
		lbl.position = sp + Vector2(-half_w + float(entry.get("drift_x", 0.0)), -24.0 - oy)
		lbl.visible = true
	else:
		var vp := get_viewport().get_visible_rect().size if get_viewport() else Vector2(1280, 720)
		lbl.position = vp * 0.5 + Vector2(22.0 + float(entry.get("drift_x", 0.0)), -36.0 - oy)
		lbl.visible = true


func _tick_floating_damage(delta: float) -> void:
	var i := _floating_dmgs.size() - 1
	while i >= 0:
		var fd := _floating_dmgs[i]
		var life: float = float(fd["life"]) - delta
		fd["life"] = life
		var life_frac := clampf(float(fd["life"]) / maxf(0.1, float(fd["max_life"])), 0.0, 1.0)
		fd["offset_y"] = float(fd["offset_y"]) + (26.0 + 40.0 * life_frac) * delta
		var lbl := fd.get("label") as Label
		if life <= 0.0 or not is_instance_valid(lbl):
			if is_instance_valid(lbl):
				lbl.queue_free()
			_floating_dmgs.remove_at(i)
		else:
			# Sobe desacelerando e some no ultimo terco da vida (~0.75 s no total).
			var frac := clampf(life / maxf(0.1, float(fd["max_life"])), 0.0, 1.0)
			lbl.modulate.a = clampf(frac / 0.45, 0.0, 1.0)
			_position_damage_label(fd)
		i -= 1


func _tick_match_simulation(delta: float) -> void:
	var min_alive := (bot_manager.get_alive_bot_count() + 1) if bot_manager != null else 2
	if alive_count <= maxi(2, min_alive):
		return
	_sim_kill_timer -= delta
	if _sim_kill_timer <= 0.0:
		_sim_kill_timer = _sim_rng.randf_range(5.0, 10.5)
		alive_count = maxi(maxi(2, min_alive), alive_count - 1)
		var killer := BOT_NAMES[_sim_rng.randi() % BOT_NAMES.size()]
		var victim := BOT_NAMES[_sim_rng.randi() % BOT_NAMES.size()]
		if victim == killer:
			victim = "Rival_%02d" % alive_count
		var poi := POIS[_sim_rng.randi() % POIS.size()]
		_push_kill_feed("%s eliminou %s • %s" % [killer, victim, str(poi["name"])], false)
		_refresh_ranked_hud()


func register_player_kill(dmg_bonus: int = 150) -> void:
	if _match_finished:
		return
	player_kills += 1
	player_damage += dmg_bonus
	alive_count = maxi(1, alive_count - 1)
	var victim := BOT_NAMES[_sim_rng.randi() % BOT_NAMES.size()]
	var poi_name := get_current_poi_name(player.global_position) if player else "ILHA VERDE"
	_push_kill_feed("★ VOCÊ eliminou %s (+%d dano) • %s" % [victim, dmg_bonus, poi_name], true)
	if SoundManager:
		SoundManager.play_sfx("kill_confirm")
	_refresh_ranked_hud()
	if alive_count <= 1:
		_finish_ranked_match(1, true)


func _push_kill_feed(msg: String, is_player: bool) -> void:
	_kill_feed_entries.push_front({"text": msg, "is_player": is_player})
	while _kill_feed_entries.size() > 4:
		_kill_feed_entries.pop_back()
	_rebuild_kill_feed()


func _rebuild_kill_feed() -> void:
	if kill_feed_box == null:
		return
	for ch in kill_feed_box.get_children():
		chat_free_child(kill_feed_box, ch)
	for entry in _kill_feed_entries:
		var p := PanelContainer.new()
		var is_pl := bool(entry.get("is_player", false))
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.06, 0.24, 0.26, 0.88) if is_pl else Color(0.05, 0.09, 0.15, 0.78)
		sb.border_color = Color("#46F4EA") if is_pl else Color(0.35, 0.48, 0.60, 0.55)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(6)
		sb.content_margin_left = 8
		sb.content_margin_right = 8
		sb.content_margin_top = 3
		sb.content_margin_bottom = 3
		p.add_theme_stylebox_override("panel", sb)
		var l := Label.new()
		l.text = str(entry.get("text", ""))
		l.add_theme_font_size_override("font_size", 11)
		l.add_theme_color_override("font_color", Color("#FDE047") if is_pl else Color("#E2E8F0"))
		p.add_child(l)
		kill_feed_box.add_child(p)


func chat_free_child(parent: Node, ch: Node) -> void:
	parent.remove_child(ch)
	ch.free()


func _refresh_ranked_hud() -> void:
	if alive_label:
		alive_label.text = "VIVOS: %d / %d" % [alive_count, TOTAL_PLAYERS]
	if kills_label:
		kills_label.text = "ABATES: %d" % player_kills
	if damage_label:
		damage_label.text = "DANO: %d" % player_damage
	if rank_pill_label and RankSystem and GameState:
		rank_pill_label.text = RankSystem.format_rank_badge(GameState.rank_points)


func _show_phase_alert(text: String, is_urgent: bool) -> void:
	if warmup_active:
		return
	if phase_alert_panel == null or phase_alert_label == null:
		return
	phase_alert_label.text = text
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.38, 0.08, 0.12, 0.90) if is_urgent else Color(0.05, 0.18, 0.28, 0.90)
	sb.border_color = Color("#FF5252") if is_urgent else Color("#46F4EA")
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	phase_alert_panel.add_theme_stylebox_override("panel", sb)
	phase_alert_panel.visible = true
	phase_alert_panel.modulate.a = 1.0
	if SoundManager:
		SoundManager.play_sfx("safezone_alert")
	if _alert_tween and _alert_tween.is_running():
		_alert_tween.kill()
	_alert_tween = create_tween()
	_alert_tween.tween_interval(3.8)
	_alert_tween.tween_property(phase_alert_panel, "modulate:a", 0.0, 0.6)
	_alert_tween.tween_callback(func() -> void: phase_alert_panel.visible = false)


func _update_safe_zone_deterministic(elapsed_sec: float) -> void:
	var cursor := 0.0
	var found := false
	for idx in range(SAFE_ZONE_PHASES.size()):
		var ph := SAFE_ZONE_PHASES[idx]
		var w := float(ph["wait"])
		var s := float(ph["shrink"])
		var r0 := float(ph["r_start"])
		var r1 := float(ph["r_end"])
		var dps := float(ph["dps"])
		var pnum := int(ph["phase"])
		var c0 := _phase_centers[idx] if idx < _phase_centers.size() else Vector2.ZERO
		var c1 := _phase_centers[idx + 1] if (idx + 1) < _phase_centers.size() else c0

		if elapsed_sec < cursor + w:
			zone_phase = pnum
			zone_is_shrinking = false
			zone_center = c0
			zone_radius = r0
			next_zone_center = c1
			next_zone_radius = r1
			zone_dps = dps
			var rem := int(ceil((cursor + w) - elapsed_sec))
			zone_state_text = "FASE %d/8 • ÁREA SEGURA EM %02d:%02d" % [pnum, rem / 60, rem % 60]
			var akey := "wait_%d" % pnum
			if _last_alert_key != akey:
				_last_alert_key = akey
				_show_phase_alert("NOVA ÁREA SEGURA DEFINIDA — FASE %d/8" % pnum, false)
			found = true
			break
		cursor += w
		if elapsed_sec < cursor + s:
			zone_phase = pnum
			zone_is_shrinking = true
			var t := clampf((elapsed_sec - cursor) / maxf(0.001, s), 0.0, 1.0)
			zone_center = c0.lerp(c1, t)
			zone_radius = lerpf(r0, r1, t)
			next_zone_center = c1
			next_zone_radius = r1
			zone_dps = dps
			var rem_s := int(ceil((cursor + s) - elapsed_sec))
			zone_state_text = "TEMPESTADE FECHANDO • -%.0f HP/s (%02d:%02d)" % [dps, rem_s / 60, rem_s % 60]
			var akey_s := "shrink_%d" % pnum
			if _last_alert_key != akey_s:
				_last_alert_key = akey_s
				_show_phase_alert("⚠ TEMPESTADE FECHANDO! FASE %d/8 • -%.0f HP/s" % [pnum, dps], true)
			found = true
			break
		cursor += s

	if not found:
		var last := SAFE_ZONE_PHASES[SAFE_ZONE_PHASES.size() - 1]
		zone_phase = int(last["phase"])
		zone_is_shrinking = false
		zone_center = _phase_centers[_phase_centers.size() - 1] if not _phase_centers.is_empty() else Vector2.ZERO
		zone_radius = float(last["r_end"])
		next_zone_center = zone_center
		next_zone_radius = zone_radius
		zone_dps = float(last["dps"])
		zone_state_text = "ZONA FINAL • %.0fm (-%.0f HP/s)" % [zone_radius, zone_dps]

	if zone_wall:
		zone_wall.global_position = Vector3(zone_center.x, 45.0, zone_center.y)
		zone_wall.scale = Vector3(zone_radius, 1.0, zone_radius)
	if zone_label:
		zone_label.text = zone_state_text
		zone_label.add_theme_color_override("font_color", Color("#FCA5A5") if zone_is_shrinking else Color("#E2E8F0"))


func get_current_poi_name(world_pos: Vector3) -> String:
	var p2 := Vector2(world_pos.x, world_pos.z)
	var best_name := "ILHA VERDE"
	var best_dist := 1e9
	for poi in POIS:
		var d := p2.distance_to(poi["pos"])
		if d <= float(poi["radius"]) and d < best_dist:
			best_dist = d
			best_name = str(poi["name"])
	return best_name


func _on_player_eliminated() -> void:
	if warmup_active:
		return
	is_eliminated = true
	if get_tree() and get_tree().current_scene == self:
		_finish_ranked_match(maxi(2, alive_count), false)
	elif defeat_overlay:
		defeat_overlay.visible = true


func _respawn_player() -> void:
	is_eliminated = false
	_match_finished = false
	if defeat_overlay:
		defeat_overlay.visible = false
	if player and player.has_method("reset_hp"):
		player.reset_hp()
	_spawn_player_at_poi("Spawn_LagoAzul_N")


func _finish_ranked_match(placement: int, force_mvp: bool) -> void:
	if _match_finished:
		return
	_match_finished = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	var elapsed := float(Time.get_ticks_msec() - match_start_msec) / 1000.0
	var result := {
		"placement": clampi(placement, 1, TOTAL_PLAYERS),
		"total_players": TOTAL_PLAYERS,
		"kills": player_kills,
		"damage": player_damage,
		"survival_sec": maxi(int(round(elapsed)), 60),
		"is_mvp": force_mvp or placement == 1,
		"map_name": "Ilha Verde",
		"mode": GameState.selected_mode if GameState else "MODO CLÁSSICO - RANQUEADA",
		"hero": GameState.equipped_hero if GameState else "Heroína",
	}
	var report: Dictionary = RankSystem.apply_ranked_match(result) if RankSystem else result
	if GameState:
		if GameState.has_method("record_match_summary"):
			report = GameState.record_match_summary(report)
		GameState.last_match_report = report
	if SoundManager:
		if bool(report.get("promoted", false)):
			SoundManager.play_sfx("rank_up")
		elif placement == 1:
			SoundManager.play_sfx("victory_fanfare")
	if get_tree() and get_tree().current_scene == self:
		if SceneTransition != null:
			SceneTransition.change_scene("res://scenes/ui/victory_screen.tscn", "CARREGANDO RESULTADOS...")
		else:
			get_tree().change_scene_to_file("res://scenes/ui/victory_screen.tscn")


func _open_victory() -> void:
	if player_kills == 0:
		player_kills = 6
		player_damage = 980
	_finish_ranked_match(1, true)


func _setup_multiplayer_match() -> void:
	var oc := get_node_or_null("/root/OnlineClient")
	if oc == null:
		return
	if not oc.remote_state_received.is_connected(_on_mp_remote_state):
		oc.remote_state_received.connect(_on_mp_remote_state)
	if not oc.remote_player_left.is_connected(_on_mp_remote_left):
		oc.remote_player_left.connect(_on_mp_remote_left)
	if not oc.remote_player_shot.is_connected(_on_mp_remote_shot):
		oc.remote_player_shot.connect(_on_mp_remote_shot)
	if not oc.pvp_damaged.is_connected(_on_mp_pvp_damaged):
		oc.pvp_damaged.connect(_on_mp_pvp_damaged)
	if not oc.pvp_eliminated.is_connected(_on_mp_pvp_eliminated):
		oc.pvp_eliminated.connect(_on_mp_pvp_eliminated)
	if not oc.pvp_match_won.is_connected(_on_mp_match_won):
		oc.pvp_match_won.connect(_on_mp_match_won)

	var mdata: Dictionary = oc.get("active_match")
	var my_id := str(oc.get("local_player_id"))
	var plist: Array = mdata.get("players", []) if typeof(mdata.get("players")) == TYPE_ARRAY else []
	if not bool(mdata.get("fill_bots", true)) and plist.size() > 0:
		alive_count = plist.size()
	for p_item in plist:
		if typeof(p_item) != TYPE_DICTIONARY:
			continue
		var pd := p_item as Dictionary
		var pid := str(pd.get("player_id", pd.get("playerId", "")))
		if pid != "" and pid != my_id and remote_player_manager != null:
			remote_player_manager.update_remote_state(pid, pd)
	_push_kill_feed("🌐 PARTIDA MULTIPLAYER • SALA %s (%d JOG.)" % [str(mdata.get("room_code", "")), maxi(1, plist.size())], true)


func _disconnect_multiplayer_signals() -> void:
	var oc := get_node_or_null("/root/OnlineClient")
	if oc == null:
		return
	if oc.remote_state_received.is_connected(_on_mp_remote_state):
		oc.remote_state_received.disconnect(_on_mp_remote_state)
	if oc.remote_player_left.is_connected(_on_mp_remote_left):
		oc.remote_player_left.disconnect(_on_mp_remote_left)
	if oc.remote_player_shot.is_connected(_on_mp_remote_shot):
		oc.remote_player_shot.disconnect(_on_mp_remote_shot)
	if oc.pvp_damaged.is_connected(_on_mp_pvp_damaged):
		oc.pvp_damaged.disconnect(_on_mp_pvp_damaged)
	if oc.pvp_eliminated.is_connected(_on_mp_pvp_eliminated):
		oc.pvp_eliminated.disconnect(_on_mp_pvp_eliminated)
	if oc.pvp_match_won.is_connected(_on_mp_match_won):
		oc.pvp_match_won.disconnect(_on_mp_match_won)


func _on_mp_remote_state(player_id: String, state: Dictionary) -> void:
	if _is_duo_match and player_id == _duo_teammate_id:
		_duo_teammate_state["hp"] = float(state.get("hp", _duo_teammate_state.get("hp", 100.0)))
		_duo_teammate_state["shield"] = float(state.get("shield", _duo_teammate_state.get("shield", 50.0)))
		if state.has("nickname"):
			_duo_teammate_state["nickname"] = str(state["nickname"])
	if remote_player_manager != null:
		remote_player_manager.update_remote_state(player_id, state)


func _on_mp_remote_left(player_id: String) -> void:
	if remote_player_manager != null:
		remote_player_manager.remove_remote_player(player_id)
	_push_kill_feed("🌐 Um jogador desconectou da sala.", false)


func _on_mp_remote_shot(_shooter_id: String, origin: Vector3, dir: Vector3, _weapon_id: String) -> void:
	spawn_bullet_tracer(origin, origin + dir.normalized() * 65.0, Color("#F97316"), 0.14)


func _on_mp_pvp_damaged(_attacker_id: String, damage: float, attacker_pos: Vector3, new_hp: float, new_shield: float) -> void:
	if warmup_active:
		return
	if player != null and player.has_method("apply_authoritative_pvp_damage"):
		player.call("apply_authoritative_pvp_damage", new_hp, new_shield, attacker_pos, int(round(damage)))


func _on_mp_pvp_eliminated(victim_id: String, victim_name: String, killer_name: String, weapon_name: String) -> void:
	if remote_player_manager != null:
		remote_player_manager.mark_eliminated(victim_id)
	var oc := get_node_or_null("/root/OnlineClient")
	var my_nick := str(oc.call("get_local_nickname")) if oc != null else ""
	var is_my_kill := killer_name == my_nick
	if is_my_kill:
		player_kills += 1
		if kill_streak_banner != null and kill_streak_banner.has_method("register_kill"):
			kill_streak_banner.call("register_kill", player_kills)
	alive_count = maxi(1, alive_count - 1)
	_push_kill_feed("★ %s eliminou %s [%s]" % [killer_name, victim_name, weapon_name], is_my_kill)
	_refresh_ranked_hud()


func _on_mp_match_won(winner_name: String) -> void:
	_push_kill_feed("🏆 VITÓRIA DE %s NA SALA MULTIPLAYER!" % winner_name.to_upper(), true)
	var oc := get_node_or_null("/root/OnlineClient")
	var my_nick := str(oc.call("get_local_nickname")) if oc != null else ""
	if winner_name == my_nick and not _match_finished:
		_finish_ranked_match(1, true)


func _return_to_lobby() -> void:
	if GameState != null:
		GameState.is_spectator = false
	_disconnect_multiplayer_signals()
	var oc_lv := get_node_or_null("/root/OnlineClient")
	if oc_lv != null and oc_lv.has_method("clear_active_match"):
		oc_lv.call("clear_active_match")
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if SceneTransition != null:
		SceneTransition.change_scene("res://scenes/lobby/lobby.tscn", "ENTRANDO NO LOBBY...")
	else:
		get_tree().change_scene_to_file("res://scenes/lobby/lobby.tscn")


func _build_warmup_banner() -> void:
	if hud_root == null or _warmup_banner != null:
		return
	_warmup_banner = PanelContainer.new()
	_warmup_banner.name = "WarmupCountdownBanner"
	_warmup_banner.anchor_left = 0.5
	_warmup_banner.anchor_right = 0.5
	_warmup_banner.anchor_top = 0.0
	_warmup_banner.anchor_bottom = 0.0
	_warmup_banner.offset_left = -245.0
	_warmup_banner.offset_right = 245.0
	_warmup_banner.offset_top = 56.0
	_warmup_banner.offset_bottom = 96.0
	_warmup_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_warmup_banner.visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.07, 0.12, 0.86)
	sb.border_color = Color(0.95, 0.84, 0.35, 0.72)
	sb.border_width_top = 2
	sb.border_width_bottom = 2
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	sb.shadow_size = 10
	_warmup_banner.add_theme_stylebox_override("panel", sb)
	hud_root.add_child(_warmup_banner)

	_warmup_label = Label.new()
	_warmup_label.name = "WarmupCountdownLabel"
	_warmup_label.text = "Iniciando em 15s • Prepare-se!"
	_warmup_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_warmup_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_warmup_label.add_theme_font_size_override("font_size", 18)
	_warmup_label.add_theme_color_override("font_color", Color("#F8FAFC"))
	_warmup_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	_warmup_label.add_theme_constant_override("outline_size", 3)
	_warmup_banner.add_child(_warmup_label)


func _enter_spectator_mode() -> void:
	_is_spectator_mode = true
	warmup_active = false
	match_start_msec = Time.get_ticks_msec()
	if drop_ship_system != null and drop_ship_system.has_method("pause_for_warmup"):
		drop_ship_system.pause_for_warmup()
	if player != null:
		player.visible = false
		if player.has_method("set_drop_control_locked"):
			player.call("set_drop_control_locked", true)
	if hud_root != null:
		hud_root.visible = false
	set_mobile_touch_enabled(false)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_spectator_cam = SpectatorCameraScript.new()
	add_child(_spectator_cam)
	if _spectator_cam.has_method("setup"):
		_spectator_cam.call("setup", Vector3(0.0, 56.0, 72.0), Vector3(0.0, 20.0, 0.0))
	if _spectator_cam.has_method("set_targets_provider"):
		_spectator_cam.call("set_targets_provider", Callable(self, "_collect_spectator_targets"))
	if _spectator_cam.has_signal("exit_requested"):
		_spectator_cam.connect("exit_requested", _return_to_lobby)


func _collect_spectator_targets() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if remote_player_manager != null:
		var rdict = remote_player_manager.get("_players")
		if rdict is Dictionary:
			for pid in (rdict as Dictionary).keys():
				var rec: Dictionary = rdict[pid]
				if bool(rec.get("alive", true)):
					var rn := rec.get("root") as Node3D
					if rn != null and is_instance_valid(rn):
						out.append({"name": str(rec.get("nickname", pid)), "node": rn})
	if bot_manager != null:
		var blist = bot_manager.get("bots")
		if blist is Array:
			for b in blist:
				if b is Dictionary and bool(b.get("alive", false)):
					var bn := b.get("node") as Node3D
					if bn != null and is_instance_valid(bn):
						out.append({"name": str(b.get("name", "Bot")), "node": bn})
	return out


func _start_warmup() -> void:
	_build_warmup_banner()
	warmup_active = true
	_warmup_qa_freeze = false
	warmup_remaining = WARMUP_DURATION_SEC
	var wx := -18.0
	var wz := 128.0
	var ground_y := loot_system.get_terrain_height(wx, wz) if loot_system != null else 20.3
	if player != null:
		player.global_position = Vector3(wx, ground_y + 0.55, wz)
		player.velocity = Vector3.ZERO
		if player.has_method("set_drop_control_locked"):
			player.call("set_drop_control_locked", false)
		if player.has_method("set_touch_move"):
			player.call("set_touch_move", Vector2.ZERO)
	if drop_ship_system != null and drop_ship_system.has_method("pause_for_warmup"):
		drop_ship_system.pause_for_warmup()
	if mobile_touch_hud != null:
		mobile_touch_hud.set_drop_phase(false, false, false, false)
		mobile_touch_hud.move_to_front()
	if _warmup_banner != null:
		_warmup_banner.visible = true
		_warmup_banner.move_to_front()
	if _warmup_label != null:
		_warmup_label.text = "Iniciando em %ds • Prepare-se!" % int(WARMUP_DURATION_SEC)
	if poi_label != null:
		poi_label.text = "⚡ PRÉ-PARTIDA • LAGO AZUL"


func _tick_warmup(delta: float) -> void:
	if not _warmup_qa_freeze:
		warmup_remaining = maxf(0.0, warmup_remaining - delta)
	if _warmup_label != null:
		var secs := maxi(1, ceili(warmup_remaining))
		_warmup_label.text = "Iniciando em %ds • Prepare-se!" % secs
	if _warmup_banner != null:
		_warmup_banner.visible = true
	if crosshair_overlay != null:
		crosshair_overlay.visible = true
	if player != null:
		if int(player.get("hp")) < 100:
			player.set("hp", 100)
		if int(player.get("shield")) < 50:
			player.set("shield", 50)
		if poi_label != null:
			poi_label.text = "⚡ PRÉ-PARTIDA • " + get_current_poi_name(player.global_position)
		if minimap_overlay != null:
			minimap_overlay.queue_redraw()
	if bot_manager != null:
		bot_manager.update_zone(zone_center, zone_radius, 0.0, false)
	if not _warmup_qa_freeze and warmup_remaining <= 0.0:
		_finish_warmup()


func _finish_warmup() -> void:
	warmup_active = false
	_warmup_qa_freeze = false
	if _warmup_banner != null:
		_warmup_banner.visible = false
	if player != null:
		player.set("hp", 100)
		player.set("shield", 50)
		if player.has_method("_emit_hud"):
			player._emit_hud()
	match_start_msec = Time.get_ticks_msec()
	var rseed := 0
	if _is_mp_match:
		var oc := get_node_or_null("/root/OnlineClient")
		if oc != null:
			var mdata: Dictionary = oc.get("active_match")
			rseed = int(mdata.get("match_seed", 424242))
	if drop_ship_system != null and drop_ship_system.has_method("launch_from_warmup"):
		if player != null and player.has_method("clear_all_weapons"):
			player.call("clear_all_weapons")
		drop_ship_system.launch_from_warmup(rseed)


func _skip_warmup_immediately() -> void:
	warmup_active = false
	_warmup_qa_freeze = false
	if _warmup_banner != null:
		_warmup_banner.visible = false


func configure_warmup_preview() -> void:
	## Cena de validação visual v9: Pré-Partida / Aquecimento no mapa com jogadores ao redor
	## e o banner escuro translúcido "Iniciando em 12s • Prepare-se!" no topo central (estilo Farlight 84).
	_start_warmup()
	_warmup_qa_freeze = true
	warmup_remaining = 12.0
	if phase_alert_panel != null:
		phase_alert_panel.visible = false
	if _warmup_label != null:
		_warmup_label.text = "Iniciando em 12s • Prepare-se!"
	var wx := -18.0
	var wz := 128.0
	var gy := loot_system.get_terrain_height(wx, wz) if loot_system != null else 20.3
	if player != null:
		player.global_position = Vector3(wx, gy + 0.15, wz)
		player.velocity = Vector3.ZERO
		if player.get("is_weapon_holstered") and player.has_method("switch_weapon"):
			player.call("switch_weapon", 0)
		player.set("_combat_stance_timer", 5.0)
		if player.has_method("_play_anim"):
			player.call("_play_anim", "Rifle_Idle", true)
		var vroot := player.get_node_or_null("VisualRoot") as Node3D
		var cpiv := player.get_node_or_null("CameraPivot") as Node3D
		var sarm := player.get_node_or_null("CameraPivot/SpringArm3D") as SpringArm3D
		if vroot != null:
			vroot.rotation.y = PI # Personagem de costas olhando para frente (-Z), estilo TPS Farlight 84
		if cpiv != null:
			cpiv.rotation = Vector3(deg_to_rad(-10.0), 0.0, 0.0)
		if sarm != null:
			sarm.spring_length = 4.4
	# Posiciona 5 personagens de aquecimento visíveis à frente do jogador (-Z) no campo aberto
	var offsets: Array[Vector2] = [
		Vector2(-4.5, -7.5),
		Vector2(3.8, -9.0),
		Vector2(-0.8, -12.0),
		Vector2(6.5, -6.5),
		Vector2(-7.5, -10.5),
	]
	if bot_manager != null and bot_manager.get("bots") is Array:
		var bots_arr: Array = bot_manager.get("bots")
		for i in range(mini(offsets.size(), bots_arr.size())):
			var b: Dictionary = bots_arr[i]
			var root: Node3D = b.get("root") as Node3D
			if root != null and is_instance_valid(root):
				var bx: float = wx + offsets[i].x
				var bz: float = wz + offsets[i].y
				var by := loot_system.get_terrain_height(bx, bz) if loot_system != null else gy
				root.global_position = Vector3(bx, by + 0.05, bz)
				root.look_at(Vector3(wx, by + 0.05, wz), Vector3.UP)
	set_mobile_touch_enabled(true)
	if _warmup_banner != null:
		_warmup_banner.visible = true
		_warmup_banner.move_to_front()


func configure_qa_preview() -> void:
	_skip_warmup_immediately()
	elapsed_override_sec = 165.0
	alive_count = 19
	player_kills = 4
	player_damage = 740
	if drop_ship_system != null:
		drop_ship_system.skip_drop_to_ground()
	_spawn_player_at_poi("Spawn_PortoVelho_S")
	_update_safe_zone_deterministic(elapsed_override_sec)
	_show_phase_alert("NOVA ÁREA SEGURA DEFINIDA — FASE 2/8", false)
	_kill_feed_entries = [
		{"text": "★ VOCÊ eliminou Kael_BR (+185 dano) • PORTO VELHO", "is_player": true},
		{"text": "LumaX eliminou Vex77 • LAGO AZUL", "is_player": false},
		{"text": "RafaJet eliminou Nyx_SA • GALPÃO VELHO", "is_player": false},
		{"text": "Mila_Pro eliminou Draco_05 • AVIÃO CAÍDO", "is_player": false},
	]
	_rebuild_kill_feed()
	_refresh_ranked_hud()
	if minimap_overlay:
		minimap_overlay.queue_redraw()


func configure_combat_loot_preview() -> void:
	_skip_warmup_immediately()
	## Cena de validação visual: Jade pousada no Lago Azul cercada por loot Raro/Épico/Lendário + Caixa.
	elapsed_override_sec = 95.0
	alive_count = 27
	player_kills = 2
	player_damage = 380
	if drop_ship_system != null:
		drop_ship_system.skip_drop_to_ground()
	_spawn_player_at_poi("Spawn_LagoAzul_N")
	if phase_alert_panel:
		phase_alert_panel.visible = false
	if player:
		var open_x := player.global_position.x
		var open_z := player.global_position.z - 5.5
		var open_y := loot_system.get_terrain_height(open_x, open_z) if loot_system != null else player.global_position.y
		player.global_position = Vector3(open_x, open_y + 0.15, open_z)
		player.hp = 92
		player.shield = 75.0
		var loot_slots: Array[Dictionary] = [
			WeaponCatalog.create_weapon_instance("ar_neo", "raro"),
			WeaponCatalog.create_weapon_instance("shotgun_titan", "epico"),
		]
		player.weapon_slots = loot_slots
		player.active_slot = 0
		player.consumable_slot = WeaponCatalog.create_consumable_instance("medkit", 2)
		player._emit_hud()
		player._emit_loadout()
		var base_p := player.global_position
		var cp := player.get_node_or_null("CameraPivot") as Node3D
		var sa := player.get_node_or_null("CameraPivot/SpringArm3D") as SpringArm3D
		var vr := player.get_node_or_null("VisualRoot") as Node3D
		if cp:
			cp.rotation = Vector3(0.0, 0.0, 0.0)
		if sa:
			sa.rotation.x = -0.22
		if vr:
			vr.rotation.y = PI
		if loot_system != null:
			# Itens brilhantes bem enquadrados no gramado aberto na frente da Jade (-Z)
			loot_system.spawn_custom_pickup(base_p + Vector3(0.0, 0.0, -2.3), "weapon", "sniper_nova", "lendario")
			loot_system.spawn_custom_pickup(base_p + Vector3(-2.8, 0.0, -4.4), "weapon", "smg_viper", "epico")
			loot_system.spawn_custom_pickup(base_p + Vector3(2.9, 0.0, -4.2), "crate", "ar_neo", "lendario")
			loot_system.spawn_custom_pickup(base_p + Vector3(-1.4, 0.0, -6.4), "consumable", "shield_vest", "raro")
			loot_system.spawn_custom_pickup(base_p + Vector3(1.6, 0.0, -6.6), "consumable", "medkit", "raro")
			_update_pickup_prompt(base_p)
	_update_safe_zone_deterministic(elapsed_override_sec)
	if phase_alert_panel:
		phase_alert_panel.visible = false
	_kill_feed_entries = [
		{"text": "★ VOCÊ eliminou Vex77 [AR-24 Neo] • LAGO AZUL", "is_player": true},
		{"text": "LumaX eliminou Draco_05 [Titan-12] • PORTO VELHO", "is_player": false},
	]
	_rebuild_kill_feed()
	_refresh_ranked_hud()
	if crosshair_overlay:
		crosshair_overlay.visible = true
	if minimap_overlay:
		minimap_overlay.queue_redraw()


func configure_combat_firefight_preview() -> void:
	_skip_warmup_immediately()
	## Cena de validação visual: Jade em tiroteio contra Bot Inimigo com tracer brilhante, hitmarker e número de dano.
	elapsed_override_sec = 180.0
	alive_count = 14
	player_kills = 5
	player_damage = 890
	if drop_ship_system != null:
		drop_ship_system.skip_drop_to_ground()
	_spawn_player_at_poi("Spawn_LagoAzul_N")
	if player:
		var open_x2 := player.global_position.x
		var open_z2 := player.global_position.z - 5.5
		var open_y2 := loot_system.get_terrain_height(open_x2, open_z2) if loot_system != null else player.global_position.y
		player.global_position = Vector3(open_x2, open_y2 + 0.15, open_z2)
		player.hp = 86
		player.shield = 62.0
		var fight_slots: Array[Dictionary] = [
			WeaponCatalog.create_weapon_instance("ar_neo", "epico"),
			WeaponCatalog.create_weapon_instance("sniper_nova", "lendario"),
		]
		player.weapon_slots = fight_slots
		player.weapon_slots[0]["ammo"] = 23
		player.active_slot = 0
		player.consumable_slot = WeaponCatalog.create_consumable_instance("shield_vest", 1)
		player._emit_hud()
		player._emit_loadout()
		var base_p := player.global_position
		var cp := player.get_node_or_null("CameraPivot") as Node3D
		var sa := player.get_node_or_null("CameraPivot/SpringArm3D") as SpringArm3D
		var vr := player.get_node_or_null("VisualRoot") as Node3D
		if cp:
			cp.rotation = Vector3(0.0, 0.0, 0.0)
		if sa:
			sa.rotation.x = -0.10
		if vr:
			vr.rotation.y = PI
		if bot_manager != null:
			var bot_pos := base_p + Vector3(0.3, 0.0, -11.5)
			var target_bot := bot_manager.spawn_bot_at(bot_pos, "Kael_BR", base_p)
			bot_manager.apply_damage(int(target_bot["id"]), 68.0, true, true, "AR-24 Neo", "VOCÊ")
			var bnode := target_bot.get("node") as Node3D
			var bhit := (bnode.global_position + Vector3(0.0, 1.55, 0.0)) if is_instance_valid(bnode) else (bot_pos + Vector3(0.0, 1.55, 0.0))
			var muzzle := base_p + Vector3(0.36, 1.38, -0.75)
			spawn_bullet_tracer(muzzle, bhit, Color("#38BDF8"), 5.0)
			# Também um segundo bot ao fundo trocando tiros
			var bot2_pos := base_p + Vector3(-5.2, 0.0, -16.0)
			var bot2 := bot_manager.spawn_bot_at(bot2_pos, "Nyx_SA", base_p)
			bot_manager.apply_damage(int(bot2["id"]), 35.0, false, true, "AR-24 Neo", "VOCÊ")
			var b2node := bot2.get("node") as Node3D
			if is_instance_valid(b2node):
				spawn_bullet_tracer(b2node.global_position + Vector3(0.0, 1.35, 0.0), base_p + Vector3(-1.4, 1.45, -1.0), Color("#FB7185"), 5.0)
			spawn_floating_damage(bhit + Vector3(-0.35, 0.55, 0.0), 68, true, 5.0)
			spawn_floating_damage(bhit + Vector3(1.05, -0.25, 0.0), 34, false, 5.0)
			spawn_floating_damage(bhit + Vector3(-1.25, -0.55, 0.0), 21, false, 5.0, true)
		if crosshair_overlay:
			crosshair_overlay.visible = true
			crosshair_overlay.call("trigger_fire_kick")
			crosshair_overlay.call("trigger_hitmarker", true, 5.0)
	_update_safe_zone_deterministic(elapsed_override_sec)
	if phase_alert_panel:
		phase_alert_panel.visible = false
	_kill_feed_entries = [
		{"text": "★ VOCÊ eliminou Trovão99 [AR-24 Neo] • LAGO AZUL", "is_player": true},
		{"text": "★ VOCÊ eliminou RafaJet [Nova-X] • LAGO AZUL", "is_player": true},
		{"text": "Mila_Pro eliminou SoraBR [Titan-12] • VILA ABANDONADA", "is_player": false},
	]
	_rebuild_kill_feed()
	_refresh_ranked_hud()
	if minimap_overlay:
		minimap_overlay.queue_redraw()


func _build_hud() -> void:
	# Red edge storm vignette
	storm_vignette = Control.new()
	storm_vignette.name = "StormVignette"
	storm_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	storm_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	storm_vignette.visible = false
	hud_root.add_child(storm_vignette)
	var v_panel := Panel.new()
	v_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	v_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v_sb := StyleBoxFlat.new()
	v_sb.bg_color = Color(0.85, 0.08, 0.14, 0.12)
	v_sb.border_color = Color(1.0, 0.22, 0.28, 0.85)
	v_sb.set_border_width_all(10)
	v_panel.add_theme_stylebox_override("panel", v_sb)
	storm_vignette.add_child(v_panel)

	# Floating 3D->2D Damage Numbers Layer
	damage_numbers_layer = Control.new()
	damage_numbers_layer.name = "DamageNumbersLayer"
	damage_numbers_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	damage_numbers_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(damage_numbers_layer)

	# Dynamic Center Crosshair + Hitmarker
	crosshair_overlay = CrosshairOverlay.new()
	crosshair_overlay.name = "CrosshairOverlay"
	crosshair_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	crosshair_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(crosshair_overlay)

	# Top-Left (v5 Clean Official HUD): Compact Pause Gear + Translucent SafeZone Pill + Discrete FPS (ZERO overlap with Compass!)
	var pause_btn := Button.new()
	pause_btn.name = "PauseMenuButton"
	pause_btn.text = ""
	if ResourceLoader.exists("res://assets/ui/hud_icons/icon_pause.png"):
		pause_btn.icon = load("res://assets/ui/hud_icons/icon_pause.png") as Texture2D
		pause_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pause_btn.expand_icon = true
	pause_btn.anchor_left = 0.014
	pause_btn.anchor_top = 0.018
	pause_btn.anchor_right = 0.048
	pause_btn.anchor_bottom = 0.072
	pause_btn.add_theme_font_size_override("font_size", 16)
	var sb_pause := StyleBoxFlat.new()
	sb_pause.bg_color = Color(0.04, 0.08, 0.14, 0.78)
	sb_pause.border_color = Color(0.22, 0.74, 0.97, 0.55)
	sb_pause.set_border_width_all(1)
	sb_pause.set_corner_radius_all(10)
	pause_btn.add_theme_stylebox_override("normal", sb_pause)
	pause_btn.add_theme_stylebox_override("hover", sb_pause)
	pause_btn.add_theme_color_override("font_color", Color("#E0F2FE"))
	pause_btn.pressed.connect(_toggle_pause_menu)
	hud_root.add_child(pause_btn)

	var top_bar := PanelContainer.new()
	top_bar.name = "SafeZoneHUD"
	top_bar.anchor_left = 0.054
	top_bar.anchor_top = 0.018
	top_bar.anchor_right = 0.278
	top_bar.anchor_bottom = 0.072
	var sb_top := StyleBoxFlat.new()
	sb_top.bg_color = Color(0.04, 0.08, 0.14, 0.76)
	sb_top.border_color = Color(0.22, 0.74, 0.97, 0.45)
	sb_top.set_border_width_all(1)
	sb_top.set_corner_radius_all(10)
	sb_top.content_margin_left = 10
	sb_top.content_margin_right = 10
	sb_top.content_margin_top = 4
	sb_top.content_margin_bottom = 4
	top_bar.add_theme_stylebox_override("panel", sb_top)
	hud_root.add_child(top_bar)

	var sz_row := HBoxContainer.new()
	sz_row.add_theme_constant_override("separation", 8)
	top_bar.add_child(sz_row)

	var zone_dot := ColorRect.new()
	zone_dot.custom_minimum_size = Vector2(8, 8)
	zone_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	zone_dot.color = Color("#38BDF8")
	sz_row.add_child(zone_dot)

	zone_label = Label.new()
	zone_label.name = "ZoneStateLabel"
	zone_label.text = "FASE 1/8 • 01:00"
	zone_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	zone_label.clip_text = true
	zone_label.add_theme_font_size_override("font_size", 11)
	zone_label.add_theme_color_override("font_color", Color("#F8FAFC"))
	sz_row.add_child(zone_label)

	# Compact safe-zone distance + FPS pills directly below (clean, zero clutter)
	var dist_pill := PanelContainer.new()
	dist_pill.name = "ZoneDistPill"
	dist_pill.anchor_left = 0.014
	dist_pill.anchor_top = 0.080
	dist_pill.anchor_right = 0.210
	dist_pill.anchor_bottom = 0.114
	dist_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb_dp := StyleBoxFlat.new()
	sb_dp.bg_color = Color(0.04, 0.08, 0.14, 0.64)
	sb_dp.set_corner_radius_all(6)
	sb_dp.content_margin_left = 8
	sb_dp.content_margin_right = 8
	sb_dp.content_margin_top = 2
	sb_dp.content_margin_bottom = 2
	dist_pill.add_theme_stylebox_override("panel", sb_dp)
	hud_root.add_child(dist_pill)

	zone_dist_label = Label.new()
	zone_dist_label.name = "ZoneDistLabel"
	zone_dist_label.text = "✓ ÁREA SEGURA"
	zone_dist_label.clip_text = true
	zone_dist_label.add_theme_font_size_override("font_size", 10)
	zone_dist_label.add_theme_color_override("font_color", Color("#4ADE80"))
	dist_pill.add_child(zone_dist_label)

	var fps_pill := PanelContainer.new()
	fps_pill.name = "ArenaFPSBadge"
	fps_pill.anchor_left = 0.216
	fps_pill.anchor_top = 0.080
	fps_pill.anchor_right = 0.278
	fps_pill.anchor_bottom = 0.114
	fps_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb_fps := StyleBoxFlat.new()
	sb_fps.bg_color = Color(0.04, 0.08, 0.14, 0.64)
	sb_fps.border_color = Color(0.29, 0.87, 0.50, 0.40)
	sb_fps.set_border_width_all(1)
	sb_fps.set_corner_radius_all(6)
	sb_fps.content_margin_left = 6
	sb_fps.content_margin_right = 6
	sb_fps.content_margin_top = 2
	sb_fps.content_margin_bottom = 2
	fps_pill.add_theme_stylebox_override("panel", sb_fps)
	hud_root.add_child(fps_pill)

	fps_badge_label = Label.new()
	fps_badge_label.name = "ArenaFPSLabel"
	fps_badge_label.text = "60 FPS"

	fps_badge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fps_badge_label.add_theme_font_size_override("font_size", 10)
	fps_badge_label.add_theme_color_override("font_color", Color("#4ADE80"))
	fps_pill.add_child(fps_badge_label)

	# Top-Center: Bússola Tática (N / NE / L / SE / S / SO / O / NO)
	tactical_compass = TacticalCompassScript.new()
	tactical_compass.name = "TacticalCompass"
	tactical_compass.anchor_left = 0.30
	tactical_compass.anchor_top = 0.012
	tactical_compass.anchor_right = 0.70
	tactical_compass.anchor_bottom = 0.068
	tactical_compass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(tactical_compass)

	# Top-Right: Vivos / Abates / Dano pill compacto
	var stats_pill := PanelContainer.new()
	stats_pill.name = "RankedStatsBar"
	stats_pill.anchor_left = 0.735
	stats_pill.anchor_top = 0.016
	stats_pill.anchor_right = 0.985
	stats_pill.anchor_bottom = 0.072
	stats_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb_st := StyleBoxFlat.new()
	sb_st.bg_color = Color(0.04, 0.08, 0.14, 0.78)
	sb_st.border_color = Color(0.22, 0.74, 0.97, 0.45)
	sb_st.set_border_width_all(1)
	sb_st.set_corner_radius_all(10)
	sb_st.content_margin_left = 10
	sb_st.content_margin_right = 10
	sb_st.content_margin_top = 4
	sb_st.content_margin_bottom = 4
	stats_pill.add_theme_stylebox_override("panel", sb_st)
	hud_root.add_child(stats_pill)

	var st_row := HBoxContainer.new()
	st_row.add_theme_constant_override("separation", 10)
	stats_pill.add_child(st_row)

	alive_label = Label.new()
	alive_label.name = "AliveLabel"
	alive_label.text = "VIVOS: 40"
	alive_label.add_theme_font_size_override("font_size", 12)
	alive_label.add_theme_color_override("font_color", Color("#F8FAFC"))
	st_row.add_child(alive_label)

	kills_label = Label.new()
	kills_label.name = "KillsLabel"
	kills_label.text = "ABATES: 0"
	kills_label.add_theme_font_size_override("font_size", 12)
	kills_label.add_theme_color_override("font_color", Color("#FACC15"))
	st_row.add_child(kills_label)

	damage_label = Label.new()
	damage_label.name = "DamageLabel"
	damage_label.text = "DANO: 0"
	damage_label.add_theme_font_size_override("font_size", 12)
	damage_label.add_theme_color_override("font_color", Color("#38BDF8"))
	st_row.add_child(damage_label)

	# Top-Right: Minimap clicável (abre Mapa Tático)
	var map_panel := PanelContainer.new()
	map_panel.name = "MinimapPanel"
	map_panel.anchor_left = 0.785
	map_panel.anchor_top = 0.082
	map_panel.anchor_right = 0.985
	map_panel.anchor_bottom = 0.375
	var sb_map := StyleBoxFlat.new()
	sb_map.bg_color = Color(0.04, 0.09, 0.15, 0.88)
	sb_map.border_color = Color("#38BDF8")
	sb_map.set_border_width_all(2)
	sb_map.set_corner_radius_all(10)
	sb_map.content_margin_left = 5
	sb_map.content_margin_right = 5
	sb_map.content_margin_top = 5
	sb_map.content_margin_bottom = 5
	map_panel.add_theme_stylebox_override("panel", sb_map)
	hud_root.add_child(map_panel)

	var map_v := VBoxContainer.new()
	map_v.add_theme_constant_override("separation", 3)
	map_panel.add_child(map_v)

	var map_holder := Control.new()
	map_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_holder.gui_input.connect(func(ev: InputEvent) -> void:
		if (ev is InputEventMouseButton and ev.pressed) or (ev is InputEventScreenTouch and ev.pressed):
			if tactical_map_overlay != null and tactical_map_overlay.has_method("toggle_open"):
				tactical_map_overlay.call("toggle_open")
	)
	map_v.add_child(map_holder)

	var map_tex := TextureRect.new()
	map_tex.name = "MinimapTexture"
	map_tex.set_anchors_preset(Control.PRESET_FULL_RECT)
	map_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	map_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var loaded_tex := load("res://assets/ui/minimap_ilha_verde.png") as Texture2D
	if loaded_tex:
		map_tex.texture = loaded_tex
	map_holder.add_child(map_tex)

	minimap_overlay = MinimapOverlay.new()
	minimap_overlay.name = "MinimapOverlay"
	minimap_overlay.arena_ref = self
	minimap_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	minimap_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_holder.add_child(minimap_overlay)

	var poi_row := HBoxContainer.new()
	poi_row.add_theme_constant_override("separation", 6)
	map_v.add_child(poi_row)

	poi_label = Label.new()
	poi_label.name = "POILabel"
	poi_label.text = "📍 LAGO AZUL"
	poi_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	poi_label.add_theme_font_size_override("font_size", 10)
	poi_label.add_theme_color_override("font_color", Color("#FDE047"))
	poi_row.add_child(poi_label)

	var safe_leg := Label.new()
	safe_leg.name = "LegendSafe"
	safe_leg.text = "○ Safe"
	safe_leg.add_theme_font_size_override("font_size", 9)
	safe_leg.add_theme_color_override("font_color", Color("#FFFFFF"))
	poi_row.add_child(safe_leg)

	var storm_leg := Label.new()
	storm_leg.name = "LegendStorm"
	storm_leg.text = "● Temp."
	storm_leg.add_theme_font_size_override("font_size", 9)
	storm_leg.add_theme_color_override("font_color", Color("#38BDF8"))
	poi_row.add_child(storm_leg)

	# Kill Feed (abaixo do minimapa)
	kill_feed_box = VBoxContainer.new()
	kill_feed_box.name = "KillFeedBox"
	kill_feed_box.anchor_left = 0.66
	kill_feed_box.anchor_top = 0.39
	kill_feed_box.anchor_right = 0.985
	kill_feed_box.anchor_bottom = 0.58
	kill_feed_box.add_theme_constant_override("separation", 4)
	kill_feed_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(kill_feed_box)

	# Aviso de Tempestade + Alerta de Fase
	storm_warning_label = Label.new()
	storm_warning_label.name = "StormWarningLabel"
	storm_warning_label.anchor_left = 0.28
	storm_warning_label.anchor_top = 0.085
	storm_warning_label.anchor_right = 0.72
	storm_warning_label.anchor_bottom = 0.135
	storm_warning_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	storm_warning_label.visible = false
	storm_warning_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	storm_warning_label.add_theme_font_size_override("font_size", 14)
	storm_warning_label.add_theme_color_override("font_color", Color("#F87171"))
	hud_root.add_child(storm_warning_label)

	phase_alert_panel = PanelContainer.new()
	phase_alert_panel.name = "PhaseAlertPanel"
	phase_alert_panel.anchor_left = 0.30
	phase_alert_panel.anchor_top = 0.145
	phase_alert_panel.anchor_right = 0.70
	phase_alert_panel.anchor_bottom = 0.205
	phase_alert_panel.visible = false
	phase_alert_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb_pa := StyleBoxFlat.new()
	sb_pa.bg_color = Color(0.04, 0.10, 0.18, 0.88)
	sb_pa.border_color = Color("#38BDF8")
	sb_pa.set_border_width_all(2)
	sb_pa.set_corner_radius_all(10)
	phase_alert_panel.add_theme_stylebox_override("panel", sb_pa)
	hud_root.add_child(phase_alert_panel)

	phase_alert_label = Label.new()
	phase_alert_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	phase_alert_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	phase_alert_label.add_theme_font_size_override("font_size", 14)
	phase_alert_label.add_theme_color_override("font_color", Color("#F8FAFC"))
	phase_alert_panel.add_child(phase_alert_label)

	# Auto-Loot Toast
	_auto_loot_toast = Label.new()
	_auto_loot_toast.name = "AutoLootToast"
	_auto_loot_toast.anchor_left = 0.30
	_auto_loot_toast.anchor_top = 0.56
	_auto_loot_toast.anchor_right = 0.70
	_auto_loot_toast.anchor_bottom = 0.605
	_auto_loot_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_auto_loot_toast.visible = false
	_auto_loot_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_auto_loot_toast.add_theme_font_size_override("font_size", 13)
	_auto_loot_toast.add_theme_color_override("font_color", Color("#4ADE80"))
	hud_root.add_child(_auto_loot_toast)

	# Prompt de Loot [F]
	pickup_prompt_panel = PanelContainer.new()
	pickup_prompt_panel.name = "PickupPromptPanel"
	pickup_prompt_panel.anchor_left = 0.33
	pickup_prompt_panel.anchor_top = 0.61
	pickup_prompt_panel.anchor_right = 0.67
	pickup_prompt_panel.anchor_bottom = 0.67
	pickup_prompt_panel.visible = false
	pickup_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb_pk := StyleBoxFlat.new()
	sb_pk.bg_color = Color(0.05, 0.09, 0.16, 0.90)
	sb_pk.border_color = Color("#FBBF24")
	sb_pk.set_border_width_all(2)
	sb_pk.set_corner_radius_all(10)
	pickup_prompt_panel.add_theme_stylebox_override("panel", sb_pk)
	hud_root.add_child(pickup_prompt_panel)

	pickup_prompt_label = Label.new()
	pickup_prompt_label.name = "PickupPromptLabel"
	pickup_prompt_label.text = "[F] Pegar Loot"
	pickup_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pickup_prompt_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pickup_prompt_label.add_theme_font_size_override("font_size", 13)
	pickup_prompt_label.add_theme_color_override("font_color", Color("#FDE047"))
	pickup_prompt_panel.add_child(pickup_prompt_label)

	# Botão circular de Mochila rápida
	backpack_hud_btn = Button.new()
	backpack_hud_btn.name = "BackpackHudButton"
	backpack_hud_btn.text = ""
	if ResourceLoader.exists("res://assets/ui/hud_icons/icon_backpack.png"):
		backpack_hud_btn.icon = load("res://assets/ui/hud_icons/icon_backpack.png") as Texture2D
		backpack_hud_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		backpack_hud_btn.expand_icon = true
	backpack_hud_btn.anchor_left = 0.018
	backpack_hud_btn.anchor_top = 0.48
	backpack_hud_btn.anchor_right = 0.062
	backpack_hud_btn.anchor_bottom = 0.56
	backpack_hud_btn.add_theme_font_size_override("font_size", 20)
	var sb_bp := StyleBoxFlat.new()
	sb_bp.bg_color = Color(0.05, 0.10, 0.18, 0.85)
	sb_bp.border_color = Color("#38BDF8")
	sb_bp.set_border_width_all(2)
	sb_bp.set_corner_radius_all(26)
	backpack_hud_btn.add_theme_stylebox_override("normal", sb_bp)
	backpack_hud_btn.pressed.connect(func() -> void:
		if quick_backpack != null and quick_backpack.has_method("toggle_open"):
			quick_backpack.call("toggle_open")
	)
	hud_root.add_child(backpack_hud_btn)

	# Barras finas de Escudo e Vida (VitalsPanel)
	vitals_panel = PanelContainer.new()
	vitals_panel.name = "VitalsPanel"
	vitals_panel.anchor_left = 0.33
	vitals_panel.anchor_top = 0.865
	vitals_panel.anchor_right = 0.67
	vitals_panel.anchor_bottom = 0.975
	vitals_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb_vit := StyleBoxFlat.new()
	sb_vit.bg_color = Color(0.04, 0.08, 0.14, 0.78)
	sb_vit.border_color = Color(0.22, 0.74, 0.97, 0.45)
	sb_vit.set_border_width_all(1)
	sb_vit.set_corner_radius_all(10)
	sb_vit.content_margin_left = 10
	sb_vit.content_margin_right = 10
	sb_vit.content_margin_top = 6
	sb_vit.content_margin_bottom = 6
	vitals_panel.add_theme_stylebox_override("panel", sb_vit)
	hud_root.add_child(vitals_panel)

	var vit_v := VBoxContainer.new()
	vit_v.add_theme_constant_override("separation", 4)
	vitals_panel.add_child(vit_v)

	shield_label = Label.new()
	shield_label.text = "ESCUDO • 50 / 100"
	shield_label.add_theme_font_size_override("font_size", 10)
	shield_label.add_theme_color_override("font_color", Color("#38BDF8"))
	vit_v.add_child(shield_label)

	shield_bar = ProgressBar.new()
	shield_bar.name = "ShieldBar"
	shield_bar.custom_minimum_size = Vector2(0, 8)
	shield_bar.show_percentage = false
	shield_bar.max_value = 100
	shield_bar.value = 50
	var sb_sh_fill := StyleBoxFlat.new()
	sb_sh_fill.bg_color = Color("#38BDF8")
	sb_sh_fill.set_corner_radius_all(4)
	shield_bar.add_theme_stylebox_override("fill", sb_sh_fill)
	vit_v.add_child(shield_bar)

	hp_label = Label.new()
	hp_label.text = "%s • HP 100 / 100" % _hud_player_tag()
	hp_label.add_theme_font_size_override("font_size", 11)
	hp_label.add_theme_color_override("font_color", Color("#F8FAFC"))
	vit_v.add_child(hp_label)

	hp_bar = ProgressBar.new()
	hp_bar.name = "HPBar"
	hp_bar.custom_minimum_size = Vector2(0, 10)
	hp_bar.show_percentage = false
	hp_bar.max_value = 100
	hp_bar.value = 100
	var sb_hp_fill := StyleBoxFlat.new()
	sb_hp_fill.bg_color = Color("#34D399")
	sb_hp_fill.set_corner_radius_all(4)
	hp_bar.add_theme_stylebox_override("fill", sb_hp_fill)
	vit_v.add_child(hp_bar)

	# Slots de Armas clicáveis (tocar equipa; tocar novamente guarda / mãos vazias!) + Consumível
	bottom_right_combat_stack = VBoxContainer.new()
	bottom_right_combat_stack.name = "BottomRightCombatStack"
	bottom_right_combat_stack.anchor_left = 0.305
	bottom_right_combat_stack.anchor_top = 0.745
	bottom_right_combat_stack.anchor_right = 0.695
	bottom_right_combat_stack.anchor_bottom = 0.855
	bottom_right_combat_stack.add_theme_constant_override("separation", 6)
	hud_root.add_child(bottom_right_combat_stack)

	var slots_row := HBoxContainer.new()
	slots_row.add_theme_constant_override("separation", 8)
	slots_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bottom_right_combat_stack.add_child(slots_row)

	weapon_slot_panels.clear()
	weapon_slot_names.clear()
	weapon_slot_ammos.clear()
	weapon_slot_bars.clear()
	for i in range(2):
		var wp := PanelContainer.new()
		wp.name = "WeaponSlot_%d" % (i + 1)
		wp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var sb_w := StyleBoxFlat.new()
		sb_w.bg_color = Color(0.05, 0.09, 0.16, 0.84)
		sb_w.border_color = Color("#38BDF8")
		sb_w.set_border_width_all(2)
		sb_w.set_corner_radius_all(10)
		sb_w.content_margin_left = 8
		sb_w.content_margin_right = 8
		sb_w.content_margin_top = 4
		sb_w.content_margin_bottom = 4
		wp.add_theme_stylebox_override("panel", sb_w)
		var slot_idx := i
		wp.gui_input.connect(func(ev: InputEvent) -> void:
			if (ev is InputEventMouseButton and ev.pressed) or (ev is InputEventScreenTouch and ev.pressed):
				if player != null and player.has_method("switch_weapon"):
					player.call("switch_weapon", slot_idx)
		)
		slots_row.add_child(wp)

		var wv := VBoxContainer.new()
		wv.add_theme_constant_override("separation", 2)
		wp.add_child(wv)

		var rbar := ColorRect.new()
		rbar.custom_minimum_size = Vector2(0, 3)
		rbar.color = Color("#38BDF8")
		wv.add_child(rbar)
		weapon_slot_bars.append(rbar)

		var wn := Label.new()
		wn.text = "[%d] Vazio" % (i + 1)
		wn.clip_text = true
		wn.add_theme_font_size_override("font_size", 11)
		wn.add_theme_color_override("font_color", Color("#F8FAFC"))
		wv.add_child(wn)

		var wa := Label.new()
		wa.text = "-- / --"
		wa.add_theme_font_size_override("font_size", 12)
		wa.add_theme_color_override("font_color", Color("#CBD5E1"))
		wv.add_child(wa)

		weapon_slot_panels.append(wp)
		weapon_slot_names.append(wn)
		weapon_slot_ammos.append(wa)

	consumable_panel = PanelContainer.new()
	consumable_panel.name = "ConsumableSlot"
	consumable_panel.custom_minimum_size = Vector2(96, 0)
	var sb_c := StyleBoxFlat.new()
	sb_c.bg_color = Color(0.05, 0.09, 0.16, 0.84)
	sb_c.border_color = Color("#10B981")
	sb_c.set_border_width_all(1)
	sb_c.set_corner_radius_all(10)
	consumable_panel.add_theme_stylebox_override("panel", sb_c)
	consumable_panel.gui_input.connect(func(ev: InputEvent) -> void:
		if (ev is InputEventMouseButton and ev.pressed) or (ev is InputEventScreenTouch and ev.pressed):
			if player != null and player.has_method("use_consumable"):
				player.call("use_consumable")
	)
	slots_row.add_child(consumable_panel)

	consumable_label = Label.new()
	consumable_label.text = "[3] Kit"
	consumable_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	consumable_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	consumable_label.add_theme_font_size_override("font_size", 11)
	consumable_label.add_theme_color_override("font_color", Color("#34D399"))
	consumable_panel.add_child(consumable_label)

	# Ability Cards (Desktop only)
	ability_cards_row = HBoxContainer.new()
	ability_cards_row.name = "AbilityCardsRow"
	ability_cards_row.add_theme_constant_override("separation", 6)
	bottom_right_combat_stack.add_child(ability_cards_row)
	jetpack_label = _make_ability_card(ability_cards_row, "JETPACK [Shift]", Color("#38BDF8"))
	heal_label = _make_ability_card(ability_cards_row, "CURA [Q]", Color("#34D399"))
	roll_label = _make_ability_card(ability_cards_row, "SLIDE [C]", Color("#FACC15"))

	# Overlays táticos (Dano Direcional, Kill Streak, Mapa Tático, Mochila Rápida)
	damage_dir_hud = DamageDirectionHUDScript.new()
	damage_dir_hud.name = "DamageDirectionHUD"
	damage_dir_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	damage_dir_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(damage_dir_hud)

	kill_streak_banner = KillStreakBannerScript.new()
	kill_streak_banner.name = "KillStreakBanner"
	kill_streak_banner.set_anchors_preset(Control.PRESET_FULL_RECT)
	kill_streak_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(kill_streak_banner)

	tactical_map_overlay = TacticalMapOverlayScript.new()
	tactical_map_overlay.name = "TacticalMapOverlay"
	tactical_map_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	if tactical_map_overlay.has_method("setup"):
		tactical_map_overlay.call("setup", self)
	hud_root.add_child(tactical_map_overlay)

	quick_backpack = QuickBackpackOverlayScript.new()
	quick_backpack.name = "QuickBackpackOverlay"
	quick_backpack.set_anchors_preset(Control.PRESET_FULL_RECT)
	if quick_backpack.has_method("setup"):
		quick_backpack.call("setup", self)
	hud_root.add_child(quick_backpack)

	# Mobile Touch HUD (garantido visível no Android)
	mobile_touch_hud = MobileTouchHUD.new()
	mobile_touch_hud.name = "MobileTouchHUD"
	mobile_touch_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud_root.add_child(mobile_touch_hud)
	if player != null and mobile_touch_hud.has_method("bind_player"):
		mobile_touch_hud.call("bind_player", player)
	if mobile_touch_hud.has_signal("action_triggered"):
		mobile_touch_hud.connect("action_triggered", _on_mobile_touch_action)

	# Menu de Pausa (com botão Editor de HUD + Voltar ao Lobby)
	_build_pause_menu()

	# Elimination Overlay (fallback)
	defeat_overlay = ColorRect.new()
	defeat_overlay.name = "DefeatOverlay"
	defeat_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	defeat_overlay.color = Color(0.03, 0.05, 0.09, 0.82)
	defeat_overlay.visible = false
	hud_root.add_child(defeat_overlay)

	var def_center := CenterContainer.new()
	def_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	defeat_overlay.add_child(def_center)

	var def_v := VBoxContainer.new()
	def_v.add_theme_constant_override("separation", 14)
	def_center.add_child(def_v)

	var def_lbl := Label.new()
	def_lbl.text = "ELIMINADO NA ILHA VERDE"
	def_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	def_lbl.add_theme_font_size_override("font_size", 32)
	def_lbl.add_theme_color_override("font_color", Color("#FF5252"))
	def_v.add_child(def_lbl)

	var def_btns := HBoxContainer.new()
	def_btns.alignment = BoxContainer.ALIGNMENT_CENTER
	def_btns.add_theme_constant_override("separation", 12)
	def_v.add_child(def_btns)

	var resp_btn := Button.new()
	resp_btn.text = "Renascer no Lago Azul"
	resp_btn.pressed.connect(_respawn_player)
	def_btns.add_child(resp_btn)

	var back_btn := Button.new()
	back_btn.text = "Voltar ao Lobby"
	back_btn.pressed.connect(_return_to_lobby)
	def_btns.add_child(back_btn)


func _build_pause_menu() -> void:
	_pause_menu_overlay = ColorRect.new()
	_pause_menu_overlay.name = "PauseMenuOverlay"
	_pause_menu_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_menu_overlay.color = Color(0.02, 0.05, 0.10, 0.78)
	_pause_menu_overlay.visible = false
	hud_root.add_child(_pause_menu_overlay)

	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_menu_overlay.add_child(cc)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(360, 260)
	panel.add_theme_stylebox_override("panel", NeoUITheme.make_box(NeoUITheme.PANEL_GLASS, NeoUITheme.CYAN_BRIGHT, 2, 16, 22, 18))
	cc.add_child(panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	panel.add_child(v)

	var title := Label.new()
	title.text = "PAUSA • ILHA VERDE"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", NeoUITheme.TEXT_PRIMARY)
	v.add_child(title)

	var resume_btn := Button.new()
	resume_btn.text = "▶  CONTINUAR PARTIDA"
	resume_btn.custom_minimum_size = Vector2(0, 44)
	NeoUITheme.style_cyan_btn(resume_btn)
	resume_btn.pressed.connect(_toggle_pause_menu)
	v.add_child(resume_btn)

	var hud_edit_btn := Button.new()
	hud_edit_btn.text = "🎛  PERSONALIZAR HUD"
	hud_edit_btn.custom_minimum_size = Vector2(0, 44)
	NeoUITheme.style_gold_btn(hud_edit_btn)
	hud_edit_btn.pressed.connect(func() -> void:
		_pause_menu_overlay.visible = false
		var ed := HudLayoutEditorScript.new()
		hud_root.add_child(ed)
		if ed.has_signal("layout_saved"):
			ed.connect("layout_saved", func(lay: Dictionary) -> void:
				if mobile_touch_hud != null and mobile_touch_hud.has_method("apply_custom_layout"):
					mobile_touch_hud.call("apply_custom_layout", lay)
			)
	)
	v.add_child(hud_edit_btn)

	var lobby_btn := Button.new()
	lobby_btn.text = "←  SAIR PARA O LOBBY"
	lobby_btn.custom_minimum_size = Vector2(0, 42)
	NeoUITheme.style_ghost_btn(lobby_btn)
	lobby_btn.pressed.connect(_return_to_lobby)
	v.add_child(lobby_btn)


func _toggle_pause_menu() -> void:
	if _pause_menu_overlay == null:
		return
	_pause_menu_overlay.visible = not _pause_menu_overlay.visible
	if _pause_menu_overlay.visible:
		_pause_menu_overlay.move_to_front()
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)


func _hud_player_tag() -> String:
	var inv := get_node_or_null("/root/InventoryManager")
	if inv != null and inv.has_method("get_equipped_character_id"):
		return HeroinaSkinApplier.get_character_tag(str(inv.call("get_equipped_character_id")))
	return "VOCÊ"


func _show_auto_loot_toast(msg: String) -> void:
	if _auto_loot_toast == null:
		return
	_auto_loot_toast.text = msg
	_auto_loot_toast.visible = true
	_auto_loot_toast_ttl = 2.2


func _make_ability_card(parent: Node, text: String, border_col: Color) -> Label:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.09, 0.15, 0.86)
	sb.border_color = border_col
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(9)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	p.add_theme_stylebox_override("panel", sb)
	parent.add_child(p)

	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 11)
	l.add_theme_color_override("font_color", Color("#F8FAFC"))
	p.add_child(l)
	return l


func _on_player_hud_updated(data: Dictionary) -> void:
	if shield_bar:
		shield_bar.max_value = int(data.get("max_shield", 100))
		shield_bar.value = int(data.get("shield", 50))
	if shield_label:
		shield_label.text = "ESCUDO • %d / %d" % [int(data.get("shield", 50)), int(data.get("max_shield", 100))]
	if hp_bar:
		hp_bar.max_value = int(data.get("max_hp", 100))
		hp_bar.value = int(data.get("hp", 100))
	if hp_label:
		hp_label.text = "%s • HP %d / %d" % [_hud_player_tag(), int(data.get("hp", 100)), int(data.get("max_hp", 100))]
	if jetpack_label:
		var ch := int(data.get("jetpack_charges", 2))
		var cd := float(data.get("jetpack_cd", data.get("jetpack_recharge", 0.0)))
		jetpack_label.text = "JETPACK %d/2%s" % [ch, (" (%.1fs)" % cd) if cd > 0.05 else ""]
	if heal_label:
		var hcd := float(data.get("heal_cd", data.get("heal_cooldown", 0.0)))
		heal_label.text = "CURA %s" % [(" %.0fs" % hcd) if hcd > 0.1 else "Pronto"]
	if roll_label:
		var rcd := float(data.get("roll_cd", data.get("roll_cooldown", 0.0)))
		roll_label.text = "SLIDE %s" % [(" %.1fs" % rcd) if rcd > 0.1 else "Pronto"]
	if mobile_touch_hud != null:
		mobile_touch_hud.set_jetpack_charges(int(data.get("jetpack_charges", 2)), 2)
		mobile_touch_hud.set_heal_cooldown(float(data.get("heal_cd", data.get("heal_cooldown", 0.0))))
		mobile_touch_hud.set_roll_cooldown(float(data.get("roll_cd", data.get("roll_cooldown", 0.0))))


func _on_player_loadout_updated(data: Dictionary) -> void:
	var slots: Array = data.get("slots", [])
	var active_idx: int = int(data.get("active_slot", 0))
	var holstered: bool = bool(data.get("is_holstered", false))
	var reloading: bool = bool(data.get("is_reloading", false))
	var reload_t: float = float(data.get("reload_timer", 0.0))

	for i in range(mini(2, weapon_slot_panels.size())):
		var wp := weapon_slot_panels[i]
		var wname := weapon_slot_names[i]
		var wammo := weapon_slot_ammos[i]
		var rbar: ColorRect = weapon_slot_bars[i] if i < weapon_slot_bars.size() else null
		var w: Dictionary = slots[i] if i < slots.size() else {}
		var sb := wp.get_theme_stylebox("panel") as StyleBoxFlat
		var is_active := (i == active_idx) and (not holstered)
		if w.is_empty():
			wname.text = "[%d] Vazio" % (i + 1)
			wname.add_theme_color_override("font_color", Color("#64748B"))
			wammo.text = "-- / --"
			wammo.add_theme_color_override("font_color", Color("#475569"))
			if rbar != null:
				rbar.color = Color("#334155")
			if sb != null:
				sb.border_color = Color("#334155")
				sb.bg_color = Color(0.04, 0.07, 0.12, 0.78)
		else:
			var rcol: Color = w.get("rarity_color", Color("#38BDF8"))
			var tag := "EQUIP." if is_active else ("GUARD." if i == active_idx and holstered else "")
			wname.text = "%s %s" % [str(w["name"]), tag]
			wname.add_theme_color_override("font_color", rcol)
			if rbar != null:
				rbar.color = rcol
			if is_active and reloading:
				wammo.text = "RECARR. %.1fs" % reload_t
				wammo.add_theme_color_override("font_color", Color("#FDE047"))
			else:
				wammo.text = "%d / %d" % [int(w.get("ammo", 0)), int(w.get("reserve", 0))]
				wammo.add_theme_color_override("font_color", Color("#FFFFFF") if is_active else Color("#94A3B8"))
			if sb != null:
				sb.border_color = rcol
				sb.set_border_width_all(3 if is_active else 1)
				sb.bg_color = Color(0.08, 0.14, 0.24, 0.94) if is_active else Color(0.04, 0.08, 0.14, 0.80)

	if consumable_label != null and consumable_panel != null:
		var cons: Dictionary = data.get("consumable", {})
		var csb := consumable_panel.get_theme_stylebox("panel") as StyleBoxFlat
		if cons.is_empty():
			consumable_label.text = "[3] Sem Item"
			consumable_label.add_theme_color_override("font_color", Color("#64748B"))
			if csb != null:
				csb.border_color = Color("#334155")
		else:
			var ccol: Color = cons.get("color", Color("#10B981"))
			consumable_label.text = "[3] %s
x%d" % [str(cons["name"]), int(cons.get("count", 1))]
			consumable_label.add_theme_color_override("font_color", ccol)
			if csb != null:
				csb.border_color = ccol


func _on_graphics_settings_changed(settings: Dictionary) -> void:
	var touch_on := OS.has_feature("mobile") or (GraphicsSettings != null and GraphicsSettings.touch_controls_enabled)
	set_mobile_touch_enabled(touch_on)
	if foliage_field != null:
		foliage_field.apply_quality_scale(float(settings.get("foliage_distance", 1.0)))


func set_mobile_touch_enabled(enabled: bool) -> void:
	if mobile_touch_hud != null:
		mobile_touch_hud.visible = enabled
		if enabled:
			mobile_touch_hud.move_to_front()
			# Garante que o botão de pausa e overlays fiquem clicáveis acima da HUD touch
			var pause_btn := hud_root.get_node_or_null("PauseHudButton")
			if pause_btn != null:
				pause_btn.move_to_front()
			if _pause_menu_overlay != null:
				_pause_menu_overlay.move_to_front()
			if tactical_map_overlay != null:
				tactical_map_overlay.move_to_front()
			if quick_backpack != null:
				quick_backpack.move_to_front()
	if desktop_ctrl_hint_label != null:
		desktop_ctrl_hint_label.visible = not enabled
	if ability_cards_row != null:
		ability_cards_row.visible = not enabled
	if enabled:
		if vitals_panel != null:
			vitals_panel.anchor_left = 0.33
			vitals_panel.anchor_top = 0.865
			vitals_panel.anchor_right = 0.67
			vitals_panel.anchor_bottom = 0.975
		if bottom_right_combat_stack != null:
			bottom_right_combat_stack.anchor_left = 0.305
			bottom_right_combat_stack.anchor_top = 0.745
			bottom_right_combat_stack.anchor_right = 0.695
			bottom_right_combat_stack.anchor_bottom = 0.855
	else:
		if vitals_panel != null:
			vitals_panel.anchor_left = 0.02
			vitals_panel.anchor_top = 0.825
			vitals_panel.anchor_right = 0.31
			vitals_panel.anchor_bottom = 0.965
		if bottom_right_combat_stack != null:
			bottom_right_combat_stack.anchor_left = 0.48
			bottom_right_combat_stack.anchor_top = 0.735
			bottom_right_combat_stack.anchor_right = 0.98
			bottom_right_combat_stack.anchor_bottom = 0.965
	if player != null:
		_update_pickup_prompt(player.global_position)


func _on_mobile_touch_action(action_name: String) -> void:
	var drop_active := drop_ship_system != null and drop_ship_system.has_method("is_active") and bool(drop_ship_system.call("is_active"))
	if action_name == "jump" and drop_active:
		if drop_ship_system.has_method("trigger_jump_or_parachute"):
			drop_ship_system.call("trigger_jump_or_parachute")
		return
	# v0.13: na Ilha Verde os botões touch (PULAR, AGACHAR, RECARREGAR, JETPACK, CURA,
	# ESQUIVA, REVIVER, habilidade, PEGAR) precisam chegar ao jogador, como já ocorre na Arena X1.
	if _is_spectator_mode or is_eliminated or _match_finished:
		return
	if player != null and is_instance_valid(player) and player.has_method("trigger_touch_action"):
		player.call("trigger_touch_action", action_name)


func configure_mobile_touch_preview() -> void:
	_skip_warmup_immediately()
	configure_qa_preview()
	set_mobile_touch_enabled(true)


func _apply_painterly_terrain_shader() -> void:
	var map_root := get_node_or_null("IlhaVerdeMap")
	if map_root == null:
		return
	var terrain_mesh := _find_terrain_mesh(map_root)
	if terrain_mesh == null:
		return
	if not ResourceLoader.exists("res://shaders/ilha_verde_terrain.gdshader"):
		return
	var shader := load("res://shaders/ilha_verde_terrain.gdshader") as Shader
	if shader == null:
		return

	_terrain_shader_mat = ShaderMaterial.new()
	_terrain_shader_mat.shader = shader
	if ResourceLoader.exists("res://assets/maps/ilha_verde_terrain_2k.png"):
		_terrain_shader_mat.set_shader_parameter("base_splatmap", load("res://assets/maps/ilha_verde_terrain_2k.png"))
	if ResourceLoader.exists("res://assets/textures/ilha_verde/grass_painterly.png"):
		_terrain_shader_mat.set_shader_parameter("detail_grass", load("res://assets/textures/ilha_verde/grass_painterly.png"))
	if ResourceLoader.exists("res://assets/textures/ilha_verde/sand_beach_painterly.png"):
		_terrain_shader_mat.set_shader_parameter("detail_sand", load("res://assets/textures/ilha_verde/sand_beach_painterly.png"))
	if ResourceLoader.exists("res://assets/textures/ilha_verde/stone_moss_painterly.png"):
		_terrain_shader_mat.set_shader_parameter("detail_stone", load("res://assets/textures/ilha_verde/stone_moss_painterly.png"))
	if ResourceLoader.exists("res://assets/textures/ilha_verde/dirt_road_painterly.png"):
		_terrain_shader_mat.set_shader_parameter("detail_dirt", load("res://assets/textures/ilha_verde/dirt_road_painterly.png"))

	var ground_normals := {
		"normal_grass": "res://assets/textures/ilha_verde/grass_painterly_normal.png",
		"normal_sand": "res://assets/textures/ilha_verde/sand_beach_painterly_normal.png",
		"normal_stone": "res://assets/textures/ilha_verde/stone_moss_painterly_normal.png",
		"normal_dirt": "res://assets/textures/ilha_verde/dirt_road_painterly_normal.png",
	}
	for param_name in ground_normals:
		var npath: String = ground_normals[param_name]
		if ResourceLoader.exists(npath):
			_terrain_shader_mat.set_shader_parameter(param_name, load(npath))

	var mobile_lite := OS.has_feature("mobile") or (GraphicsSettings != null and str(GraphicsSettings.current.get("preset", "low")) == "low")
	_terrain_shader_mat.set_shader_parameter("mobile_lite", mobile_lite)
	terrain_mesh.material_override = _terrain_shader_mat


func _find_terrain_mesh(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var nm := mi.name.to_lower()
		if nm.contains("terrain") or (mi.mesh != null and mi.mesh.resource_name.to_lower().contains("terrain")):
			return mi
	for ch in node.get_children():
		var found := _find_terrain_mesh(ch)
		if found != null:
			return found
	return null


func configure_visual_upgrade_preview() -> void:
	_skip_warmup_immediately()
	elapsed_override_sec = 45.0
	alive_count = 34
	player_kills = 1
	player_damage = 215
	if drop_ship_system != null:
		drop_ship_system.skip_drop_to_ground()
	_spawn_player_at_poi("Spawn_LagoAzul_N")
	if phase_alert_panel:
		phase_alert_panel.visible = false
	set_mobile_touch_enabled(false)
	if foliage_field != null:
		foliage_field.apply_quality_scale(1.35)
	if player != null:
		var px := -12.0
		var pz := -24.0
		var py := loot_system.get_terrain_height(px, pz) if loot_system != null else 6.2
		player.global_position = Vector3(px, py + 0.08, pz)
		player.rotation = Vector3.ZERO
		var cam_pivot := player.get_node_or_null("CameraPivot") as Node3D
		var spring_arm := player.get_node_or_null("CameraPivot/SpringArm3D") as SpringArm3D
		var vis_root := player.get_node_or_null("VisualRoot") as Node3D
		if cam_pivot != null:
			cam_pivot.rotation = Vector3(0.0, 0.28, 0.0)
		if spring_arm != null:
			spring_arm.rotation.x = -0.15
		if vis_root != null:
			vis_root.rotation.y = PI
		var cam := player.get_node_or_null("CameraPivot/SpringArm3D/Camera3D") as Camera3D
		if cam != null:
			cam.make_current()
		if player.has_method("_emit_hud"):
			player._emit_hud()
	_refresh_ranked_hud()


func get_terrain_height(x: float, z: float) -> float:
	if loot_system != null:
		return loot_system.get_terrain_height(x, z)
	return 20.0


# ── HUD do Parceiro Ranqueada Duo (Estilo Fortnite — Canto Superior Esquerdo) ──
func _build_duo_teammate_hud() -> void:
	if hud_root == null or _duo_hud_panel != null:
		return
	_duo_hud_panel = PanelContainer.new()
	_duo_hud_panel.name = "DuoTeammateHUD"
	_duo_hud_panel.anchor_left = 0.0
	_duo_hud_panel.anchor_right = 0.0
	_duo_hud_panel.anchor_top = 0.0
	_duo_hud_panel.anchor_bottom = 0.0
	_duo_hud_panel.offset_left = 18.0
	_duo_hud_panel.offset_top = 98.0
	_duo_hud_panel.offset_right = 278.0
	_duo_hud_panel.offset_bottom = 178.0
	_duo_hud_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.11, 0.22, 0.88)
	sb.border_color = Color("#38BDF8")
	sb.border_width_left = 4
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 2
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	_duo_hud_panel.add_theme_stylebox_override("panel", sb)
	hud_root.add_child(_duo_hud_panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	_duo_hud_panel.add_child(v)

	var top_h := HBoxContainer.new()
	v.add_child(top_h)

	_duo_name_lbl = Label.new()
	_duo_name_lbl.text = "★ PARCEIRO DUO"
	_duo_name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_duo_name_lbl.add_theme_font_size_override("font_size", 14)
	_duo_name_lbl.add_theme_color_override("font_color", Color("#7DD3FC"))
	top_h.add_child(_duo_name_lbl)

	_duo_status_lbl = Label.new()
	_duo_status_lbl.text = "DUO"
	_duo_status_lbl.add_theme_font_size_override("font_size", 11)
	_duo_status_lbl.add_theme_color_override("font_color", Color("#FACC15"))
	top_h.add_child(_duo_status_lbl)

	_duo_sh_bar = ProgressBar.new()
	_duo_sh_bar.min_value = 0.0
	_duo_sh_bar.max_value = 50.0
	_duo_sh_bar.value = 50.0
	_duo_sh_bar.show_percentage = false
	_duo_sh_bar.custom_minimum_size = Vector2(0, 8)
	var sb_sh := StyleBoxFlat.new()
	sb_sh.bg_color = Color("#38BDF8")
	sb_sh.set_corner_radius_all(4)
	_duo_sh_bar.add_theme_stylebox_override("fill", sb_sh)
	v.add_child(_duo_sh_bar)

	_duo_hp_bar = ProgressBar.new()
	_duo_hp_bar.min_value = 0.0
	_duo_hp_bar.max_value = 100.0
	_duo_hp_bar.value = 100.0
	_duo_hp_bar.show_percentage = false
	_duo_hp_bar.custom_minimum_size = Vector2(0, 12)
	var sb_hp := StyleBoxFlat.new()
	sb_hp.bg_color = Color("#4ADE80")
	sb_hp.set_corner_radius_all(4)
	_duo_hp_bar.add_theme_stylebox_override("fill", sb_hp)
	v.add_child(_duo_hp_bar)


func _update_duo_teammate_hud() -> void:
	if _duo_hud_panel == null:
		return
	if _duo_teammate_id != "":
		var nm := str(_duo_teammate_state.get("nickname", "Amigo Duo"))
		var hp_v := float(_duo_teammate_state.get("hp", 100.0))
		var sh_v := float(_duo_teammate_state.get("shield", 50.0))
		_duo_name_lbl.text = "★ " + nm
		_duo_hp_bar.value = clampf(hp_v, 0.0, 100.0)
		_duo_sh_bar.value = clampf(sh_v, 0.0, 50.0)
		_duo_status_lbl.text = "VIVO" if hp_v > 0.0 else "ABATIDO"
	elif bot_manager != null:
		var ally := bot_manager.get_duo_ally_info()
		if not ally.is_empty():
			_duo_name_lbl.text = "★ " + str(ally.get("name", "Kira Neon (DUO)"))
			_duo_hp_bar.value = clampf(float(ally.get("hp", 100)), 0.0, 100.0)
			_duo_sh_bar.value = clampf(float(ally.get("shield", 50)), 0.0, 50.0)
			_duo_status_lbl.text = "PARCEIRO IA" if bool(ally.get("alive", false)) else "ABATIDO"


# ── Helpers de Preview Visual v11 ──
func configure_cities_preview() -> void:
	_skip_warmup_immediately()
	if drop_ship_system != null and drop_ship_system.has_method("skip_drop_for_qa"):
		drop_ship_system.skip_drop_for_qa()
	if phase_alert_panel != null:
		phase_alert_panel.visible = false
	var cy := get_terrain_height(210.0, 75.0)
	if player != null:
		player.global_position = Vector3(210.0, cy + 0.5, 75.0)
		var pcam := player.find_child("Camera3D", true, false) as Camera3D
		if pcam != null:
			pcam.current = false
	var cam := Camera3D.new()
	cam.name = "CitiesPreviewCam"
	cam.fov = 62.0
	cam.far = 1800.0
	add_child(cam)
	cam.global_position = Vector3(156.0, cy + 34.0, 134.0)
	cam.look_at(Vector3(210.0, cy + 10.0, 75.0), Vector3.UP)
	cam.current = true
	if poi_label != null:
		poi_label.text = "🏙 TORRES SOLARES • ILHA VERDE"


func configure_duo_bots_preview() -> void:
	_skip_warmup_immediately()
	if drop_ship_system != null and drop_ship_system.has_method("skip_drop_for_qa"):
		drop_ship_system.skip_drop_for_qa()
	if phase_alert_panel != null:
		phase_alert_panel.visible = false
	_is_duo_match = true
	_build_duo_teammate_hud()
	var cx := 210.0
	var cz := 75.0
	var gy := get_terrain_height(cx, cz)
	if player != null:
		player.global_position = Vector3(cx - 2.0, gy + 0.1, cz + 12.0)
		player.rotation.y = PI
	if bot_manager != null:
		if bot_manager.duo_ally_bot.is_empty():
			bot_manager.spawn_duo_ai_partner(Vector3(cx + 2.2, gy, cz + 10.0), "char_ayla")
		else:
			var an := bot_manager.duo_ally_bot.get("node") as Node3D
			if is_instance_valid(an):
				an.global_position = Vector3(cx + 2.2, gy, cz + 10.0)
		bot_manager.spawn_bot_at(Vector3(cx - 3.0, gy, cz + 2.0), "Sora_Sun", Vector3(cx, gy, cz + 12.0), "char_sora")
		bot_manager.spawn_bot_at(Vector3(cx + 3.5, gy, cz + 1.5), "Nyx_Eclipse", Vector3(cx, gy, cz + 12.0), "char_nyx")
		bot_manager.spawn_bot_at(Vector3(cx + 0.2, gy, cz - 1.5), "Kira_Neon", Vector3(cx, gy, cz + 12.0), "char_kira")
	_update_duo_teammate_hud()
	if poi_label != null:
		poi_label.text = "⚔ RANQUEADA DUO • TORRES SOLARES"
	var cam := Camera3D.new()
	cam.name = "DuoBotsPreviewCam"
	cam.fov = 56.0
	cam.far = 1200.0
	add_child(cam)
	var pcam2 := player.find_child("Camera3D", true, false) as Camera3D if player != null else null
	if pcam2 != null:
		pcam2.current = false
	var old_cc := get_node_or_null("CitiesPreviewCam")
	if old_cc != null:
		old_cc.queue_free()
	cam.global_position = Vector3(cx - 0.5, gy + 2.8, cz + 15.5)
	cam.look_at(Vector3(cx + 0.5, gy + 2.4, cz - 8.0), Vector3.UP)
	cam.current = true
