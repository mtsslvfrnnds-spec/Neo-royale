class_name DamageDirectionHUD
extends Control
## Indicador Direcional de Dano (arco vermelho na mira, fade 0.55s) + Vinheta pulsante de HP baixo (HP <= 30).
## 100% 2D leve (zero shader pesado).

const MAX_ARCS := 4
const ARC_DURATION := 0.55

var _arcs: Array[Dictionary] = []
var _low_hp_active: bool = false
var _pulse_t: float = 0.0
var _player_yaw: float = 0.0
var _player_pos: Vector2 = Vector2.ZERO


func _ready() -> void:
	name = "DamageDirectionHUD"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func add_damage_direction(attacker_world_pos: Vector3) -> void:
	_arcs.append({
		"pos": Vector2(attacker_world_pos.x, attacker_world_pos.z),
		"ttl": ARC_DURATION,
		"max_ttl": ARC_DURATION,
	})
	if _arcs.size() > MAX_ARCS:
		_arcs.pop_front()
	queue_redraw()


func update_player_state(hp: int, yaw_rad: float, world_pos: Vector3) -> void:
	_low_hp_active = hp > 0 and hp <= 30
	_player_yaw = yaw_rad
	_player_pos = Vector2(world_pos.x, world_pos.z)


func _process(delta: float) -> void:
	var needs_redraw := false
	if _arcs.size() > 0:
		for i in range(_arcs.size() - 1, -1, -1):
			_arcs[i]["ttl"] = float(_arcs[i]["ttl"]) - delta
			if float(_arcs[i]["ttl"]) <= 0.0:
				_arcs.remove_at(i)
		needs_redraw = true
	if _low_hp_active:
		_pulse_t += delta * 5.2
		needs_redraw = true
	elif _pulse_t > 0.0:
		_pulse_t = 0.0
		needs_redraw = true
	if needs_redraw:
		queue_redraw()


func _draw() -> void:
	var sz := size
	var cx := sz.x * 0.5
	var cy := sz.y * 0.5

	# Low HP edge vignette (subtle pulsing red border bars)
	if _low_hp_active:
		var alpha := 0.14 + 0.14 * (0.5 + 0.5 * sin(_pulse_t))
		var col := Color(0.92, 0.12, 0.16, alpha)
		var border := 26.0
		draw_rect(Rect2(0, 0, sz.x, border), col, true)
		draw_rect(Rect2(0, sz.y - border, sz.x, border), col, true)
		draw_rect(Rect2(0, border, border, sz.y - border * 2.0), col, true)
		draw_rect(Rect2(sz.x - border, border, border, sz.y - border * 2.0), col, true)

	# Directional damage arcs around crosshair
	var radius := 84.0
	for a in _arcs:
		var frac := clampf(float(a["ttl"]) / float(a["max_ttl"]), 0.0, 1.0)
		var target_2d: Vector2 = a["pos"]
		var to_atk := target_2d - _player_pos
		var rel_angle := 0.0
		if to_atk.length_squared() > 0.5:
			# World bearing relative to player forward (-sin(yaw), -cos(yaw))
			var atk_bearing := atan2(to_atk.x, -to_atk.y)
			var player_bearing := -_player_yaw
			rel_angle = atk_bearing - player_bearing - PI * 0.5
		var span := 0.42
		var col := Color(1.0, 0.18, 0.22, frac * 0.92)
		draw_arc(Vector2(cx, cy), radius, rel_angle - span, rel_angle + span, 16, col, 6.0, true)
		# Inner pointer chevron
		var tip := Vector2(cx, cy) + Vector2(cos(rel_angle), sin(rel_angle)) * (radius + 10.0)
		var left := Vector2(cx, cy) + Vector2(cos(rel_angle - 0.12), sin(rel_angle - 0.12)) * (radius + 1.0)
		var right := Vector2(cx, cy) + Vector2(cos(rel_angle + 0.12), sin(rel_angle + 0.12)) * (radius + 1.0)
		draw_colored_polygon(PackedVector2Array([tip, left, right]), col)
