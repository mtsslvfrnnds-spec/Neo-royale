class_name DistanceOptimizer
extends Node
## Otimizador leve por distância para a Ilha Verde (1600x1600 m) — Neo Royale, Godot 4.4–4.8.
##
## Três responsabilidades independentes (cada uma pode ser desligada por @export):
## 1. Culling por distância: aplica `visibility_range_end` automático em props decorativos,
##    folhagem e rochas pequenas conforme o tamanho real da malha (AABB em espaço mundial),
##    preservando POIs, landmarks, terreno e grandes estruturas visíveis de longe.
## 2. Sleep/Wake por distância: NPCs/bots/animadores ambientais além de `sleep_distance`
##    (padrão 180 m) têm `_process`/`_physics_process` desligados e animadores/partículas
##    pausados; ao voltar para dentro de `wake_distance` (padrão 165 m) o estado original
##    salvo é restaurado exatamente. A histerese evita liga/desliga na fronteira.
## 3. FPS Estável (opcional): média móvel de FPS; se cair de forma sustentada, encolhe
##    progressivamente a distância de desenho dos props otimizados (usando o valor base
##    salvo) e opcionalmente limita `Engine.max_fps` para estabilizar o frametime.
##
## Custo: nenhuma varredura por frame. O sleep/wake roda a cada `update_interval_sec`
## (0,25 s) usando distância ao quadrado; o modo FPS Estável só amostra o FPS.
##
## Integração rápida:
## - Adicione este nó como filho da raiz do mapa (ou aponte `map_root_path`).
## - Marque POIs/landmarks com o grupo "landmark"/"poi" ou metadata `keep_visible = true`.
## - Marque bots/NPCs com o grupo "bot"/"npc" (ou chame `register_sleepable(node)`).
## - Chame `rescan_scene()` se props/entidades forem instanciados depois do `_ready`.

signal entity_slept(node: Node)
signal entity_woken(node: Node)
signal distance_scale_changed(new_scale: float)
signal scan_completed(optimized_props: int, preserved_nodes: int)

# --------------------------------------------------------------------------------------
# Exportações
# --------------------------------------------------------------------------------------

@export_group("Geral")
## Raiz varrida pelo culling e pelos grupos de sleep. Vazio = pai deste nó (ou a cena atual).
@export var map_root_path: NodePath
## Jogador usado como referência de distância. Vazio = grupo "player", depois a Camera3D ativa.
@export var player_path: NodePath
@export var player_group: StringName = &"player"
## Liga/desliga logs de diagnóstico (desligado em produção).
@export var verbose_log: bool = false

@export_group("Culling por distância")
@export var culling_enabled: bool = true
## Nós (ou ancestrais) nestes grupos nunca recebem culling por distância.
@export var landmark_groups: PackedStringArray = ["landmark", "poi", "always_visible", "terrain", "player"]
## Palavras-chave (sem diferenciar maiúsculas) procuradas no nome do nó e dos ancestrais
## abaixo da raiz varrida (o nome da própria raiz, ex.: "IlhaVerde", não é considerado).
@export var landmark_name_keywords: PackedStringArray = [
	"landmark", "poi", "terrain", "terreno", "water", "ocean", "agua",
	"sky", "safezone", "safe_zone", "bridge", "ponte", "torre", "tower",
]
## Diagonal do AABB mundial acima deste valor (m) = grande estrutura, sempre visível.
@export var landmark_min_size: float = 18.0
## Se false (padrão), nós que já têm `visibility_range_end > 0` manual não são sobrescritos.
@export var override_existing_ranges: bool = false
## Não aplica culling em malhas que pertencem a entidades gerenciadas pelo sleep/wake
## (evita que um bot "suma" visualmente antes de dormir).
@export var skip_sleepable_geometry: bool = true

@export_subgroup("Faixas por tamanho (maior eixo do AABB mundial)")
## Detalhes pequenos / folhagem rasteira: tamanho <= small_max_size.
@export var small_max_size: float = 1.2
@export var small_range_near: float = 55.0
@export var small_range_far: float = 70.0
## Rochas pequenas / arbustos / props médios: tamanho <= medium_max_size.
@export var medium_max_size: float = 3.5
@export var medium_range_near: float = 110.0
@export var medium_range_far: float = 130.0
## Árvores / props grandes: tamanho <= large_max_size.
@export var large_max_size: float = 8.0
@export var large_range_near: float = 210.0
@export var large_range_far: float = 240.0
## Estruturas médias: tamanho <= landmark_min_size (acima disso fica sempre visível).
@export var structure_range_near: float = 360.0
@export var structure_range_far: float = 420.0

@export_subgroup("Folhagem e fade")
## Multiplicador aplicado às faixas de folhagem/props pequenos (tamanho <= foliage_max_size).
@export_range(0.2, 2.0, 0.05) var foliage_distance_scale: float = 1.0
@export var foliage_max_size: float = 3.5
## Palavras-chave extras tratadas como folhagem (recebem `foliage_distance_scale`).
@export var foliage_name_keywords: PackedStringArray = ["grass", "grama", "foliage", "folha", "bush", "arbusto", "fern", "flower", "flor", "plant"]
## Margem (m) de transição suave antes de `visibility_range_end`.
@export var fade_margin: float = 8.0
@export var fade_mode: GeometryInstance3D.VisibilityRangeFadeMode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF

@export_group("Sleep/Wake por distância")
@export var sleep_enabled: bool = true
@export var sleep_groups: PackedStringArray = ["npc", "bot", "enemy", "ambient_animator", "sleepable"]
## Dorme quando a distância ao jogador passa deste valor (m).
@export var sleep_distance: float = 180.0
## Acorda quando a distância fica abaixo deste valor (m). Deve ser < sleep_distance.
@export var wake_distance: float = 165.0
## Intervalo entre avaliações de sleep/wake (s).
@export var update_interval_sec: float = 0.25
## Também pausa AnimationPlayer / GPUParticles3D / CPUParticles3D filhos da entidade.
@export var pause_animators_and_particles: bool = true
## Também desliga o processamento interno (_process interno) se estava ativo.
@export var manage_internal_processing: bool = true

@export_group("FPS Estável")
@export var stable_fps_enabled: bool = false
@export var target_fps: int = 30
## Teto de `Engine.max_fps` aplicado em aparelhos capazes de 60 FPS quando o FPS volta a
## ficar confortável e o valor original era ilimitado (0). Se o valor original era outro,
## ele é restaurado exatamente.
@export var max_fps_cap: int = 60
## Ao recuperar, se o `Engine.max_fps` original era ilimitado (0), aplica `max_fps_cap`
## em vez de voltar a ilimitado (reduz aquecimento no celular). Padrão: restaura o original.
@export var cap_max_fps_on_recover: bool = false
## Se true, limita `Engine.max_fps` a `target_fps` enquanto o FPS estiver abaixo da meta.
@export var adjust_engine_max_fps: bool = true
@export_range(0.2, 1.0, 0.05) var min_distance_scale: float = 0.55
## Considera queda quando a média fica abaixo de `target_fps - fps_drop_margin`.
@export var fps_drop_margin: float = 3.0
## Considera confortável quando a média fica acima de `target_fps + fps_recover_margin`.
@export var fps_recover_margin: float = 8.0
## Janela (s) da média móvel de FPS.
@export var fps_window_sec: float = 3.0
## Tempo mínimo (s) entre dois ajustes consecutivos (evita oscilação).
@export var fps_adjust_cooldown_sec: float = 4.0
## Tempo sustentado (s) de FPS confortável antes de começar a recuperar a escala.
@export var fps_recover_hold_sec: float = 8.0
@export var scale_step_down: float = 0.10
@export var scale_step_up: float = 0.05

# --------------------------------------------------------------------------------------
# Estado interno
# --------------------------------------------------------------------------------------

## instance_id -> {node, base_range, base_margin, orig_end, orig_margin, orig_fade, size}
var _optimized: Dictionary = {}
## instance_id -> {node, sleeping, process, physics, process_internal, physics_internal, children: Array}
var _sleepables: Dictionary = {}
var _preserved_count: int = 0
var _scan_root: Node = null

var _player: Node3D = null
var _sleep_timer: float = 0.0

var _current_distance_scale: float = 1.0
var _fps_samples: Array[float] = []
var _fps_sample_time: float = 0.0
var _fps_average: float = 0.0
var _fps_cooldown: float = 0.0
var _fps_comfort_time: float = 0.0
var _original_max_fps: int = -1
var _max_fps_limited: bool = false

# --------------------------------------------------------------------------------------
# Ciclo de vida
# --------------------------------------------------------------------------------------

func _ready() -> void:
	if OS.has_feature("android") or OS.has_feature("mobile") or OS.has_feature("ios"):
		small_range_near = minf(small_range_near, 38.0)
		small_range_far = minf(small_range_far, 48.0)
		medium_range_near = minf(medium_range_near, 85.0)
		medium_range_far = minf(medium_range_far, 110.0)
		large_range_near = minf(large_range_near, 160.0)
		large_range_far = minf(large_range_far, 205.0)
		structure_range_near = minf(structure_range_near, 240.0)
		structure_range_far = minf(structure_range_far, 300.0)
		sleep_distance = minf(sleep_distance, 120.0)
		wake_distance = minf(wake_distance, 105.0)
	_original_max_fps = Engine.max_fps
	if wake_distance >= sleep_distance:
		wake_distance = maxf(sleep_distance - 15.0, 0.0)
		push_warning("DistanceOptimizer: wake_distance >= sleep_distance; ajustado para %.1f m." % wake_distance)
	# Espera a árvore inteira estar pronta (instâncias de GLB, spawns etc.).
	call_deferred("rescan_scene")


func _process(delta: float) -> void:
	if sleep_enabled:
		_sleep_timer += delta
		if _sleep_timer >= maxf(update_interval_sec, 0.02):
			_sleep_timer = 0.0
			update_sleep_states()
	if stable_fps_enabled:
		_update_stable_fps(delta)


func _exit_tree() -> void:
	# Devolve o estado original ao sair (troca de cena), sem tocar em nós já liberados.
	if _max_fps_limited and _original_max_fps >= 0:
		Engine.max_fps = _original_max_fps

# --------------------------------------------------------------------------------------
# API pública
# --------------------------------------------------------------------------------------

## Refaz a varredura de props (culling) e de entidades (sleep/wake).
## Útil quando props/bots são instanciados depois do carregamento do mapa.
func rescan_scene() -> void:
	_prune_invalid()
	var root := _resolve_map_root()
	_scan_root = root
	if root == null:
		push_warning("DistanceOptimizer: raiz do mapa não encontrada; varredura ignorada.")
		return
	if culling_enabled:
		_preserved_count = 0
		_scan_geometry(root)
		_apply_distance_scale()
	if sleep_enabled:
		_scan_sleepables(root)
	_resolve_player()
	if verbose_log:
		print("DistanceOptimizer: %d props otimizados, %d preservados, %d entidades sleepable." % [_optimized.size(), _preserved_count, _sleepables.size()])
	scan_completed.emit(_optimized.size(), _preserved_count)


## Registra manualmente uma entidade para o sistema de sleep/wake.
func register_sleepable(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	var id := node.get_instance_id()
	if _sleepables.has(id):
		return
	_sleepables[id] = _make_sleep_entry(node)


## Remove uma entidade do sistema; se estiver dormindo, restaura o estado antes.
func unregister_sleepable(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	var id := node.get_instance_id()
	if not _sleepables.has(id):
		return
	var entry: Dictionary = _sleepables[id]
	if entry["sleeping"]:
		_wake_entry(entry)
	_sleepables.erase(id)


## Força a escala de distância (0..1+] aplicada sobre o `base_range` salvo de cada prop.
func set_distance_scale(scale: float) -> void:
	var clamped := clampf(scale, min_distance_scale, 1.5)
	if is_equal_approx(clamped, _current_distance_scale):
		return
	_current_distance_scale = clamped
	_apply_distance_scale()
	distance_scale_changed.emit(_current_distance_scale)


func get_distance_scale() -> float:
	return _current_distance_scale


## Estatísticas para HUD de debug / validação.
func get_stats() -> Dictionary:
	_prune_invalid()
	var sleeping := 0
	for id in _sleepables:
		if _sleepables[id]["sleeping"]:
			sleeping += 1
	var fps_now := Engine.get_frames_per_second()
	return {
		"optimized_props": _optimized.size(),
		"preserved_nodes": _preserved_count,
		"sleepables": _sleepables.size(),
		"sleeping": sleeping,
		"awake": _sleepables.size() - sleeping,
		"distance_scale": _current_distance_scale,
		"avg_fps": _fps_average if _fps_average > 0.0 else fps_now,
		"fps": fps_now,
		"max_fps": Engine.max_fps,
		"stable_fps_enabled": stable_fps_enabled,
	}


## Avalia sleep/wake de todas as entidades registradas (chamado pelo timer interno).
func update_sleep_states() -> void:
	_prune_invalid()
	var ref := _resolve_player()
	if ref == null:
		return
	var ref_pos := ref.global_position
	var sleep_sq := sleep_distance * sleep_distance
	var wake_sq := wake_distance * wake_distance
	for id in _sleepables.keys():
		var entry: Dictionary = _sleepables[id]
		var node: Node = entry["node"]
		if not is_instance_valid(node):
			_sleepables.erase(id)
			continue
		var pos_variant: Variant = _node_position(node)
		if pos_variant == null:
			continue
		var dist_sq := ref_pos.distance_squared_to(pos_variant as Vector3)
		if entry["sleeping"]:
			if dist_sq < wake_sq:
				_wake_entry(entry)
		elif dist_sq > sleep_sq:
			_sleep_entry(entry)

# --------------------------------------------------------------------------------------
# Culling por distância
# --------------------------------------------------------------------------------------

func _scan_geometry(node: Node) -> void:
	if node is GeometryInstance3D and (node is MeshInstance3D or node is MultiMeshInstance3D):
		_consider_geometry(node as GeometryInstance3D)
	for child in node.get_children():
		_scan_geometry(child)


func _consider_geometry(geo: GeometryInstance3D) -> void:
	var id := geo.get_instance_id()
	var already_ours := _optimized.has(id)

	if _is_protected(geo):
		if already_ours:
			_restore_geometry(id)
		_preserved_count += 1
		return
	if skip_sleepable_geometry and _belongs_to_sleepable(geo):
		if already_ours:
			_restore_geometry(id)
		_preserved_count += 1
		return
	if not already_ours and geo.visibility_range_end > 0.0 and not override_existing_ranges:
		_preserved_count += 1
		return

	var aabb := _world_aabb(geo)
	var size_vec := aabb.size
	var diagonal := size_vec.length()
	var largest_axis := maxf(size_vec.x, maxf(size_vec.y, size_vec.z))
	# Estruturas grandes (prédios/POIs > 18m) também ganham culling distante (240m base)
	# para evitar renderizar prédios a 1.2 km de distância; terreno/água/safezone continuam protegidos.
	var base_range := 0.0
	if diagonal > landmark_min_size or largest_axis > landmark_min_size:
		if largest_axis > 120.0:
			if already_ours:
				_restore_geometry(id)
			_preserved_count += 1
			return
		base_range = 240.0
	else:
		base_range = _range_for_size(largest_axis)

	if largest_axis <= foliage_max_size or _name_matches_any(geo, foliage_name_keywords):
		base_range *= foliage_distance_scale

	var entry: Dictionary
	if already_ours:
		entry = _optimized[id]
	else:
		entry = {
			"node": geo,
			"orig_end": geo.visibility_range_end,
			"orig_margin": geo.visibility_range_end_margin,
			"orig_fade": geo.visibility_range_fade_mode,
		}
		_optimized[id] = entry
	entry["base_range"] = base_range
	entry["size"] = largest_axis


## Interpola linearmente dentro de cada faixa: props um pouco maiores somem um pouco mais longe.
func _range_for_size(size: float) -> float:
	if size <= small_max_size:
		var t0 := clampf(size / maxf(small_max_size, 0.001), 0.0, 1.0)
		return lerpf(small_range_near, small_range_far, t0)
	if size <= medium_max_size:
		var t1 := (size - small_max_size) / maxf(medium_max_size - small_max_size, 0.001)
		return lerpf(medium_range_near, medium_range_far, clampf(t1, 0.0, 1.0))
	if size <= large_max_size:
		var t2 := (size - medium_max_size) / maxf(large_max_size - medium_max_size, 0.001)
		return lerpf(large_range_near, large_range_far, clampf(t2, 0.0, 1.0))
	var t3 := (size - large_max_size) / maxf(landmark_min_size - large_max_size, 0.001)
	return lerpf(structure_range_near, structure_range_far, clampf(t3, 0.0, 1.0))


func _apply_distance_scale() -> void:
	for id in _optimized.keys():
		var entry: Dictionary = _optimized[id]
		var geo: Variant = entry["node"]
		if not is_instance_valid(geo):
			_optimized.erase(id)
			continue
		var g := geo as GeometryInstance3D
		var end_range: float = float(entry["base_range"]) * _current_distance_scale
		g.visibility_range_end = end_range
		g.visibility_range_end_margin = minf(fade_margin, end_range * 0.5)
		g.visibility_range_fade_mode = fade_mode


func _restore_geometry(id: int) -> void:
	if not _optimized.has(id):
		return
	var entry: Dictionary = _optimized[id]
	var geo: Variant = entry["node"]
	if is_instance_valid(geo):
		var g := geo as GeometryInstance3D
		g.visibility_range_end = entry["orig_end"]
		g.visibility_range_end_margin = entry["orig_margin"]
		g.visibility_range_fade_mode = entry["orig_fade"]
	_optimized.erase(id)


func _world_aabb(geo: GeometryInstance3D) -> AABB:
	var local := geo.get_aabb()
	if geo.is_inside_tree():
		return geo.global_transform * local
	return local


## Verdadeiro se o nó ou algum ancestral é landmark/POI/terreno/jogador.
func _is_protected(node: Node) -> bool:
	var current: Node = node
	while current != null:
		for g in landmark_groups:
			if current.is_in_group(StringName(g)):
				return true
		if current.has_meta("keep_visible") and bool(current.get_meta("keep_visible")):
			return true
		if _name_matches_any(current, landmark_name_keywords):
			return true
		if current == self:
			break
		if current == _scan_root:
			break
		current = current.get_parent()
		if current == null or current == get_tree().root:
			break
	return false


func _belongs_to_sleepable(node: Node) -> bool:
	var current: Node = node
	while current != null and current != get_tree().root:
		if _sleepables.has(current.get_instance_id()):
			return true
		for g in sleep_groups:
			if current.is_in_group(StringName(g)):
				return true
		current = current.get_parent()
	return false


func _name_matches_any(node: Node, keywords: PackedStringArray) -> bool:
	var lower := String(node.name).to_lower()
	for k in keywords:
		if not k.is_empty() and lower.contains(k.to_lower()):
			return true
	return false

# --------------------------------------------------------------------------------------
# Sleep/Wake
# --------------------------------------------------------------------------------------

func _scan_sleepables(root: Node) -> void:
	var found: Dictionary = {}
	for g in sleep_groups:
		for n in get_tree().get_nodes_in_group(StringName(g)):
			if is_instance_valid(n) and (n == root or root.is_ancestor_of(n)):
				found[n.get_instance_id()] = n
	# Grupos aninhados: se um ancestral já é sleepable, só o ancestral é gerenciado.
	for id in found:
		var n: Node = found[id]
		var nested := false
		var p := n.get_parent()
		while p != null and p != get_tree().root:
			if found.has(p.get_instance_id()):
				nested = true
				break
			p = p.get_parent()
		if not nested:
			register_sleepable(n)


func _make_sleep_entry(node: Node) -> Dictionary:
	return {
		"node": node,
		"sleeping": false,
		"process": false,
		"physics": false,
		"process_internal": false,
		"physics_internal": false,
		"children": [],
	}


func _sleep_entry(entry: Dictionary) -> void:
	var node: Node = entry["node"]
	if not is_instance_valid(node) or entry["sleeping"]:
		return
	entry["process"] = node.is_processing()
	entry["physics"] = node.is_physics_processing()
	entry["process_internal"] = node.is_processing_internal()
	entry["physics_internal"] = node.is_physics_processing_internal()
	node.set_process(false)
	node.set_physics_process(false)
	if manage_internal_processing:
		node.set_process_internal(false)
		node.set_physics_process_internal(false)

	var saved_children: Array = []
	if pause_animators_and_particles:
		_pause_children_recursive(node, saved_children)
	entry["children"] = saved_children
	entry["sleeping"] = true
	if verbose_log:
		print("DistanceOptimizer: sleep ", node.name)
	entity_slept.emit(node)


func _pause_children_recursive(node: Node, saved: Array) -> void:
	for child in node.get_children():
		if not is_instance_valid(child):
			continue
		if child is AnimationPlayer:
			var ap := child as AnimationPlayer
			saved.append({"node": ap, "kind": "anim", "active": ap.active, "speed": ap.speed_scale})
			ap.speed_scale = 0.0
		elif child is GPUParticles3D:
			var gp := child as GPUParticles3D
			saved.append({"node": gp, "kind": "particles", "speed": gp.speed_scale})
			gp.speed_scale = 0.0
		elif child is CPUParticles3D:
			var cp := child as CPUParticles3D
			saved.append({"node": cp, "kind": "particles", "speed": cp.speed_scale})
			cp.speed_scale = 0.0
		_pause_children_recursive(child, saved)


func _wake_entry(entry: Dictionary) -> void:
	var node: Node = entry["node"]
	if not is_instance_valid(node) or not entry["sleeping"]:
		return
	node.set_process(entry["process"])
	node.set_physics_process(entry["physics"])
	if manage_internal_processing:
		node.set_process_internal(entry["process_internal"])
		node.set_physics_process_internal(entry["physics_internal"])

	for c in entry["children"]:
		var child: Variant = c["node"]
		if not is_instance_valid(child):
			continue
		if c["kind"] == "anim":
			var ap := child as AnimationPlayer
			ap.speed_scale = c["speed"]
			ap.active = c["active"]
		elif child is GPUParticles3D:
			(child as GPUParticles3D).speed_scale = c["speed"]
		elif child is CPUParticles3D:
			(child as CPUParticles3D).speed_scale = c["speed"]
	entry["children"] = []
	entry["sleeping"] = false
	if verbose_log:
		print("DistanceOptimizer: wake ", node.name)
	entity_woken.emit(node)

# --------------------------------------------------------------------------------------
# FPS Estável
# --------------------------------------------------------------------------------------

func _update_stable_fps(delta: float) -> void:
	var fps := Engine.get_frames_per_second()
	if fps <= 0.0:
		return
	_fps_samples.append(fps)
	_fps_sample_time += delta
	# Mantém a janela limitada pelo tempo acumulado aproximado (amostras por frame).
	var max_samples := maxi(int(fps_window_sec * maxf(fps, 1.0)), 1)
	while _fps_samples.size() > max_samples:
		_fps_samples.pop_front()
	if _fps_sample_time < fps_window_sec:
		return

	var total := 0.0
	for s in _fps_samples:
		total += s
	_fps_average = total / float(maxi(_fps_samples.size(), 1))

	if _fps_cooldown > 0.0:
		_fps_cooldown -= delta
		return

	if _fps_average < float(target_fps) - fps_drop_margin:
		_fps_comfort_time = 0.0
		var changed := false
		if _current_distance_scale > min_distance_scale:
			set_distance_scale(_current_distance_scale - scale_step_down)
			changed = true
		if adjust_engine_max_fps and not _max_fps_limited:
			Engine.max_fps = target_fps
			_max_fps_limited = true
			changed = true
		if changed:
			_fps_cooldown = fps_adjust_cooldown_sec
			_fps_sample_time = 0.0
			_fps_samples.clear()
	elif _fps_average > float(target_fps) + fps_recover_margin:
		_fps_comfort_time += delta
		if _fps_comfort_time >= fps_recover_hold_sec:
			var recovered := false
			if _current_distance_scale < 1.0:
				set_distance_scale(_current_distance_scale + scale_step_up)
				recovered = true
			elif adjust_engine_max_fps and _max_fps_limited:
				if cap_max_fps_on_recover and _original_max_fps == 0:
					Engine.max_fps = max_fps_cap
				else:
					Engine.max_fps = _original_max_fps
				_max_fps_limited = false
				recovered = true
			if recovered:
				_fps_cooldown = fps_adjust_cooldown_sec
				_fps_comfort_time = 0.0
	else:
		_fps_comfort_time = 0.0

# --------------------------------------------------------------------------------------
# Utilidades
# --------------------------------------------------------------------------------------

func _resolve_map_root() -> Node:
	if not map_root_path.is_empty():
		var n := get_node_or_null(map_root_path)
		if n != null:
			return n
	var parent := get_parent()
	if parent != null and parent != get_tree().root:
		return parent
	return get_tree().current_scene


func _resolve_player() -> Node3D:
	if is_instance_valid(_player) and _player.is_inside_tree():
		return _player
	_player = null
	if not player_path.is_empty():
		var n := get_node_or_null(player_path)
		if n is Node3D:
			_player = n as Node3D
			return _player
	for n in get_tree().get_nodes_in_group(player_group):
		if n is Node3D and is_instance_valid(n):
			_player = n as Node3D
			return _player
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		_player = cam
	return _player


## Posição mundial de uma entidade (Node3D) ou, se não for 3D, do primeiro Node3D descendente.
func _node_position(node: Node) -> Variant:
	if node is Node3D:
		return (node as Node3D).global_position
	for child in node.get_children():
		if child is Node3D:
			return (child as Node3D).global_position
	return null


func _prune_invalid() -> void:
	for id in _optimized.keys():
		if not is_instance_valid(_optimized[id]["node"]):
			_optimized.erase(id)
	for id in _sleepables.keys():
		if not is_instance_valid(_sleepables[id]["node"]):
			_sleepables.erase(id)
