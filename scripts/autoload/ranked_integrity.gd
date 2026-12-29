class_name RankedIntegrity
extends Node
## RankedIntegrity — validação leve de integridade do relatório de partida da Ranqueada (Neo Royale).
##
## Uso:
##   var ri := RankedIntegrity.new()                 # ou o Autoload, se registrado
##   var result: Dictionary = ri.validate_match_report(match_result)
##   # ou, sem instanciar: RankedIntegrity.validate(match_result)
##
## Retorno: { "valid": bool, "flags": Array[String], "risk_score": int (0..100), "payload_hash": String }
##
## Autônomo: não depende de rank_system.gd nem de outros autoloads.
## IMPORTANTE: esta validação roda no cliente apenas como pré-checagem/telemetria.
## A decisão de conceder RP/MMR é do SERVIDOR, que deve recalcular tudo a partir do
## seu próprio estado autoritativo e assinar com HMAC-SHA256 (ver design/ranqueada_anticheat_integridade.md).

const SCHEMA_VERSION := "neo-royale-ranked-report/1"

# --- Partida ---
const DEFAULT_PLAYERS_TOTAL := 40
const MIN_PLAYERS_TOTAL := 2
const MAX_PLAYERS_TOTAL := 100
## Margem de crédito de abate após a morte/queda (finalização de derrubado, morte simultânea).
const KILL_CREDIT_GRACE := 2

# --- Tempo ---
## Duração mínima plausível para o vencedor (#1), em segundos.
const MIN_WINNER_SURVIVAL_SEC := 120.0
## Curva mínima de sobrevivência por colocação: fração eliminada antes do jogador × este valor.
const MIN_SURVIVAL_PER_ELIMINATED_FRACTION_SEC := 240.0
## Tolerância para relógios/arredondamento.
const TIME_EPSILON_SEC := 1.0
## Teto plausível de duração de uma partida.
const MAX_MATCH_DURATION_SEC := 2400.0

# --- Taxas ---
const KILLS_PER_MIN_ALERT := 4.0
const KILLS_PER_MIN_CRITICAL := 8.0
const DAMAGE_PER_MIN_ALERT := 1500.0
const DAMAGE_PER_MIN_CRITICAL := 3000.0
## Piso do denominador das taxas (evita explosão de taxa em mortes muito rápidas).
const RATE_MIN_WINDOW_SEC := 30.0

# --- Dano × abates ---
## HP máximo por jogador (vida 100 [GODOT]); usado só como referência de plausibilidade.
const REFERENCE_HP_PER_PLAYER := 100.0
## Média mínima de dano por abate abaixo da qual, com vários abates, há suspeita (alerta).
const MIN_AVG_DAMAGE_PER_KILL_ALERT := 25.0
const DAMAGE_PER_KILL_ALERT_MIN_KILLS := 4

# --- Tempestade / Safe Zone ---
## Dano máximo por segundo da tempestade (Fase 8 da Zona Segura em scenes/arena/ilha_verde.gd: 18.0 HP/s).
const STORM_MAX_DPS := 18.0
const STORM_DAMAGE_TOLERANCE := 1.25
## Tempo mínimo fora da zona a partir do qual dano de tempestade zero é incoerente.
const STORM_ZERO_DAMAGE_MIN_TIME_SEC := 3.0

# --- Pontuação de risco ---
const RISK_QUARANTINE_THRESHOLD := 60

## Pesos por flag. Flags "críticas" tornam valid = false.
const FLAG_WEIGHTS := {
	"MISSING_REQUIRED_FIELDS": 100,
	"INVALID_FIELD_TYPE": 100,
	"INVALID_PLAYERS_TOTAL": 80,
	"PLACEMENT_OUT_OF_RANGE": 100,
	"KILLS_OUT_OF_RANGE": 100,
	"NEGATIVE_DAMAGE": 100,
	"NEGATIVE_SURVIVAL_TIME": 100,
	"NEGATIVE_VALUE": 80,
	"NON_FINITE_VALUE": 100,
	"KILLS_EXCEED_ELIMINATED_PLAYERS": 80,
	"DAMAGE_ZERO_WITH_MULTIPLE_KILLS": 80,
	"DAMAGE_PER_MIN_EXCEEDED": 80,
	"KILLS_PER_MIN_EXCEEDED": 80,
	"SURVIVAL_TIME_TOO_SHORT": 70,
	"PLACEMENT_SURVIVAL_MISMATCH": 50,
	"STORM_TIME_EXCEEDS_SURVIVAL": 70,
	"STORM_DAMAGE_EXCEEDS_MAX": 70,
	"STORM_DAMAGE_WITHOUT_STORM_TIME": 60,
	"STORM_DAMAGE_INCOHERENT": 40,
	"DAMAGE_TOO_LOW_FOR_KILLS": 35,
	"KILLS_PER_MIN_HIGH": 25,
	"DAMAGE_PER_MIN_HIGH": 25,
	"SURVIVAL_TIME_EXCEEDS_MAX": 30,
	"WINNER_WITH_ZERO_KILLS": 10,
	"HEADSHOTS_EXCEED_KILLS": 10,
}

const CRITICAL_FLAGS: Array[String] = [
	"MISSING_REQUIRED_FIELDS",
	"INVALID_FIELD_TYPE",
	"INVALID_PLAYERS_TOTAL",
	"PLACEMENT_OUT_OF_RANGE",
	"KILLS_OUT_OF_RANGE",
	"NEGATIVE_DAMAGE",
	"NEGATIVE_SURVIVAL_TIME",
	"NEGATIVE_VALUE",
	"NON_FINITE_VALUE",
	"KILLS_EXCEED_ELIMINATED_PLAYERS",
	"DAMAGE_ZERO_WITH_MULTIPLE_KILLS",
	"DAMAGE_PER_MIN_EXCEEDED",
	"KILLS_PER_MIN_EXCEEDED",
	"SURVIVAL_TIME_TOO_SHORT",
	"PLACEMENT_SURVIVAL_MISMATCH",
	"STORM_TIME_EXCEEDS_SURVIVAL",
	"STORM_DAMAGE_EXCEEDS_MAX",
	"STORM_DAMAGE_WITHOUT_STORM_TIME",
]

## Campos obrigatórios e seus aliases aceitos (o primeiro nome presente vence).
const REQUIRED_FIELDS := {
	"match_id": ["match_id", "matchId"],
	"player_id": ["player_id", "playerId", "user_id"],
	"placement": ["placement", "place", "rank_position"],
	"kills": ["kills", "eliminations"],
	"damage_dealt": ["damage_dealt", "damage", "dmg_dealt"],
	"survival_time_sec": ["survival_time_sec", "survival_time", "time_survived_sec", "survival_sec"],
}

const OPTIONAL_FIELDS := {
	"players_total": ["players_total", "total_players", "player_count"],
	"storm_damage_taken": ["storm_damage_taken", "storm_damage", "zone_damage_taken"],
	"time_in_storm_sec": ["time_in_storm_sec", "time_in_storm", "storm_time_sec"],
	"assists": ["assists"],
	"headshots": ["headshots", "headshot_kills"],
	"timestamp_unix": ["timestamp_unix", "timestamp"],
}

const INTEGER_FIELDS: Array[String] = ["placement", "kills", "players_total", "assists", "headshots"]


## Versão estática, para uso sem instância/Autoload.
static func validate(report: Dictionary) -> Dictionary:
	var helper: Node = (load("res://scripts/autoload/ranked_integrity.gd") as GDScript).new()
	var result: Dictionary = helper.validate_match_report(report)
	helper.free()
	return result


## Valida um relatório de partida e devolve {valid, flags, risk_score, payload_hash}.
func validate_match_report(report: Dictionary) -> Dictionary:
	var flags: Array[String] = []
	var payload_hash := compute_payload_hash(report)

	# --- Leitura e normalização de campos ---
	var values := {}
	var missing := false
	var invalid_type := false

	for field: String in REQUIRED_FIELDS:
		var raw: Variant = _pick(report, REQUIRED_FIELDS[field])
		if raw == null:
			missing = true
			continue
		var parsed: Variant = _to_number(raw) if field not in ["match_id", "player_id"] else _to_id(raw)
		if parsed == null:
			invalid_type = true
			continue
		values[field] = parsed

	for field: String in OPTIONAL_FIELDS:
		var raw: Variant = _pick(report, OPTIONAL_FIELDS[field])
		if raw == null:
			continue
		var parsed: Variant = _to_number(raw)
		if parsed == null:
			invalid_type = true
			continue
		values[field] = parsed

	if missing:
		_add_flag(flags, "MISSING_REQUIRED_FIELDS")
	if invalid_type:
		_add_flag(flags, "INVALID_FIELD_TYPE")

	# Valores não finitos (NaN / inf)
	for field: String in values:
		var v: Variant = values[field]
		if (v is float or v is int) and not is_finite(float(v)):
			_add_flag(flags, "NON_FINITE_VALUE")
			values.erase(field)

	# Campos inteiros precisam ser inteiros (ex.: placement 1.5 é inválido)
	for field: String in INTEGER_FIELDS:
		if values.has(field) and not is_equal_approx(float(values[field]), roundf(float(values[field]))):
			_add_flag(flags, "INVALID_FIELD_TYPE")
			values.erase(field)

	var players_total := DEFAULT_PLAYERS_TOTAL
	if values.has("players_total"):
		players_total = int(values["players_total"])
		if players_total < MIN_PLAYERS_TOTAL or players_total > MAX_PLAYERS_TOTAL:
			_add_flag(flags, "INVALID_PLAYERS_TOTAL")
			players_total = DEFAULT_PLAYERS_TOTAL

	# --- Negativos ---
	if values.has("damage_dealt") and float(values["damage_dealt"]) < 0.0:
		_add_flag(flags, "NEGATIVE_DAMAGE")
	if values.has("survival_time_sec") and float(values["survival_time_sec"]) < 0.0:
		_add_flag(flags, "NEGATIVE_SURVIVAL_TIME")
	for field: String in ["storm_damage_taken", "time_in_storm_sec", "assists", "headshots", "timestamp_unix"]:
		if values.has(field) and float(values[field]) < 0.0:
			_add_flag(flags, "NEGATIVE_VALUE")
	if values.has("kills") and float(values["kills"]) < 0.0:
		_add_flag(flags, "KILLS_OUT_OF_RANGE")

	# --- Colocação e abates ---
	var placement_ok := false
	var placement := 0
	if values.has("placement"):
		placement = int(values["placement"])
		if placement < 1 or placement > players_total:
			_add_flag(flags, "PLACEMENT_OUT_OF_RANGE")
		else:
			placement_ok = true

	var kills_ok := false
	var kills := 0
	if values.has("kills"):
		kills = int(values["kills"])
		if kills < 0 or kills > players_total - 1:
			_add_flag(flags, "KILLS_OUT_OF_RANGE")
		else:
			kills_ok = true

	if placement_ok and kills_ok:
		# Jogadores eliminados antes (ou junto) do jogador: players_total - placement.
		# O vencedor (#1) pode ter eliminado até players_total - 1.
		var eliminated_before := players_total - placement
		if kills > eliminated_before + KILL_CREDIT_GRACE:
			_add_flag(flags, "KILLS_EXCEED_ELIMINATED_PLAYERS")
		elif kills == players_total - 1 and placement != 1:
			_add_flag(flags, "KILLS_EXCEED_ELIMINATED_PLAYERS")
		if placement == 1 and kills == 0:
			_add_flag(flags, "WINNER_WITH_ZERO_KILLS")

	# --- Tempo de sobrevivência × colocação ---
	var survival_ok := false
	var survival := 0.0
	if values.has("survival_time_sec") and float(values["survival_time_sec"]) >= 0.0:
		survival = float(values["survival_time_sec"])
		survival_ok = true

	if survival_ok:
		if survival > MAX_MATCH_DURATION_SEC:
			_add_flag(flags, "SURVIVAL_TIME_EXCEEDS_MAX")
		if placement_ok:
			if placement == 1 and survival < MIN_WINNER_SURVIVAL_SEC:
				_add_flag(flags, "SURVIVAL_TIME_TOO_SHORT")
			elif placement > 1:
				var eliminated_fraction := float(players_total - placement) / float(players_total - 1)
				var min_survival := eliminated_fraction * MIN_SURVIVAL_PER_ELIMINATED_FRACTION_SEC
				if survival + TIME_EPSILON_SEC < min_survival:
					_add_flag(flags, "PLACEMENT_SURVIVAL_MISMATCH")

	# --- Taxas por minuto ---
	if survival_ok:
		var window_min := maxf(survival, RATE_MIN_WINDOW_SEC) / 60.0
		if kills_ok:
			var kpm := float(kills) / window_min
			if kpm > KILLS_PER_MIN_CRITICAL:
				_add_flag(flags, "KILLS_PER_MIN_EXCEEDED")
			elif kpm > KILLS_PER_MIN_ALERT:
				_add_flag(flags, "KILLS_PER_MIN_HIGH")
		if values.has("damage_dealt") and float(values["damage_dealt"]) >= 0.0:
			var dpm := float(values["damage_dealt"]) / window_min
			if dpm > DAMAGE_PER_MIN_CRITICAL:
				_add_flag(flags, "DAMAGE_PER_MIN_EXCEEDED")
			elif dpm > DAMAGE_PER_MIN_ALERT:
				_add_flag(flags, "DAMAGE_PER_MIN_HIGH")

	# --- Dano × abates ---
	if kills_ok and values.has("damage_dealt") and float(values["damage_dealt"]) >= 0.0:
		var damage := float(values["damage_dealt"])
		if kills >= 2 and damage <= 0.0:
			_add_flag(flags, "DAMAGE_ZERO_WITH_MULTIPLE_KILLS")
		elif kills >= DAMAGE_PER_KILL_ALERT_MIN_KILLS and damage < float(kills) * MIN_AVG_DAMAGE_PER_KILL_ALERT:
			# Margem para finalizações / kill-steals: apenas alerta, nunca invalida sozinho.
			_add_flag(flags, "DAMAGE_TOO_LOW_FOR_KILLS")

	# --- Tempestade / Safe Zone ---
	var has_storm_time := values.has("time_in_storm_sec") and float(values["time_in_storm_sec"]) >= 0.0
	var has_storm_damage := values.has("storm_damage_taken") and float(values["storm_damage_taken"]) >= 0.0
	if has_storm_time:
		var storm_time := float(values["time_in_storm_sec"])
		if survival_ok and storm_time > survival + TIME_EPSILON_SEC:
			_add_flag(flags, "STORM_TIME_EXCEEDS_SURVIVAL")
		if has_storm_damage:
			var storm_damage := float(values["storm_damage_taken"])
			if storm_time <= TIME_EPSILON_SEC and storm_damage > 0.0:
				_add_flag(flags, "STORM_DAMAGE_WITHOUT_STORM_TIME")
			if storm_damage > storm_time * STORM_MAX_DPS * STORM_DAMAGE_TOLERANCE + STORM_MAX_DPS:
				_add_flag(flags, "STORM_DAMAGE_EXCEEDS_MAX")
			elif storm_time >= STORM_ZERO_DAMAGE_MIN_TIME_SEC and storm_damage <= 0.0:
				# Muito tempo fora da zona sem dano: possível imunidade/cura infinita na tempestade.
				_add_flag(flags, "STORM_DAMAGE_INCOHERENT")
	elif has_storm_damage and float(values["storm_damage_taken"]) > 0.0:
		_add_flag(flags, "STORM_DAMAGE_WITHOUT_STORM_TIME")

	# --- Headshots (headshots = abates com tiro na cabeça) ---
	if kills_ok and values.has("headshots") and float(values["headshots"]) > float(kills):
		_add_flag(flags, "HEADSHOTS_EXCEED_KILLS")

	# --- Consolidação ---
	var risk := 0
	var valid := true
	for flag: String in flags:
		risk += int(FLAG_WEIGHTS.get(flag, 10))
		if flag in CRITICAL_FLAGS:
			valid = false
	risk = clampi(risk, 0, 100)
	if not valid:
		risk = maxi(risk, RISK_QUARANTINE_THRESHOLD)

	var typed_flags: Array[String] = []
	typed_flags.assign(flags)
	return {
		"valid": valid,
		"flags": typed_flags,
		"risk_score": risk,
		"payload_hash": payload_hash,
	}


## Decisão sugerida a partir do retorno: "approve", "telemetry" ou "quarantine".
static func decision_for(result: Dictionary) -> String:
	var risk := int(result.get("risk_score", 100))
	if not bool(result.get("valid", false)) or risk >= RISK_QUARANTINE_THRESHOLD:
		return "quarantine"
	if risk >= 25:
		return "telemetry"
	return "approve"


# --------------------------------------------------------------------------------------
# Hash determinístico
# --------------------------------------------------------------------------------------

## SHA-256 (hex, 64 caracteres) da serialização canônica do relatório.
func compute_payload_hash(report: Dictionary) -> String:
	var canonical := SCHEMA_VERSION + "|" + canonical_serialize(report)
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(canonical.to_utf8_buffer())
	return ctx.finish().hex_encode()


## Serialização canônica: chaves ordenadas, números normalizados (1 == 1.0), strings com escape.
static func canonical_serialize(value: Variant) -> String:
	match typeof(value):
		TYPE_NIL:
			return "null"
		TYPE_BOOL:
			return "true" if bool(value) else "false"
		TYPE_INT:
			return "n:" + str(int(value))
		TYPE_FLOAT:
			return "n:" + _canonical_number(float(value))
		TYPE_STRING, TYPE_STRING_NAME:
			return JSON.stringify(str(value))
		TYPE_ARRAY:
			var parts: PackedStringArray = []
			for item: Variant in value:
				parts.append(canonical_serialize(item))
			return "[" + ",".join(parts) + "]"
		TYPE_DICTIONARY:
			var dict: Dictionary = value
			var keys: Array = dict.keys()
			keys.sort_custom(func(a: Variant, b: Variant) -> bool: return _key_string(a) < _key_string(b))
			var parts: PackedStringArray = []
			for key: Variant in keys:
				parts.append(JSON.stringify(_key_string(key)) + ":" + canonical_serialize(dict[key]))
			return "{" + ",".join(parts) + "}"
		_:
			# Tipos não esperados (Vector, etc.) são serializados pela representação textual estável.
			return JSON.stringify(var_to_str(value))


static func _canonical_number(number: float) -> String:
	if is_nan(number):
		return "nan"
	if is_inf(number):
		return "inf" if number > 0.0 else "-inf"
	if number == 0.0:
		return "0"
	if number == floorf(number) and absf(number) < 9.007199254740992e15:
		return str(int(number))
	# 17 dígitos significativos representam um double de forma única e estável.
	return String.num(number, 17).rstrip("0").rstrip(".")


static func _key_string(key: Variant) -> String:
	if key is float:
		return "n:" + _canonical_number(float(key))
	if key is int:
		return "n:" + str(int(key))
	return str(key)


# --------------------------------------------------------------------------------------
# Utilidades
# --------------------------------------------------------------------------------------

static func _add_flag(flags: Array[String], flag: String) -> void:
	if not flags.has(flag):
		flags.append(flag)


static func _pick(report: Dictionary, aliases: Array) -> Variant:
	for alias: Variant in aliases:
		if report.has(alias) and report[alias] != null:
			return report[alias]
	return null


static func _to_id(value: Variant) -> Variant:
	if value is String or value is StringName:
		var s := str(value).strip_edges()
		return s if not s.is_empty() else null
	if value is int:
		return str(int(value))
	return null


static func _to_number(value: Variant) -> Variant:
	if value is int:
		return int(value)
	if value is float:
		return float(value)
	if value is String or value is StringName:
		var s := str(value).strip_edges()
		if s.is_valid_int():
			return s.to_int()
		if s.is_valid_float():
			return s.to_float()
	return null
