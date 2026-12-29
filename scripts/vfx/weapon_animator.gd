class_name WeaponAnimator
extends Node3D
## Micro-animações das armas do Neo Royale (ar_neo, smg_viper, shotgun_titan, sniper_nova, pistol_pulse).
## - Controla os sub-nós "Magazine", "Bolt", "Slide", "Pump" e "MuzzlePoint" quando existirem no GLB,
##   com perfis calibrados por arma e fallback seguro quando algum sub-nó (ou a arma inteira,
##   como nos GLBs v1 de malha única) não existir: o movimento é aplicado no nó raiz da arma.
## - play_fire(): recuo seco com retorno elástico, recuo do Bolt/Slide, ciclo de Pump na shotgun
##   e flash de disparo estilizado leve no MuzzlePoint (estrela de planos cruzados aditiva,
##   unshaded, fade rápido, sem luzes dinâmicas).
## - play_reload(): retirada do Magazine, inclinação tática da arma, encaixe com "snap" e puxada
##   do Bolt/Slide (ou ciclo de Pump na shotgun).
## - play_inspect(): rotação/inclinação suave de inspeção.
## - Pulso sutil contínuo nos trilhos emissivos (materiais duplicados só quando necessário).
## Uso: adicione como filho da arma (auto-detecção) ou chame bind_weapon(weapon_root, weapon_type).
## Convenção dos modelos: cano aponta para -Z, topo em +Y. Compatível com Godot 4.x (4.8).

signal fired(weapon_type: String)
signal reload_finished(weapon_type: String)
signal inspect_finished

const WEAPON_TYPES: Array[String] = ["ar_neo", "smg_viper", "shotgun_titan", "sniper_nova", "pistol_pulse"]
const FX_META := &"weapon_anim_fx"

## Perfis por arma (distâncias em metros, tempos em segundos, ângulos em graus).
const PROFILES := {
	"ar_neo": {
		"recoil_back": 0.045, "recoil_up_deg": 3.2, "fire_time": 0.16,
		"bolt_travel": 0.045, "bolt_time": 0.09,
		"reload_time": 1.9, "mag_drop": 0.16, "tilt_deg": 14.0, "roll_deg": 22.0,
		"flash_size": 0.16, "flash_time": 0.055, "flash_color": Color(1.0, 0.86, 0.55),
	},
	"smg_viper": {
		"recoil_back": 0.028, "recoil_up_deg": 2.0, "fire_time": 0.11,
		"bolt_travel": 0.032, "bolt_time": 0.06,
		"reload_time": 1.6, "mag_drop": 0.14, "tilt_deg": 12.0, "roll_deg": 26.0,
		"flash_size": 0.12, "flash_time": 0.045, "flash_color": Color(0.75, 1.0, 0.85),
	},
	"shotgun_titan": {
		"recoil_back": 0.085, "recoil_up_deg": 6.5, "fire_time": 0.28,
		"bolt_travel": 0.0, "bolt_time": 0.0,
		"pump_travel": 0.11, "pump_time": 0.42,
		"reload_time": 2.3, "mag_drop": 0.0, "tilt_deg": 10.0, "roll_deg": 30.0,
		"flash_size": 0.24, "flash_time": 0.07, "flash_color": Color(1.0, 0.72, 0.38),
	},
	"sniper_nova": {
		"recoil_back": 0.11, "recoil_up_deg": 7.0, "fire_time": 0.36,
		"bolt_travel": 0.07, "bolt_time": 0.22,
		"reload_time": 2.6, "mag_drop": 0.15, "tilt_deg": 12.0, "roll_deg": 18.0,
		"flash_size": 0.22, "flash_time": 0.065, "flash_color": Color(0.7, 0.95, 1.0),
	},
	"pistol_pulse": {
		"recoil_back": 0.035, "recoil_up_deg": 5.0, "fire_time": 0.14,
		"bolt_travel": 0.038, "bolt_time": 0.08,
		"reload_time": 1.4, "mag_drop": 0.13, "tilt_deg": 16.0, "roll_deg": 24.0,
		"flash_size": 0.11, "flash_time": 0.045, "flash_color": Color(0.65, 0.9, 1.0),
	},
}

@export var weapon_path: NodePath
@export var auto_bind_parent: bool = true
@export var weapon_type: String = ""
@export var emissive_pulse_enabled: bool = true
@export var emissive_pulse_speed: float = 2.4
@export var emissive_pulse_amount: float = 0.28 ## variação relativa da energia emissiva
@export var inspect_duration: float = 1.6

var _weapon: Node3D = null
var _type: String = "ar_neo"
var _magazine: Node3D = null
var _bolt: Node3D = null
var _slide: Node3D = null
var _pump: Node3D = null
var _muzzle: Node3D = null

var _base := {} ## Node3D -> {pos, rot, scale}
var _muzzle_local: Vector3 = Vector3(0.0, 0.04, -0.4) ## no espaço da arma, usado sem MuzzlePoint

# offsets compostos (aplicados sobre a pose base a cada frame)
var _off_pos: Vector3 = Vector3.ZERO
var _off_rot: Vector3 = Vector3.ZERO

var _fire_t: float = -1.0
var _mech_t: float = -1.0 ## tempo do ciclo Bolt/Slide/Pump após o disparo
var _fire_strength: float = 0.0
var _reload_t: float = -1.0
var _inspect_t: float = -1.0
var _flash_t: float = -1.0
var _flash_seed: float = 0.0
var _pulse_time: float = 0.0

var _flash_root: Node3D = null
var _flash_mats: Array[StandardMaterial3D] = []
var _flash_core: MeshInstance3D = null

var _emissive_entries: Array[Dictionary] = [] ## {mesh, surface, original, material, base_energy}


func _ready() -> void:
	if weapon_path != NodePath():
		var n := get_node_or_null(weapon_path) as Node3D
		if n != null:
			bind_weapon(n, weapon_type)
	elif _weapon == null and auto_bind_parent:
		var p := get_parent() as Node3D
		if p != null and p != self:
			bind_weapon(p, weapon_type)
	set_process(true)


func _exit_tree() -> void:
	_restore_emissive_materials()


## Vincula a arma. weapon_type vazio = detecta pelo nome do nó/arquivo.
func bind_weapon(weapon_root: Node3D, p_weapon_type: String = "") -> void:
	if weapon_root == null:
		return
	_restore_all_poses()
	_restore_emissive_materials()
	_weapon = weapon_root
	_type = _normalize_type(p_weapon_type if p_weapon_type != "" else _detect_type(weapon_root))
	_magazine = _find_part(["magazine", "mag_", "_mag", "clip"])
	_bolt = _find_part(["bolt", "ferrolho"])
	_slide = _find_part(["slide", "ferrolho_slide"])
	_pump = _find_part(["pump", "forend", "guarda_mao", "guardamao"])
	_muzzle = _find_part(["muzzlepoint", "muzzle_point", "muzzle"])
	_base.clear()
	for n in [_weapon, _magazine, _bolt, _slide, _pump]:
		if n != null and not _base.has(n):
			_base[n] = {"pos": n.position, "rot": n.rotation, "scale": n.scale}
	_estimate_muzzle()
	_build_flash()
	_setup_emissive_pulse()
	_fire_t = -1.0
	_mech_t = -1.0
	_reload_t = -1.0
	_inspect_t = -1.0
	_flash_t = -1.0


func get_weapon_type() -> String:
	return _type


func get_weapon_root() -> Node3D:
	return _weapon


## Diagnóstico: quais sub-nós foram encontrados (false = fallback ativo para aquela parte).
func get_bound_parts() -> Dictionary:
	return {
		"Magazine": _magazine != null,
		"Bolt": _bolt != null,
		"Slide": _slide != null,
		"Pump": _pump != null,
		"MuzzlePoint": _muzzle != null,
	}


func is_reloading() -> bool:
	return _reload_t >= 0.0


func is_inspecting() -> bool:
	return _inspect_t >= 0.0


## Disparo: recuo seco + retorno elástico, ciclo de Bolt/Slide/Pump e flash no cano.
func play_fire(p_weapon_type: String = "") -> void:
	_ensure_bound(p_weapon_type)
	if _weapon == null:
		return
	_fire_t = 0.0
	_fire_strength = 1.0
	_mech_t = 0.0
	_flash_t = 0.0
	_flash_seed = randf() * TAU
	fired.emit(_type)


## Recarga: retira o Magazine, inclina a arma, encaixa com snap e puxa Bolt/Slide (Pump na shotgun).
func play_reload(p_weapon_type: String = "") -> void:
	_ensure_bound(p_weapon_type)
	if _weapon == null:
		return
	_reload_t = 0.0


## Inspeção: gira e inclina a arma suavemente mostrando os dois lados.
func play_inspect() -> void:
	_ensure_bound("")
	if _weapon == null:
		return
	_inspect_t = 0.0


## Interrompe tudo e restaura as poses originais.
func reset() -> void:
	_fire_t = -1.0
	_mech_t = -1.0
	_reload_t = -1.0
	_inspect_t = -1.0
	_flash_t = -1.0
	_restore_all_poses()
	if _flash_root != null and is_instance_valid(_flash_root):
		_flash_root.visible = false


# ----------------------------------------------------------------------------------------------
# Loop
# ----------------------------------------------------------------------------------------------
func _process(delta: float) -> void:
	if _weapon == null or not is_instance_valid(_weapon):
		return
	var prof: Dictionary = PROFILES[_type]
	_off_pos = Vector3.ZERO
	_off_rot = Vector3.ZERO
	var bolt_back := 0.0
	var slide_back := 0.0
	var pump_back := 0.0
	var mag_offset := Vector3.ZERO
	var mag_visible := true

	# --- Disparo ---
	if _fire_t >= 0.0:
		_fire_t += delta
		var ft: float = float(prof["fire_time"])
		var u := _fire_t / ft
		if u >= 1.0:
			_fire_t = -1.0
		else:
			# recuo seco: sobe quase instantâneo (8% do tempo) e volta com mola amortecida
			var k: float
			if u < 0.08:
				k = u / 0.08
			else:
				var v := (u - 0.08) / 0.92
				k = exp(-5.5 * v) * cos(v * PI * 1.35)
			_off_pos.z += float(prof["recoil_back"]) * k * _fire_strength
			_off_pos.y += float(prof["recoil_back"]) * 0.12 * k
			_off_rot.x += deg_to_rad(float(prof["recoil_up_deg"])) * k * _fire_strength
			_off_rot.z += deg_to_rad(float(prof["recoil_up_deg"]) * 0.18) * sin(u * PI * 2.0) * (1.0 - u)
	# --- Ciclo mecânico pós-disparo (Bolt/Slide, ou Pump na shotgun) ---
	if _mech_t >= 0.0:
		_mech_t += delta
		var bt: float = float(prof.get("bolt_time", 0.0))
		if bt > 0.0:
			var bu := _mech_t / bt
			if bu < 1.0:
				var cyc := sin(bu * PI)
				bolt_back = maxf(bolt_back, cyc)
				slide_back = maxf(slide_back, cyc)
		if _type == "shotgun_titan":
			# Pump começa depois do recuo e completa o ciclo mesmo após o retorno da arma
			var pt: float = float(prof.get("pump_time", 0.4))
			var pu := (_mech_t - float(prof["fire_time"]) * 0.45) / pt
			if pu >= 0.0 and pu < 1.0:
				pump_back = maxf(pump_back, sin(pu * PI))
		var total := maxf(bt, (float(prof["fire_time"]) * 0.45 + float(prof.get("pump_time", 0.0))) if _type == "shotgun_titan" else 0.0)
		if _mech_t >= total:
			_mech_t = -1.0

	# --- Recarga ---
	if _reload_t >= 0.0:
		_reload_t += delta
		var rt: float = float(prof["reload_time"])
		var u := _reload_t / rt
		if u >= 1.0:
			_reload_t = -1.0
			reload_finished.emit(_type)
		else:
			# Inclinação tática: entra (0-0.18), segura, volta (0.86-1)
			var tilt_in := _smooth(clampf(u / 0.18, 0.0, 1.0))
			var tilt_out := 1.0 - _smooth(clampf((u - 0.86) / 0.14, 0.0, 1.0))
			var tilt := tilt_in * tilt_out
			_off_rot.z += deg_to_rad(float(prof["roll_deg"])) * tilt
			_off_rot.x += deg_to_rad(float(prof["tilt_deg"]) * 0.35) * tilt
			_off_rot.y += deg_to_rad(-8.0) * tilt
			_off_pos.y += -0.015 * tilt

			var drop: float = float(prof["mag_drop"])
			if _type == "shotgun_titan":
				# Shotgun: sem magazine; leve bombeada de cartuchos + ciclo de pump no final
				_off_rot.x += deg_to_rad(6.0) * sin(clampf((u - 0.2) / 0.5, 0.0, 1.0) * PI * 3.0) * 0.25 * tilt
			else:
				# Magazine: sai (0.18-0.42), fica fora, volta (0.55-0.74) com snap
				if u < 0.18:
					pass
				elif u < 0.42:
					var m := _smooth((u - 0.18) / 0.24)
					mag_offset.y -= drop * m
					mag_offset.z += drop * 0.15 * m
				elif u < 0.55:
					mag_offset.y -= drop
					mag_visible = false
				elif u < 0.74:
					var m2 := (u - 0.55) / 0.19
					mag_visible = true
					# entra rápido e passa um pouco (snap)
					var e := 1.0 - pow(1.0 - m2, 3.0)
					mag_offset.y -= drop * (1.0 - e)
				elif u < 0.82:
					var s := (u - 0.74) / 0.08
					mag_offset.y += drop * 0.06 * sin(s * PI) # pequeno "click" de encaixe
					_off_pos.y += 0.006 * sin(s * PI)
					_off_rot.x += deg_to_rad(-1.5) * sin(s * PI)
			# Puxada final do Bolt/Slide (0.80-0.98) ou Pump na shotgun
			if u >= 0.80 and u < 0.99:
				var b := sin((u - 0.80) / 0.19 * PI)
				if _type == "shotgun_titan":
					pump_back = maxf(pump_back, b)
				else:
					bolt_back = maxf(bolt_back, b)
					slide_back = maxf(slide_back, b)
				_off_pos.z += float(prof["recoil_back"]) * 0.25 * b

	# --- Inspeção ---
	if _inspect_t >= 0.0:
		_inspect_t += delta
		var u := _inspect_t / maxf(inspect_duration, 0.1)
		if u >= 1.0:
			_inspect_t = -1.0
			inspect_finished.emit()
		else:
			var env := sin(u * PI) # envelope suave 0 -> 1 -> 0
			env = _smooth(env)
			_off_rot.y += deg_to_rad(38.0) * sin(u * TAU) * env
			_off_rot.x += deg_to_rad(10.0) * sin(u * PI) * env
			_off_rot.z += deg_to_rad(-12.0) * sin(u * TAU * 0.5) * env
			_off_pos.y += 0.02 * env

	_apply_root_offsets()
	_apply_part(_bolt, Vector3(0.0, 0.0, float(prof.get("bolt_travel", 0.0)) * bolt_back), Vector3.ZERO, true)
	_apply_part(_slide, Vector3(0.0, 0.0, float(prof.get("bolt_travel", 0.0)) * slide_back), Vector3.ZERO, true)
	_apply_part(_pump, Vector3(0.0, 0.0, float(prof.get("pump_travel", 0.0)) * pump_back), Vector3.ZERO, true)
	if _magazine != null:
		_apply_part(_magazine, mag_offset, Vector3.ZERO, mag_visible)

	_update_flash(delta)
	_update_emissive_pulse(delta)


func _apply_root_offsets() -> void:
	if not _base.has(_weapon):
		return
	var b: Dictionary = _base[_weapon]
	var bp: Vector3 = b["pos"]
	var br: Vector3 = b["rot"]
	_weapon.position = bp + _off_pos
	_weapon.rotation = br + _off_rot


func _apply_part(part: Node3D, offset: Vector3, rot_offset: Vector3, vis: bool) -> void:
	if part == null or not is_instance_valid(part) or not _base.has(part):
		return
	var b: Dictionary = _base[part]
	part.position = (b["pos"] as Vector3) + offset
	part.rotation = (b["rot"] as Vector3) + rot_offset
	if part.visible != vis:
		part.visible = vis


func _restore_all_poses() -> void:
	for n in _base.keys():
		var node := n as Node3D
		if node == null or not is_instance_valid(node):
			continue
		var b: Dictionary = _base[n]
		node.position = b["pos"]
		node.rotation = b["rot"]
		node.scale = b["scale"]
		node.visible = true


# ----------------------------------------------------------------------------------------------
# Flash de disparo
# ----------------------------------------------------------------------------------------------
func _build_flash() -> void:
	if _flash_root != null and is_instance_valid(_flash_root):
		# remove_child antes do queue_free libera o nome "MuzzleFlashFX" imediatamente
		var old_parent := _flash_root.get_parent()
		if old_parent != null:
			old_parent.remove_child(_flash_root)
		_flash_root.queue_free()
	_flash_mats.clear()
	_flash_root = Node3D.new()

	_flash_root.set_meta(FX_META, true)
	_flash_root.visible = false
	if _muzzle != null:
		_muzzle.add_child(_flash_root)
		_flash_root.transform = Transform3D.IDENTITY
	elif _weapon != null:
		_weapon.add_child(_flash_root)
		_flash_root.position = _muzzle_local
	_flash_root.name = "MuzzleFlashFX"

	var prof: Dictionary = PROFILES[_type]
	var size: float = float(prof["flash_size"])
	var col: Color = prof["flash_color"]
	# Estrela: 3 planos cruzados ao longo do eixo do cano (Z) + 1 plano frontal
	for i in 3:
		var q := MeshInstance3D.new()
		q.name = "FlashStar%d" % i
		q.set_meta(FX_META, true)
		var quad := QuadMesh.new()
		quad.size = Vector2(size * 0.55, size * 1.6)
		var m := _make_flash_material(col)
		quad.material = m
		_flash_mats.append(m)
		q.mesh = quad
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# QuadMesh fica no plano XY; gira para ficar ao longo de Z
		q.rotation = Vector3(deg_to_rad(90.0), 0.0, deg_to_rad(60.0 * float(i)))
		q.position = Vector3(0.0, 0.0, -size * 0.7)
		_flash_root.add_child(q)
	_flash_core = MeshInstance3D.new()
	_flash_core.name = "FlashCore"
	_flash_core.set_meta(FX_META, true)
	var core := QuadMesh.new()
	core.size = Vector2(size * 1.1, size * 1.1)
	var cm := _make_flash_material(Color(1.0, 0.98, 0.9))
	core.material = cm
	_flash_mats.append(cm)
	_flash_core.mesh = core
	_flash_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flash_core.position = Vector3(0.0, 0.0, -size * 0.15)
	_flash_root.add_child(_flash_core)


func _make_flash_material(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(col.r, col.g, col.b, 0.0)
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = 2.0
	m.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	return m


func _update_flash(delta: float) -> void:
	if _flash_root == null or not is_instance_valid(_flash_root):
		return
	if _flash_t < 0.0:
		if _flash_root.visible:
			_flash_root.visible = false
		return
	_flash_t += delta
	var prof: Dictionary = PROFILES[_type]
	var dur: float = float(prof["flash_time"])
	var u := _flash_t / dur
	if u >= 1.0:
		_flash_t = -1.0
		_flash_root.visible = false
		return
	_flash_root.visible = true
	var a := pow(1.0 - u, 1.6)
	for m in _flash_mats:
		m.albedo_color.a = 0.9 * a
	var s := lerpf(0.7, 1.25, u) * randf_range(0.92, 1.08)
	_flash_root.scale = Vector3.ONE * s
	_flash_root.rotation.z = _flash_seed + u * 0.8


# ----------------------------------------------------------------------------------------------
# Pulso emissivo
# ----------------------------------------------------------------------------------------------
func _setup_emissive_pulse() -> void:
	_emissive_entries.clear()
	if _weapon == null or not emissive_pulse_enabled:
		return
	var stack: Array[Node] = [_weapon]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			if not c.has_meta(FX_META):
				stack.append(c)
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null or mi.has_meta(FX_META):
			continue
		for s in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(s) as StandardMaterial3D
			if mat == null or not mat.emission_enabled:
				continue
			var e := mat.emission
			if e.r + e.g + e.b < 0.05:
				continue
			# Duplica apenas se o material for compartilhado/salvo em recurso (não polui o global)
			var owned := mat
			if mat.resource_path != "" or mat.resource_local_to_scene == false:
				owned = mat.duplicate() as StandardMaterial3D
				mi.set_surface_override_material(s, owned)
			_emissive_entries.append({
				"mesh": mi, "surface": s, "original": mat, "material": owned,
				"base_energy": owned.emission_energy_multiplier,
				"overridden": owned != mat,
			})


func _update_emissive_pulse(delta: float) -> void:
	if _emissive_entries.is_empty():
		return
	_pulse_time += delta
	var wave := sin(_pulse_time * emissive_pulse_speed)
	# leve "batida" extra logo após disparar
	var kick := 0.0
	if _fire_t >= 0.0:
		kick = 0.35
	for entry in _emissive_entries:
		var m := entry["material"] as StandardMaterial3D
		if m == null:
			continue
		var base_e: float = entry["base_energy"]
		m.emission_energy_multiplier = base_e * (1.0 + emissive_pulse_amount * wave + kick)


func _restore_emissive_materials() -> void:
	for entry in _emissive_entries:
		var m := entry["material"] as StandardMaterial3D
		if m != null:
			m.emission_energy_multiplier = entry["base_energy"]
		var mi := entry["mesh"] as MeshInstance3D
		if mi != null and is_instance_valid(mi) and bool(entry["overridden"]):
			var s: int = entry["surface"]
			if mi.get_surface_override_material(s) == m:
				mi.set_surface_override_material(s, null)
	_emissive_entries.clear()


func get_emissive_surface_count() -> int:
	return _emissive_entries.size()


# ----------------------------------------------------------------------------------------------
# Utilidades
# ----------------------------------------------------------------------------------------------
func _ensure_bound(p_weapon_type: String) -> void:
	if _weapon == null or not is_instance_valid(_weapon):
		var p := get_parent() as Node3D
		if p != null:
			bind_weapon(p, p_weapon_type)
		return
	if p_weapon_type != "":
		var nt := _normalize_type(p_weapon_type)
		if nt != _type:
			_type = nt
			_build_flash()


func _normalize_type(t: String) -> String:
	var s := t.to_lower().strip_edges()
	for w in WEAPON_TYPES:
		if s == w:
			return w
	for w in WEAPON_TYPES:
		var key := w.split("_")[0]
		if s.contains(w) or s.contains(key):
			return w
	if s.contains("shotgun") or s.contains("titan"):
		return "shotgun_titan"
	if s.contains("sniper") or s.contains("nova"):
		return "sniper_nova"
	if s.contains("smg") or s.contains("viper"):
		return "smg_viper"
	if s.contains("pistol") or s.contains("pulse"):
		return "pistol_pulse"
	return "ar_neo"


func _detect_type(root: Node3D) -> String:
	var names := String(root.name)
	if root.scene_file_path != "":
		names += " " + root.scene_file_path
	for c in root.get_children():
		names += " " + String(c.name)
	return names


func _find_part(hints: Array[String]) -> Node3D:
	if _weapon == null:
		return null
	for h in hints:
		var f := _find_name(_weapon, h)
		if f != null:
			return f
	return null


func _find_name(node: Node, hint: String) -> Node3D:
	for c in node.get_children():
		if c.has_meta(FX_META):
			continue
		var n3 := c as Node3D
		if n3 != null and String(c.name).to_lower().contains(hint):
			return n3
		var d := _find_name(c, hint)
		if d != null:
			return d
	return null


func _estimate_muzzle() -> void:
	if _weapon == null:
		return
	if _muzzle != null:
		return
	var aabb := AABB()
	var has := false
	var inv := _weapon.global_transform.affine_inverse() if _weapon.is_inside_tree() else Transform3D.IDENTITY
	var stack: Array[Node] = [_weapon]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			if not c.has_meta(FX_META):
				stack.append(c)
		var mi := n as MeshInstance3D
		if mi != null and mi.mesh != null and not mi.has_meta(FX_META):
			var xf := Transform3D.IDENTITY
			if mi.is_inside_tree() and _weapon.is_inside_tree():
				xf = inv * mi.global_transform
			var tb := xf * mi.get_aabb()
			aabb = tb if not has else aabb.merge(tb)
			has = true
	if not has:
		_muzzle_local = Vector3(0.0, 0.04, -0.42)
		return
	# Cano aponta para -Z: ponta = menor Z
	_muzzle_local = Vector3(aabb.get_center().x, aabb.position.y + aabb.size.y * 0.62, aabb.position.z)


func _smooth(t: float) -> float:
	var x := clampf(t, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)
