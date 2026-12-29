class_name AmbientAudio
extends Node
## Áudio ambiente por bioma/POI da Ilha Verde (1600x1600 m) — Neo Royale, Godot 4.4–4.8.
##
## Faz crossfade suave entre três camadas em loop:
## - Oceano (`amb_ocean_waves.ogg`): perto da costa/bordas da ilha, na Praia e no Porto Velho.
## - Lago (`amb_lake_water.ogg`): ao redor do Lago Azul, com queda radial suave.
## - Floresta (`amb_forest_wind.ogg`): interior (Floresta, Campo Aberto e demais POIs); é a
##   base ambiente e recebe o peso restante.
##
## Coordenadas em espaço Godot (X = Leste, Z = Sul), mundo X, Z em [-800, +800].
## Os POIs seguem `POIS` de scenes/arena/ilha_verde.gd e o gerador tools/build_ilha_verde_1600m.py.
##
## Integração:
## - Adicione um nó com este script na cena da Ilha Verde (não é preciso mexer em mais nada).
## - O jogador é resolvido por `player_path`, depois pelo grupo "player", depois por um nó
##   chamado "JadePlayer" na cena atual. Também dá para chamar `set_player(no)`.
## - Passos: `play_footstep()` toca grama/madeira; `play_footstep_at(pos)` escolhe a
##   superfície pela posição (`get_surface_at`).
## - Seguro sem jogador, sem arquivos de áudio (usa `ResourceLoader.exists`) e em modo headless.

const AUDIO_DIR := "res://assets/audio/ambient/"
const PATH_FOREST := AUDIO_DIR + "amb_forest_wind.ogg"
const PATH_OCEAN := AUDIO_DIR + "amb_ocean_waves.ogg"
const PATH_LAKE := AUDIO_DIR + "amb_lake_water.ogg"
const PATH_STEP_GRASS := AUDIO_DIR + "footstep_grass.ogg"
const PATH_STEP_WOOD := AUDIO_DIR + "footstep_wood.ogg"

const SILENT_DB := -80.0

@export_group("Jogador")
## Caminho do jogador. Vazio = grupo "player", depois nó "JadePlayer" da cena atual.
@export var player_path: NodePath
@export var player_group: StringName = &"player"
## Se nenhum jogador for encontrado, usa a Camera3D ativa como referência de posição.
@export var fallback_to_camera: bool = true

@export_group("Mixagem")
@export var autoplay: bool = true
## Volume geral das camadas ambientes (linear, 0..1).
@export_range(0.0, 1.0, 0.01) var ambient_volume: float = 0.8
## Velocidade do crossfade (quanto maior, mais rápido).
@export var crossfade_speed: float = 1.6
## Abaixo deste nível (dB) a camada é pausada para economizar CPU no mobile.
@export var pause_below_db: float = -60.0
## Intervalo entre recálculos de bioma (s). O crossfade em si roda todo frame.
@export var biome_update_interval: float = 0.1
## Bus preferido para o ambiente; se não existir, usa "Master".
@export var ambient_bus: StringName = &"Ambient"
## Bus preferido para os passos; se não existir, tenta "SFX", depois "Master".
@export var footstep_bus: StringName = &"SFX"
@export_range(0.0, 1.0, 0.01) var footstep_volume: float = 0.85

@export_group("Oceano / Costa")
## Distância média da costa ao centro da ilha (m), conforme o gerador do mapa (~605 m).
@export var coast_base_radius: float = 605.0
## Largura (m) da faixa costeira em que as ondas sobem de 0 até o máximo.
@export var coast_band_width: float = 170.0
## Distância da costa (m) a partir da qual as ondas já estão no máximo (praia/água).
@export var coast_full_distance: float = 25.0
@export var beach_center: Vector2 = Vector2(-460.0, 310.0)
@export var beach_radius: float = 150.0
@export var port_center: Vector2 = Vector2(-492.0, -255.0)
@export var port_radius: float = 150.0

@export_group("Lago Azul")
@export var lake_center: Vector2 = Vector2(-25.0, -40.0)
## Raio (m) em que a água do lago está no máximo.
@export var lake_inner_radius: float = 95.0
## Raio (m) em que a água do lago desaparece.
@export var lake_outer_radius: float = 200.0

@export_group("Floresta")
## Peso mínimo da base de vento/pássaros quando oceano/lago dominam (0 = sem base).
@export_range(0.0, 1.0, 0.01) var forest_floor: float = 0.12

var player: Node3D = null

var _forest_player: AudioStreamPlayer
var _ocean_player: AudioStreamPlayer
var _lake_player: AudioStreamPlayer
var _step_players: Array[AudioStreamPlayer] = []
var _step_index: int = 0
var _step_grass: AudioStream
var _step_wood: AudioStream

var _targets: Vector3 = Vector3(1.0, 0.0, 0.0)  # (floresta, oceano, lago)
var _levels: Vector3 = Vector3.ZERO
var _biome_timer: float = 0.0
var _started: bool = false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	var amb_bus := _resolve_bus(ambient_bus, &"")
	_forest_player = _make_player("AmbientForest", amb_bus)
	_ocean_player = _make_player("AmbientOcean", amb_bus)
	_lake_player = _make_player("AmbientLake", amb_bus)
	_forest_player.stream = _load_loop(PATH_FOREST)
	_ocean_player.stream = _load_loop(PATH_OCEAN)
	_lake_player.stream = _load_loop(PATH_LAKE)

	var fx_bus := _resolve_bus(footstep_bus, &"SFX")
	for i in range(3):
		_step_players.append(_make_player("Footstep_%d" % i, fx_bus))
	_step_grass = _load_stream(PATH_STEP_GRASS)
	_step_wood = _load_stream(PATH_STEP_WOOD)

	_resolve_player()
	if autoplay:
		start()


func _process(delta: float) -> void:
	if not _started:
		return
	_biome_timer -= delta
	if _biome_timer <= 0.0:
		_biome_timer = maxf(biome_update_interval, 0.0)
		var ref := _resolve_player()
		if ref != null:
			_targets = _weights_to_vec(get_biome_weights(ref.global_position))
	_apply_levels(delta)


# --------------------------------------------------------------------------------------
# API pública
# --------------------------------------------------------------------------------------

func set_player(p: Node3D) -> void:
	player = p


## Inicia as camadas (em silêncio) e deixa o crossfade levá-las ao nível do bioma atual.
func start() -> void:
	_started = true
	_biome_timer = 0.0
	var ref := _resolve_player()
	if ref != null:
		_targets = _weights_to_vec(get_biome_weights(ref.global_position))
	for p in [_forest_player, _ocean_player, _lake_player]:
		if p != null and p.stream != null and not p.playing:
			p.volume_db = SILENT_DB
			p.stream_paused = false
			p.play()


func stop() -> void:
	_started = false
	_levels = Vector3.ZERO
	for p in [_forest_player, _ocean_player, _lake_player]:
		if p != null:
			p.stop()


## Recalcula o bioma para uma posição e avança o crossfade em `delta` segundos.
## Útil se outro script quiser controlar o áudio manualmente (ex.: câmera do avião).
func update_for_position(pos: Vector3, delta: float) -> void:
	_targets = _weights_to_vec(get_biome_weights(pos))
	_apply_levels(delta)


## Pesos lineares normalizados por bioma: {"forest": f, "ocean": o, "lake": l}, soma = 1.
func get_biome_weights(pos: Vector3) -> Dictionary:
	var p := Vector2(pos.x, pos.z)

	# Lago: 1 dentro de lake_inner_radius, 0 além de lake_outer_radius.
	var lake_w := 1.0 - smoothstep(lake_inner_radius, maxf(lake_outer_radius, lake_inner_radius + 1.0), p.distance_to(lake_center))

	# Oceano: proximidade da costa (distância com sinal; > 0 dentro da ilha).
	var coast_dist := _coast_radius(p) - p.length()
	var ocean_w := 1.0 - smoothstep(coast_full_distance, coast_full_distance + maxf(coast_band_width, 1.0), coast_dist)
	# Reforço nos POIs costeiros Praia e Porto Velho.
	ocean_w = maxf(ocean_w, 0.85 * (1.0 - smoothstep(beach_radius * 0.45, beach_radius, p.distance_to(beach_center))))
	ocean_w = maxf(ocean_w, 0.85 * (1.0 - smoothstep(port_radius * 0.45, port_radius, p.distance_to(port_center))))
	ocean_w = clampf(ocean_w, 0.0, 1.0)
	# Perto do lago o som de água doce tem prioridade sobre o mar.
	lake_w *= 1.0 - 0.5 * ocean_w

	var forest_w := maxf(0.0, 1.0 - ocean_w - lake_w)
	forest_w = maxf(forest_w, forest_floor)

	var total := forest_w + ocean_w + lake_w
	if total <= 0.0001:
		return {"forest": 1.0, "ocean": 0.0, "lake": 0.0}
	return {"forest": forest_w / total, "ocean": ocean_w / total, "lake": lake_w / total}


## Nome do bioma dominante na posição: "forest", "ocean" ou "lake".
func get_dominant_biome(pos: Vector3) -> String:
	var w := get_biome_weights(pos)
	var best := "forest"
	if float(w["ocean"]) > float(w[best]):
		best = "ocean"
	if float(w["lake"]) > float(w[best]):
		best = "lake"
	return best


## Superfície de passo na posição: "wood" em pontes, píeres do Porto Velho e deque da Praia; senão "grass".
func get_surface_at(pos: Vector3) -> String:
	var p := Vector2(pos.x, pos.z)
	# Pontes de madeira sobre os rios do Lago Azul (centros aproximados).
	if p.distance_to(Vector2(-175.0, -165.0)) <= 27.0:
		return "wood"
	if p.distance_to(Vector2(68.0, -208.0)) <= 26.0:
		return "wood"
	if p.distance_to(Vector2(-148.0, 192.0)) <= 28.0:
		return "wood"
	# Píeres de madeira do Porto Velho: x em [-583, -521], z em [-305, -205].
	if p.x >= -583.0 and p.x <= -521.0 and p.y >= -305.0 and p.y <= -205.0:
		return "wood"
	# Deque de madeira da Praia.
	if p.distance_to(Vector2(-498.0, 342.0)) <= 19.0:
		return "wood"
	return "grass"


## Toca um passo. `surface`: "grass" (padrão) ou "wood". Varia levemente o pitch.
func play_footstep(surface: String = "grass", pitch_jitter: float = 0.08) -> void:
	if _step_players.is_empty():
		return
	var stream: AudioStream = _step_wood if surface.to_lower() == "wood" else _step_grass
	if stream == null:
		return
	var vol := footstep_volume * _sfx_setting_linear()
	if vol <= 0.001:
		return
	var p := _step_players[_step_index]
	_step_index = (_step_index + 1) % _step_players.size()
	p.stream = stream
	p.volume_db = linear_to_db(vol)
	var jitter := clampf(pitch_jitter, 0.0, 0.5)
	p.pitch_scale = 1.0 + _rng.randf_range(-jitter, jitter)
	p.play()


## Toca o passo correspondente à superfície sob `pos`.
func play_footstep_at(pos: Vector3, pitch_jitter: float = 0.08) -> void:
	play_footstep(get_surface_at(pos), pitch_jitter)


## Níveis lineares atuais das camadas (após crossfade), útil para depuração.
func get_current_levels() -> Dictionary:
	return {"forest": _levels.x, "ocean": _levels.y, "lake": _levels.z}


# --------------------------------------------------------------------------------------
# Internos
# --------------------------------------------------------------------------------------

func _apply_levels(delta: float) -> void:
	var k := 1.0 - exp(-maxf(crossfade_speed, 0.01) * maxf(delta, 0.0))
	_levels = _levels.lerp(_targets, k)
	# Aproxima do alvo com move_toward quando muito perto, evitando cauda infinita.
	if _levels.distance_to(_targets) < 0.002:
		_levels = _targets
	var master := clampf(ambient_volume, 0.0, 1.0)
	_set_layer(_forest_player, _levels.x * master)
	_set_layer(_ocean_player, _levels.y * master)
	_set_layer(_lake_player, _levels.z * master)


func _set_layer(p: AudioStreamPlayer, linear: float) -> void:
	if p == null or p.stream == null:
		return
	var db := linear_to_db(maxf(linear, 0.00001))
	if db <= pause_below_db:
		p.volume_db = SILENT_DB
		if p.playing and not p.stream_paused:
			p.stream_paused = true
		return
	p.volume_db = db
	if not p.playing:
		p.play()
	elif p.stream_paused:
		p.stream_paused = false


func _weights_to_vec(w: Dictionary) -> Vector3:
	return Vector3(float(w.get("forest", 1.0)), float(w.get("ocean", 0.0)), float(w.get("lake", 0.0)))


## Raio aproximado da costa da Ilha Verde em função do ângulo (modelo do gerador, sem ruído).
func _coast_radius(p: Vector2) -> float:
	var ang := atan2(p.y, p.x)
	var r := coast_base_radius \
		+ 55.0 * cos(2.0 * ang + 0.35) \
		+ 48.0 * sin(3.0 * ang - 0.55) \
		+ 36.0 * cos(5.0 * ang + 0.90) \
		+ 26.0 * sin(4.0 * ang + 1.40)
	# Penínsulas: Avião Caído, Fazenda, Torre Caída, Mina.
	r += 95.0 * exp(-(pow(p.x + 190.0, 2.0) + pow(p.y - 540.0, 2.0)) / (220.0 * 220.0))
	r += 85.0 * exp(-(pow(p.x - 500.0, 2.0) + pow(p.y - 220.0, 2.0)) / (240.0 * 240.0))
	r += 75.0 * exp(-(pow(p.x - 530.0, 2.0) + pow(p.y + 310.0, 2.0)) / (200.0 * 200.0))
	r += 65.0 * exp(-(pow(p.x - 180.0, 2.0) + pow(p.y + 510.0, 2.0)) / (220.0 * 220.0))
	# Enseadas: Praia (SO) e baía do Porto Velho (NO).
	r -= 85.0 * exp(-(pow(p.x + 520.0, 2.0) + pow(p.y - 380.0, 2.0)) / (165.0 * 165.0))
	r -= 70.0 * exp(-(pow(p.x + 610.0, 2.0) + pow(p.y + 310.0, 2.0)) / (155.0 * 155.0))
	return r


func _resolve_player() -> Node3D:
	if is_instance_valid(player) and player.is_inside_tree():
		return player
	player = null
	if not player_path.is_empty():
		player = get_node_or_null(player_path) as Node3D
		if player != null:
			return player
	if not player_group.is_empty() and is_inside_tree():
		for n in get_tree().get_nodes_in_group(player_group):
			if n is Node3D:
				player = n as Node3D
				return player
	if is_inside_tree():
		var scene := get_tree().current_scene
		if scene != null:
			var jade := scene.find_child("JadePlayer", true, false)
			if jade is Node3D:
				player = jade as Node3D
				return player
		var parent := get_parent()
		if parent != null:
			var sibling := parent.get_node_or_null("JadePlayer")
			if sibling is Node3D:
				player = sibling as Node3D
				return player
		if fallback_to_camera:
			var cam := get_viewport().get_camera_3d()
			if cam != null:
				return cam
	return null


func _make_player(node_name: String, bus: StringName) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.name = node_name
	p.bus = bus
	p.volume_db = SILENT_DB
	add_child(p)
	return p


func _load_stream(path: String) -> AudioStream:
	if not ResourceLoader.exists(path):
		return null
	var res := ResourceLoader.load(path)
	if res is AudioStream:
		return res as AudioStream
	return null


func _load_loop(path: String) -> AudioStream:
	var stream := _load_stream(path)
	if stream == null:
		return null
	# Garante loop mesmo que a importação padrão do .ogg venha com loop=false.
	if stream is AudioStreamOggVorbis:
		var ogg := (stream as AudioStreamOggVorbis).duplicate() as AudioStreamOggVorbis
		ogg.loop = true
		return ogg
	if "loop" in stream:
		stream.set("loop", true)
	return stream


func _resolve_bus(preferred: StringName, secondary: StringName) -> StringName:
	if preferred != &"" and AudioServer.get_bus_index(preferred) >= 0:
		return preferred
	if secondary != &"" and AudioServer.get_bus_index(secondary) >= 0:
		return secondary
	return &"Master"


func _sfx_setting_linear() -> float:
	var gs := get_node_or_null("/root/GameState")
	if gs != null:
		var settings: Variant = gs.get("settings")
		if settings is Dictionary and (settings as Dictionary).has("sfx_volume"):
			return clampf(float((settings as Dictionary)["sfx_volume"]) / 100.0, 0.0, 1.0)
	return 1.0
