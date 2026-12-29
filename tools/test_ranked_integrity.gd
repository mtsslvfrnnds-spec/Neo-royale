extends SceneTree
## Testes unitários headless do RankedIntegrity (Neo Royale — Ranqueada).
## Execute com:
##   godot --headless --path /workspace/neo-royale-godot --script res://tools/test_ranked_integrity.gd

var _passed := 0
var _failed := 0
var _ri: Node


func _init() -> void:
	_ri = (load("res://scripts/autoload/ranked_integrity.gd") as GDScript).new()
	print("=== Testes RankedIntegrity ===")

	# ---------------- Partidas legítimas ----------------
	_legit("Legítima: vitória #1 realista", {
		"match_id": "m-001", "player_id": "p-jade", "placement": 1, "kills": 7,
		"damage_dealt": 1450.0, "survival_time_sec": 1180.0, "assists": 2, "headshots": 3,
		"storm_damage_taken": 12.0, "time_in_storm_sec": 4.0, "timestamp_unix": 1798480000,
	})
	_legit("Legítima: eliminação precoce #38 nos primeiros segundos, 0 abates", {
		"match_id": "m-002", "player_id": "p-kai", "placement": 38, "kills": 0,
		"damage_dealt": 35.0, "survival_time_sec": 14.0,
	})
	_legit("Legítima: meio de tabela #15, 3 abates com kill-steal de dano moderado", {
		"match_id": "m-003", "player_id": "p-rex", "placement": 15, "kills": 3,
		"damage_dealt": 210.0, "survival_time_sec": 640.0, "assists": 1,
	})
	_legit("Legítima: dano de tempestade coerente", {
		"match_id": "m-004", "player_id": "p-nova", "placement": 9, "kills": 2,
		"damage_dealt": 520.0, "survival_time_sec": 900.0,
		"storm_damage_taken": 46.0, "time_in_storm_sec": 11.0,
	})
	_legit("Legítima: vitória #1 sem abates (só alerta WINNER_WITH_ZERO_KILLS)", {
		"match_id": "m-005", "player_id": "p-luna", "placement": 1, "kills": 0,
		"damage_dealt": 80.0, "survival_time_sec": 1250.0,
	}, ["WINNER_WITH_ZERO_KILLS"])
	_legit("Legítima: aliases e strings numéricas, players_total omitido (default 40)", {
		"matchId": "m-006", "user_id": 4242, "place": "12", "eliminations": "4",
		"damage": "760", "survival_time": "820",
	})
	_legit("Legítima: troca de abates simultânea, #40 com 1 abate (margem de crédito)", {
		"match_id": "m-007", "player_id": "p-trade", "placement": 40, "kills": 1,
		"damage_dealt": 110.0, "survival_time_sec": 25.0,
	})

	# ---------------- Partidas fraudadas ----------------
	_fraud("Fraude: placement 0", _base({"placement": 0}), "PLACEMENT_OUT_OF_RANGE")
	_fraud("Fraude: placement 41", _base({"placement": 41}), "PLACEMENT_OUT_OF_RANGE")
	_fraud("Fraude: kills -1", _base({"kills": -1}), "KILLS_OUT_OF_RANGE")
	_fraud("Fraude: kills 40", _base({"kills": 40}), "KILLS_OUT_OF_RANGE")
	_fraud("Fraude: 39 abates sem ficar em #1", _base({"placement": 2, "kills": 39, "damage_dealt": 4200.0}), "KILLS_EXCEED_ELIMINATED_PLAYERS")
	_fraud("Fraude: 20 abates morrendo em #30", _base({"placement": 30, "kills": 20, "damage_dealt": 2200.0, "survival_time_sec": 400.0}), "KILLS_EXCEED_ELIMINATED_PLAYERS")
	_fraud("Fraude: muitos abates com dano 0", _base({"placement": 3, "kills": 8, "damage_dealt": 0.0}), "DAMAGE_ZERO_WITH_MULTIPLE_KILLS")
	_alert("Alerta: 6 abates com dano baixíssimo (kill-steal improvável)", _base({"placement": 3, "kills": 6, "damage_dealt": 40.0}), "DAMAGE_TOO_LOW_FOR_KILLS")
	_fraud("Fraude: dano negativo", _base({"damage_dealt": -50.0}), "NEGATIVE_DAMAGE")
	_fraud("Fraude: dano/min absurdo", _base({"placement": 5, "damage_dealt": 90000.0, "survival_time_sec": 600.0}), "DAMAGE_PER_MIN_EXCEEDED")
	_fraud("Fraude: abates/min absurdos", _base({"placement": 20, "kills": 15, "damage_dealt": 1600.0, "survival_time_sec": 45.0}), "KILLS_PER_MIN_EXCEEDED")
	_fraud("Fraude: #1 com sobrevivência de 5 s", _base({"placement": 1, "kills": 3, "survival_time_sec": 5.0}), "SURVIVAL_TIME_TOO_SHORT")
	_fraud("Fraude: #3 com sobrevivência de 20 s", _base({"placement": 3, "kills": 1, "survival_time_sec": 20.0}), "PLACEMENT_SURVIVAL_MISMATCH")
	_fraud("Fraude: tempo negativo", _base({"survival_time_sec": -10.0}), "NEGATIVE_SURVIVAL_TIME")
	_fraud("Fraude: tempo na tempestade maior que sobrevivência", _base({"time_in_storm_sec": 950.0, "storm_damage_taken": 300.0}), "STORM_TIME_EXCEEDS_SURVIVAL")
	_legit("Legítima: dano de tempestade na Fase 8 (18.0 HP/s)", _base({"time_in_storm_sec": 20.0, "storm_damage_taken": 360.0}))
	_fraud("Fraude: dano de tempestade impossível (35.0 HP/s)", _base({"time_in_storm_sec": 20.0, "storm_damage_taken": 700.0}), "STORM_DAMAGE_EXCEEDS_MAX")
	_fraud("Fraude: dano de tempestade acima do máximo possível", _base({"time_in_storm_sec": 5.0, "storm_damage_taken": 5000.0}), "STORM_DAMAGE_EXCEEDS_MAX")
	_fraud("Fraude: dano de tempestade sem tempo na tempestade", _base({"time_in_storm_sec": 0.0, "storm_damage_taken": 60.0}), "STORM_DAMAGE_WITHOUT_STORM_TIME")
	_alert("Alerta: 30 s na tempestade com dano 0 (imunidade/cura infinita)", _base({"time_in_storm_sec": 30.0, "storm_damage_taken": 0.0}), "STORM_DAMAGE_INCOHERENT")

	var missing := _base({})
	missing.erase("damage_dealt")
	missing.erase("player_id")
	_fraud("Fraude: campos obrigatórios ausentes", missing, "MISSING_REQUIRED_FIELDS")
	_fraud("Fraude: tipo inválido (placement texto)", _base({"placement": "primeiro"}), "INVALID_FIELD_TYPE")
	_fraud("Fraude: players_total inválido", _base({"players_total": 1}), "INVALID_PLAYERS_TOTAL")

	_legit("Legítima: formato do rank_system.gd (damage, survival_sec, total_players)", {
		"match_id": "m-008", "player_id": "p-rank", "placement": 6, "kills": 4,
		"damage": 690, "survival_sec": 880, "total_players": 40, "is_mvp": false,
	})

	# ---------------- Contrato de retorno ----------------
	var r: Dictionary = _ri.validate_match_report(_base({}))
	_check("Contrato: chaves exatas {valid, flags, risk_score, payload_hash}",
		r.size() == 4 and r.has("valid") and r.has("flags") and r.has("risk_score") and r.has("payload_hash"))
	_check("Contrato: tipos (bool, Array, int, String)",
		r["valid"] is bool and r["flags"] is Array and r["risk_score"] is int and r["payload_hash"] is String)
	var typed_ok := true
	for f: Variant in r["flags"]:
		if not (f is String):
			typed_ok = false
	_check("Contrato: flags contém apenas String", typed_ok)
	var worst: Dictionary = _ri.validate_match_report({"placement": 0, "kills": -1, "damage_dealt": -1})
	_check("Contrato: risk_score clampado em 100 (obtido %d)" % int(worst["risk_score"]), int(worst["risk_score"]) == 100)
	_check("Contrato: partida inválida tem risk_score >= 60", int(worst["risk_score"]) >= 60)
	var static_r: Dictionary = (load("res://scripts/autoload/ranked_integrity.gd") as GDScript).validate(_base({}))
	_check("Contrato: método estático validate() equivale ao de instância", static_r == r)

	# ---------------- Determinismo e integridade do hash ----------------
	var a := {}
	a["match_id"] = "m-hash"
	a["player_id"] = "p-1"
	a["placement"] = 4
	a["kills"] = 5
	a["damage_dealt"] = 830
	a["survival_time_sec"] = 1010.5
	a["storm"] = {"time_in_storm_sec": 6, "ticks": [1, 2, 3]}
	var b := {}
	b["storm"] = {"ticks": [1, 2, 3], "time_in_storm_sec": 6.0}
	b["survival_time_sec"] = 1010.5
	b["damage_dealt"] = 830.0
	b["kills"] = 5.0
	b["placement"] = 4
	b["player_id"] = "p-1"
	b["match_id"] = "m-hash"
	var ha: String = _ri.validate_match_report(a)["payload_hash"]
	var hb: String = _ri.validate_match_report(b)["payload_hash"]
	var hex := RegEx.create_from_string("^[0-9a-f]{64}$")
	_check("Hash: 64 caracteres hexadecimais (%s)" % ha, hex.search(ha) != null)
	_check("Hash: mesma partida com chaves em ordens diferentes (e int/float equivalentes) → mesmo hash", ha == hb)
	_check("Hash: repetição é estável", ha == String(_ri.validate_match_report(a)["payload_hash"]))

	var c := a.duplicate(true)
	c["kills"] = 6
	var hc: String = _ri.validate_match_report(c)["payload_hash"]
	_check("Hash: +1 abate altera o payload_hash", hc != ha)
	var d := a.duplicate(true)
	d["damage_dealt"] = 840
	var hd: String = _ri.validate_match_report(d)["payload_hash"]
	_check("Hash: +10 de dano altera o payload_hash", hd != ha)
	var e := a.duplicate(true)
	e["storm"]["ticks"] = [1, 3, 2]
	var he: String = _ri.validate_match_report(e)["payload_hash"]
	_check("Hash: alteração em campo aninhado/array altera o payload_hash", he != ha)
	var f2 := a.duplicate(true)
	f2["placement"] = 3
	_check("Hash: placement alterado altera o payload_hash", String(_ri.validate_match_report(f2)["payload_hash"]) != ha)

	# Vetor conhecido: garante SHA-256 real sobre a forma canônica.
	var known := {"b": 2, "a": 1}
	var expected := ("neo-royale-ranked-report/1|" + "{\"a\":n:1,\"b\":n:2}").sha256_text()
	_check("Hash: confere com SHA-256 da serialização canônica esperada", String(_ri.validate_match_report(known)["payload_hash"]) == expected)

	print("=== Resultado: %d passaram, %d falharam ===" % [_passed, _failed])
	_ri.free()
	quit(0 if _failed == 0 else 1)


func _base(overrides: Dictionary) -> Dictionary:
	var r := {
		"match_id": "m-base", "player_id": "p-base", "placement": 10, "kills": 3,
		"damage_dealt": 450.0, "survival_time_sec": 700.0,
	}
	for k: Variant in overrides:
		r[k] = overrides[k]
	return r


func _legit(name: String, report: Dictionary, expected_alerts: Array = []) -> void:
	var res: Dictionary = _ri.validate_match_report(report)
	var ok: bool = bool(res["valid"]) and int(res["risk_score"]) < 60
	for alert: Variant in expected_alerts:
		if not (res["flags"] as Array).has(alert):
			ok = false
	if expected_alerts.is_empty() and int(res["risk_score"]) >= 25:
		ok = false
	_check("%s → valid=%s risk=%d flags=%s" % [name, res["valid"], res["risk_score"], res["flags"]], ok)


func _fraud(name: String, report: Dictionary, flag: String) -> void:
	var res: Dictionary = _ri.validate_match_report(report)
	var ok: bool = not bool(res["valid"]) and (res["flags"] as Array).has(flag) and int(res["risk_score"]) >= 60
	_check("%s → valid=%s risk=%d flags=%s" % [name, res["valid"], res["risk_score"], res["flags"]], ok)


func _alert(name: String, report: Dictionary, flag: String) -> void:
	var res: Dictionary = _ri.validate_match_report(report)
	var ok: bool = (res["flags"] as Array).has(flag) and int(res["risk_score"]) > 0
	_check("%s → valid=%s risk=%d flags=%s" % [name, res["valid"], res["risk_score"], res["flags"]], ok)


func _check(name: String, ok: bool) -> void:
	if ok:
		_passed += 1
		print("[PASS] " + name)
	else:
		_failed += 1
		print("[FAIL] " + name)
