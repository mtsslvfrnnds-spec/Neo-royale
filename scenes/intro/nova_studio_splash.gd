extends Control
## NOVA STUDIO — abertura 2D: eclipse branco cortado por um feixe diagonal.
##   0.00–0.30  preto puro
##   0.30–1.05  eclipse surge; feixe diagonal atravessa e corta o anel
##   1.05–1.80  NOVA, linha divisoria e STUDIO
##   1.80–3.25  pausa com micro-respiracao
##   3.25–4.00  fade para preto puro -> Lobby
## Toque / clique / ESC (ou outra tecla) pula para o Lobby.

const LOBBY_SCENE := "res://scenes/lobby/lobby.tscn"
const DESIGN := Vector2(1280.0, 720.0)
const EMBLEM_FINAL := Vector2(640.0, 233.6)
const EMBLEM_SIZE := Vector2(320.0, 320.0)
const WORD_FINAL_Y := 400.0
const T_END := 4.0

@onready var stage: Control = $Stage
@onready var logo: Control = $Stage/Logo
@onready var emblem: Control = $Stage/Logo/Emblem
@onready var glow: TextureRect = $Stage/Logo/Emblem/Glow
@onready var ring: TextureRect = $Stage/Logo/Emblem/Ring
@onready var slash: TextureRect = $Stage/Logo/Emblem/Slash
@onready var nova: TextureRect = $Stage/Logo/Nova
@onready var studio: TextureRect = $Stage/Logo/Studio
@onready var line: ColorRect = $Stage/Logo/Line
@onready var fade: ColorRect = $Fade

var _time := 0.0
var _leaving := false
var _auto_transition := true
var manual_time := false
var _ring_mat: ShaderMaterial
var _slash_mat: ShaderMaterial
const CUT_RING: Texture2D = preload("res://assets/ui/nova_studio_ring_white.png")
const FULL_RING: Texture2D = preload("res://assets/ui/nova_studio_ring_full_white.png")
const INTRO_SFX_PATH := "res://assets/audio/sfx/nova_studio_intro.wav"

## SFX minimalista da abertura (pad grave -> whoosh + chime no corte do feixe -> cauda).
var _intro_sfx: AudioStreamPlayer = null


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg == "--no-transition":
			_auto_transition = false
	_ring_mat = (ring.material as ShaderMaterial).duplicate() as ShaderMaterial
	_slash_mat = (slash.material as ShaderMaterial).duplicate() as ShaderMaterial
	ring.material = _ring_mat
	slash.material = _slash_mat
	_layout()
	get_viewport().size_changed.connect(_layout)
	apply_time(0.0)
	_start_intro_sfx()


func _sfx_linear_volume() -> float:
	if GameState != null and GameState.settings.has("sfx_volume"):
		return clampf(float(GameState.settings["sfx_volume"]) / 100.0, 0.0, 1.0)
	return 0.85


func _start_intro_sfx() -> void:
	if manual_time:
		return
	var vol := _sfx_linear_volume()
	if vol <= 0.001:
		return
	if not ResourceLoader.exists(INTRO_SFX_PATH):
		return
	var stream := load(INTRO_SFX_PATH) as AudioStream
	if stream == null:
		return
	_intro_sfx = AudioStreamPlayer.new()
	_intro_sfx.name = "NovaStudioIntroSFX"
	_intro_sfx.stream = stream
	_intro_sfx.volume_db = linear_to_db(vol)
	add_child(_intro_sfx)
	_intro_sfx.play()


func _stop_intro_sfx(fade_sec: float = 0.0) -> void:
	if _intro_sfx == null or not is_instance_valid(_intro_sfx):
		return
	if not _intro_sfx.playing or fade_sec <= 0.0:
		_intro_sfx.stop()
		return
	var tw := create_tween()
	tw.tween_property(_intro_sfx, "volume_db", -60.0, fade_sec)
	tw.tween_callback(_intro_sfx.stop)


func _exit_tree() -> void:
	if _intro_sfx != null and is_instance_valid(_intro_sfx):
		_intro_sfx.stop()
		_intro_sfx.stream = null


func _process(delta: float) -> void:
	if manual_time or _leaving:
		return
	_time = minf(_time + delta, T_END)
	apply_time(_time)
	if _time >= T_END:
		_go_to_lobby(false)


func _input(event: InputEvent) -> void:
	if _leaving or _time < 0.25:
		return
	var skip := false
	if event is InputEventKey and event.pressed and not event.echo:
		skip = true
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		skip = true
	elif event is InputEventScreenTouch and event.pressed:
		skip = true
	if skip:
		get_viewport().set_input_as_handled()
		_go_to_lobby(true)


func _layout() -> void:
	var vp := get_viewport_rect().size
	var s: float = minf(vp.x / DESIGN.x, vp.y / DESIGN.y)
	stage.scale = Vector2(s, s)
	stage.position = (vp - DESIGN * s) * 0.5
	stage.size = DESIGN


func _p(t: float, start: float, end: float) -> float:
	return clampf((t - start) / (end - start), 0.0, 1.0)


func _out(x: float) -> float:
	return 1.0 - pow(1.0 - x, 3.0)


func _smooth(x: float) -> float:
	return x * x * (3.0 - 2.0 * x)


## Linha do tempo deterministica, compartilhada pelo jogo e pela captura do video.
func apply_time(t: float) -> void:
	var appear := _p(t, 0.30, 0.76)
	var appear_e := _out(appear)
	var cut := _p(t, 0.60, 1.02)
	var cut_e := lerpf(cut, _smooth(cut), 0.65)
	var rise := _out(_p(t, 1.05, 1.65))

	var center := EMBLEM_FINAL + Vector2(0.0, 22.0 * (1.0 - rise))
	emblem.size = EMBLEM_SIZE
	emblem.pivot_offset = EMBLEM_SIZE * 0.5
	emblem.position = center - EMBLEM_SIZE * 0.5
	var sc := lerpf(0.86, 1.0, appear_e)
	emblem.scale = Vector2(sc, sc)
	emblem.rotation_degrees = lerpf(-12.0, 0.0, appear_e)

	ring.modulate.a = _smooth(_p(t, 0.30, 0.62))

	slash.position = Vector2.ZERO
	slash.modulate.a = _smooth(_p(t, 0.60, 0.68))
	_slash_mat.set_shader_parameter("reveal", cut_e)

	# O corte negativo acompanha exatamente a ponta do feixe.
	var front := lerpf(-238.0, 238.0, cut_e) + 12.0
	if cut <= 0.0:
		front = -320.0
	elif cut >= 1.0:
		front = 320.0
	_ring_mat.set_shader_parameter("cut_front", front)
	if cut >= 1.0:
		ring.texture = CUT_RING
		ring.material = null
	else:
		ring.texture = FULL_RING
		ring.material = _ring_mat

	var flash_in := _smooth(_p(t, 0.84, 0.96))
	var flash_out := 1.0 - _smooth(_p(t, 0.96, 1.25))
	glow.modulate.a = 0.48 * flash_in * flash_out

	var n := _p(t, 1.05, 1.50)
	nova.modulate.a = _smooth(n)
	nova.position = Vector2(0.0, WORD_FINAL_Y + 16.0 * (1.0 - _out(n)))

	var l := _p(t, 1.22, 1.62)
	line.scale = Vector2(maxf(_out(l), 0.0001), 1.0)
	line.modulate.a = 0.92 * _smooth(_p(t, 1.22, 1.36))

	var st := _p(t, 1.36, 1.80)
	studio.modulate.a = _smooth(st)
	studio.position = Vector2(0.0, WORD_FINAL_Y + 10.0 * (1.0 - _out(st)))

	var breath := sin(PI * _p(t, 1.80, 3.25))
	var breathe_scale := 1.0 + 0.010 * breath * breath
	logo.scale = Vector2(breathe_scale, breathe_scale)

	# Termina em preto puro pouco antes dos 4 s, garantindo o ultimo quadro limpo.
	fade.modulate.a = _smooth(_p(t, 3.25, 3.93))


func _go_to_lobby(skipped: bool) -> void:
	if _leaving:
		return
	_leaving = true
	_stop_intro_sfx(0.16 if skipped else 0.0)
	if not _auto_transition and not skipped:
		return
	if skipped:
		var tw := create_tween()
		tw.tween_property(fade, "modulate:a", 1.0, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_callback(func() -> void:
			if SceneTransition != null:
				SceneTransition.change_scene(LOBBY_SCENE, "ENTRANDO NO LOBBY...")
			else:
				get_tree().change_scene_to_file(LOBBY_SCENE)
		)
	else:
		if SceneTransition != null:
			SceneTransition.change_scene(LOBBY_SCENE, "ENTRANDO NO LOBBY...")
		else:
			get_tree().change_scene_to_file(LOBBY_SCENE)
