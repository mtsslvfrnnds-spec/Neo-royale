extends Node
## Gerenciador global de áudio (SFX e BGM) do Neo Royale.
## Carrega arquivos de res://assets/audio/, res://assets/audio/ranked/ e res://assets/audio/combat/ (.ogg ou .wav) quando disponíveis, sem erros se ausentes.

const AUDIO_DIRS: Array[String] = [
	"res://assets/audio/sfx/",
	"res://assets/audio/combat/",
	"res://assets/audio/ranked/",
	"res://assets/audio/",
	"res://assets/audio/ambient/",
]
const AUDIO_KEYS: Array[String] = [
	"ui_click",
	"ui_tab",
	"ui_play",
	"lobby_bgm",
	"jetpack_boost",
	"heal_cast",
	"dodge_roll",
	"victory_fanfare",
	"rank_up",
	"rank_points_tick",
	"safezone_alert",
	"storm_warning",
	"kill_confirm",
	"gun_ar",
	"gun_shotgun",
	"gun_sniper",
	"gun_reload",
	"gun_smg",
	"gun_pistol",
	"reload",
	"hitmarker",
	"headshot",
	"shield_break",
	"footstep_grass",
	"slide_swoosh",
	"jetpack_ignite",
	"jetpack_dash",
	"heal",
	"loot_pickup",
	"crate_open",
	"lobby_ambient",
]
const FALLBACK_KEYS: Dictionary = {
	"gun_ar": "dodge_roll",
	"gun_smg": "gun_ar",
	"gun_pistol": "gun_ar",
	"gun_shotgun": "jetpack_boost",
	"gun_sniper": "jetpack_boost",
	"gun_reload": "reload",
	"heal_cast": "heal",
	"jetpack_boost": "jetpack_ignite",
	"click": "ui_click",
	"hitmarker": "kill_confirm",
	"headshot": "hitmarker",
	"shield_break": "hitmarker",
	"loot_pickup": "ui_click",
	"crate_open": "loot_pickup",
	"lobby_bgm": "lobby_ambient",
}

var _streams: Dictionary = {}
var _missing_keys: Dictionary = {}
var _bgm_player: AudioStreamPlayer
var _sfx_pool: Array[AudioStreamPlayer] = []
var _sfx_index: int = 0
var _current_bgm: String = ""


func _ready() -> void:
	_bgm_player = AudioStreamPlayer.new()
	_bgm_player.name = "BGMPlayer"
	add_child(_bgm_player)

	for i in range(12):
		var p := AudioStreamPlayer.new()
		p.name = "SFXPlayer_%d" % i
		add_child(p)
		_sfx_pool.append(p)

	reload_audio_bank()
	apply_volumes()

	if GameState and GameState.has_signal("settings_updated"):
		GameState.settings_updated.connect(apply_volumes)


func reload_audio_bank() -> void:
	_streams.clear()
	_missing_keys.clear()
	for key in AUDIO_KEYS:
		var loaded := _try_load_key(key)
		if loaded != null:
			_streams[key] = loaded


func _try_load_key(key: String) -> AudioStream:
	for dir_path in AUDIO_DIRS:
		for ext in [".ogg", ".wav"]:
			var path: String = str(dir_path) + key + str(ext)
			if ResourceLoader.exists(path):
				var res := load(path)
				if res is AudioStream:
					return res
	return null


func has_sound(key: String) -> bool:
	if _streams.has(key):
		return _streams[key] != null
	if _missing_keys.has(key):
		return false
	var loaded := _try_load_key(key)
	if loaded != null:
		_streams[key] = loaded
		return true
	_missing_keys[key] = true
	return false


func play_sfx(key: String, pitch_jitter: float = 0.0) -> void:
	var resolved_key := key
	if not has_sound(resolved_key):
		var fb: String = str(FALLBACK_KEYS.get(key, ""))
		if fb != "" and has_sound(fb):
			resolved_key = fb
		else:
			return
	var vol: float = _get_sfx_linear()
	if vol <= 0.001:
		return
	if _sfx_pool.is_empty():
		return
	var stream_res: AudioStream = _streams.get(resolved_key, null)
	if stream_res == null:
		return
	var player: AudioStreamPlayer = _sfx_pool[_sfx_index]
	_sfx_index = (_sfx_index + 1) % _sfx_pool.size()
	if not is_instance_valid(player):
		return
	player.stream = stream_res
	player.volume_db = linear_to_db(vol)
	player.pitch_scale = 1.0 + (randf_range(-pitch_jitter, pitch_jitter) if pitch_jitter > 0.0 else 0.0)
	player.play()


func play_bgm(key: String) -> void:
	if _current_bgm == key and _bgm_player.playing:
		return
	if not has_sound(key):
		return
	_current_bgm = key
	var bgm_stream: AudioStream = _streams[key]
	if bgm_stream is AudioStreamOggVorbis:
		(bgm_stream as AudioStreamOggVorbis).loop = true
	elif bgm_stream is AudioStreamWAV:
		(bgm_stream as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
	_bgm_player.stream = bgm_stream
	var vol: float = _get_bgm_linear()
	_bgm_player.volume_db = linear_to_db(maxf(vol, 0.0001))
	if vol > 0.001:
		_bgm_player.play()


func stop_bgm() -> void:
	_current_bgm = ""
	if _bgm_player:
		_bgm_player.stop()


func apply_volumes() -> void:
	if _bgm_player == null:
		return
	var bgm_vol := _get_bgm_linear()
	_bgm_player.volume_db = linear_to_db(maxf(bgm_vol, 0.0001))
	if bgm_vol <= 0.001 and _bgm_player.playing:
		_bgm_player.stream_paused = true
	elif bgm_vol > 0.001 and _bgm_player.stream_paused:
		_bgm_player.stream_paused = false

	var sfx_vol := _get_sfx_linear()
	for p in _sfx_pool:
		p.volume_db = linear_to_db(maxf(sfx_vol, 0.0001))


func _get_bgm_linear() -> float:
	if GameState and GameState.settings.has("music_volume"):
		return clampf(float(GameState.settings["music_volume"]) / 100.0, 0.0, 1.0)
	return 0.7


func _get_sfx_linear() -> float:
	if GameState and GameState.settings.has("sfx_volume"):
		return clampf(float(GameState.settings["sfx_volume"]) / 100.0, 0.0, 1.0)
	return 0.85


func _exit_tree() -> void:
	# Para e solta streams antes do encerramento para o playback Ogg nao ficar vivo no ObjectDB.
	shutdown_audio()


func shutdown_audio() -> void:
	stop_bgm()
	if _bgm_player:
		_bgm_player.stream = null
	for p in _sfx_pool:
		if is_instance_valid(p):
			p.stop()
			p.stream = null
	_streams.clear()
