class_name JetpackThrusterVFX
extends Node3D
## Módulo reutilizável de animação e VFX do Jetpack Universal do Neo Royale.
##
## - 4 propulsores com fogo estilizado anime / Farlight 84 (shaders/thruster_flame.gdshader):
##   * Thruster_Main_L / Thruster_Main_R: cone externo de plasma (ciano #38BDF8 -> azul #2563EB)
##     com Mach diamonds, núcleo interno branco-quente (#FFFFFF), disco emissivo no bocal,
##     OmniLight3D pulsante e faíscas/energia em CPUParticles3D.
##   * Thruster_Aux_L / Thruster_Aux_R: chamas menores e mais ágeis, núcleo branco-ciano,
##     disco emissivo e faíscas leves; reforçam boost e dash.
## - Anéis de choque (shock rings) viajando pela pluma no boost/dash e anel expansivo de burst no dash.
## - Mini-asas Wing_L / Wing_R: relaxadas no idle, levemente abertas no boost, abertas e
##   inclinadas no dash, com reação lateral conforme a direção do dash.
## - Modos "idle", "boost" e "dash" com transições suaves em _process(delta).
##
## Convenção de espaço do jetpack: +Y para cima (ver abaixo a convenção de L/R e costas).
## Convenção do jetpack_universal.glb: Wing_L / Thruster_*_L ficam em +X, o lado de
## montagem (arnês) fica em +Z e as costas em -Z. Os propulsores expelem para -Y,
## levemente para trás (-Z); os auxiliares também para fora.
## Se um nó de propulsor real tiver rotação própria, ela é respeitada: o eixo local do nó
## mais próximo de "para baixo" (-Y do jetpack) é usado como direção de exaustão.
##
## Compatível com gl_compatibility, Mobile e Forward+ (somente CPUParticles3D).
##
## Uso:
##   var vfx := JetpackThrusterVFX.new()
##   add_child(vfx)
##   vfx.attach_to_jetpack(jetpack_root)
##   vfx.set_mode("boost")
##   vfx.trigger_dash_burst(Vector3(1, 0, -1))

enum Mode { IDLE, BOOST, DASH }

const FLAME_SHADER_PATH := "res://shaders/thruster_flame.gdshader"

const ANCHOR_MAIN_L := "Thruster_Main_L"
const ANCHOR_MAIN_R := "Thruster_Main_R"
const ANCHOR_AUX_L := "Thruster_Aux_L"
const ANCHOR_AUX_R := "Thruster_Aux_R"
const ANCHOR_WING_L := "Wing_L"
const ANCHOR_WING_R := "Wing_R"
const ANCHOR_NAMES: Array[String] = [
	ANCHOR_MAIN_L, ANCHOR_MAIN_R, ANCHOR_AUX_L, ANCHOR_AUX_R, ANCHOR_WING_L, ANCHOR_WING_R,
]

const RIG_PREFIX := "JetpackVFX_"
const FALLBACK_SUFFIX := "_JetpackVFXFallback"

const PARTICLE_SHADER_CODE := "shader_type spatial;\nrender_mode unshaded, cull_disabled, depth_draw_never, blend_add;\nuniform float softness : hint_range(0.5, 6.0) = 2.0;\nvoid fragment() {\n\tfloat r = length(UV - vec2(0.5)) * 2.0;\n\tfloat a = pow(clamp(1.0 - r, 0.0, 1.0), softness);\n\tALBEDO = COLOR.rgb;\n\tALPHA = COLOR.a * a;\n}\n"

const COLOR_CORE := Color(1.0, 1.0, 1.0)
const COLOR_CYAN := Color(0.2196, 0.7412, 0.9725) ## #38BDF8
const COLOR_PLASMA := Color(0.1451, 0.3882, 0.9216) ## #2563EB

@export_group("Anexação")
## Se true e o nó for filho direto do jetpack, chama attach_to_jetpack(get_parent()) no _ready().
@export var auto_attach_parent: bool = false
## Usa a rotação dos nós reais de propulsor para descobrir a direção de exaustão.
@export var respect_anchor_orientation: bool = true

@export_group("Fallbacks (espaço do jetpack, metros)")
@export var fallback_main_l: Vector3 = Vector3(0.1778, -0.1603, -0.1298)
@export var fallback_main_r: Vector3 = Vector3(-0.1778, -0.1603, -0.1298)
@export var fallback_aux_l: Vector3 = Vector3(0.1613, -0.1917, -0.1461)
@export var fallback_aux_r: Vector3 = Vector3(-0.1613, -0.1917, -0.1461)
@export var fallback_wing_l: Vector3 = Vector3(0.3169, 0.0946, -0.1039)
@export var fallback_wing_r: Vector3 = Vector3(-0.3169, 0.0946, -0.1039)

@export_group("Propulsores")
@export var main_nozzle_radius: float = 0.062
@export var aux_nozzle_radius: float = 0.040
## Comprimento base da chama principal (boost = ~1.0x, dash = ~1.35x).
@export var main_flame_length: float = 0.74
@export var aux_flame_length: float = 0.44
## Direção das costas do jetpack (para onde a exaustão inclina), no espaço do jetpack.
@export var backward_axis: Vector3 = Vector3(0.0, 0.0, -1.0)
## Inclinação da exaustão de -Y em direção às costas (graus). Usada em fallbacks e nós sem rotação.
@export var exhaust_back_tilt_deg: float = 6.0
## Inclinação dos propulsores principais para dentro (graus), só para fallbacks/nós sem rotação.
@export var main_inward_deg: float = 17.5
## Abertura lateral dos propulsores auxiliares (graus).
@export var aux_outward_deg: float = 36.6
@export var light_color: Color = Color(0.35, 0.85, 1.0)
@export var main_light_energy: float = 2.2
@export var aux_light_energy: float = 1.1
@export var enable_lights: bool = true

@export_group("Mini-asas")
## Eixo (espaço do jetpack) em torno do qual as asas se abrem para trás.
@export var wing_open_axis: Vector3 = Vector3(0.0, 1.0, 0.0)
@export var wing_open_boost_deg: float = 12.0
@export var wing_open_dash_deg: float = 32.0
## Eixo de inclinação/abertura vertical das asas.
@export var wing_tilt_axis: Vector3 = Vector3(1.0, 0.0, 0.0)
@export var wing_tilt_boost_deg: float = 4.0
@export var wing_tilt_dash_deg: float = 14.0
## Eixo da reação lateral (bank) no dash direcional.
@export var wing_bank_axis: Vector3 = Vector3(0.0, 0.0, 1.0)
@export var wing_bank_deg: float = 12.0
## Inverte o sentido de abertura (caso o modelo tenha asas espelhadas de outro jeito).
@export var wing_open_sign: float = 1.0

@export_group("Animação")
@export var mode_smoothing: float = 7.0
@export var wing_smoothing: float = 9.0
@export var dash_burst_duration: float = 0.42
@export var idle_pulse_speed: float = 2.4

# ---------------------------------------------------------------------------
# Estado
# ---------------------------------------------------------------------------

var _jetpack_root: Node3D = null
var _flame_shader: Shader = null
var _particle_shader: Shader = null

var _anchors: Dictionary = {} ## String -> Node3D
var _fallback_anchors: Array[Node3D] = []
var _rigs: Array[Node3D] = []
var _thrusters: Array[Dictionary] = []
var _wings: Array[Dictionary] = []

var _mode: Mode = Mode.IDLE
var _time: float = 0.0

# Níveis suavizados (0..1) de cada comportamento.
var _flame_main: float = 0.0
var _flame_aux: float = 0.0
var _glow: float = 0.0
var _shock: float = 0.0
var _wing_open: float = 0.0
var _wing_tilt: float = 0.0
var _bank: float = 0.0
var _bank_target: float = 0.0
var _burst: float = 0.0 ## envelope 1 -> 0 do burst de dash
var _dash_power: float = 0.0 ## intensidade extra sustentada enquanto em dash


func _ready() -> void:
	if auto_attach_parent and _jetpack_root == null:
		var parent := get_parent() as Node3D
		if parent != null:
			attach_to_jetpack(parent)


func _exit_tree() -> void:
	_restore_wings()


# ---------------------------------------------------------------------------
# API pública
# ---------------------------------------------------------------------------

## Localiza (ou cria fallbacks para) os 6 pontos do jetpack e monta todo o VFX.
## Pode ser chamada novamente: limpa a montagem anterior sem duplicar nós.
func attach_to_jetpack(jetpack_root: Node3D) -> void:
	_cleanup()
	if jetpack_root == null or not is_instance_valid(jetpack_root):
		push_warning("JetpackThrusterVFX.attach_to_jetpack: jetpack_root inválido.")
		return
	_jetpack_root = jetpack_root
	if _flame_shader == null and ResourceLoader.exists(FLAME_SHADER_PATH):
		_flame_shader = load(FLAME_SHADER_PATH) as Shader
	if _flame_shader == null:
		push_warning("JetpackThrusterVFX: shader %s não encontrado; usando material simples." % FLAME_SHADER_PATH)

	var ml := _resolve_anchor(ANCHOR_MAIN_L, fallback_main_l)
	var mr := _resolve_anchor(ANCHOR_MAIN_R, fallback_main_r)
	var al := _resolve_anchor(ANCHOR_AUX_L, fallback_aux_l)
	var ar := _resolve_anchor(ANCHOR_AUX_R, fallback_aux_r)
	var wl := _resolve_anchor(ANCHOR_WING_L, fallback_wing_l)
	var wr := _resolve_anchor(ANCHOR_WING_R, fallback_wing_r)

	_build_thruster(ml, true, _lateral_sign(ml, 1.0), 0.0)
	_build_thruster(mr, true, _lateral_sign(mr, -1.0), 2.3)
	_build_thruster(al, false, _lateral_sign(al, 1.0), 4.1)
	_build_thruster(ar, false, _lateral_sign(ar, -1.0), 5.6)
	_register_wing(wl, _lateral_sign(wl, 1.0))
	_register_wing(wr, _lateral_sign(wr, -1.0))

	_burst = 0.0
	_snap_to_mode()
	_apply_visuals()
	_apply_wings()


## Remove todo o VFX criado, apaga as âncoras de fallback e restaura a rotação original das asas.
func detach() -> void:
	_cleanup()


## Troca de modo: "idle", "boost" ou "dash" (case-insensitive).
func set_mode(mode_name: String) -> void:
	var key := mode_name.strip_edges().to_lower()
	match key:
		"idle":
			set_mode_enum(Mode.IDLE)
		"boost":
			set_mode_enum(Mode.BOOST)
		"dash":
			set_mode_enum(Mode.DASH)
		_:
			push_warning("JetpackThrusterVFX.set_mode: modo desconhecido '%s' (use idle, boost ou dash)." % mode_name)


func set_mode_enum(mode: Mode) -> void:
	_mode = mode
	if mode != Mode.DASH:
		_bank_target = 0.0


func get_mode() -> Mode:
	return _mode


func get_mode_name() -> String:
	match _mode:
		Mode.BOOST:
			return "boost"
		Mode.DASH:
			return "dash"
		_:
			return "idle"


## Dispara um pico de burst de dash (para frente/lateral). direction em espaço do jetpack;
## direction.x define a reação lateral das mini-asas. Vector3.ZERO = dash reto.
func trigger_dash_burst(direction: Vector3 = Vector3.ZERO) -> void:
	_mode = Mode.DASH
	_burst = 1.0
	if direction.length_squared() > 0.000001:
		var d := direction.normalized()
		_bank_target = clampf(d.x, -1.0, 1.0)
	else:
		_bank_target = 0.0
	for data: Dictionary in _thrusters:
		var burst_sparks := data.get("burst_sparks") as CPUParticles3D
		if burst_sparks != null and is_instance_valid(burst_sparks):
			burst_sparks.restart()
			burst_sparks.emitting = true
		if bool(data["is_main"]):
			var ring := data.get("burst_ring") as MeshInstance3D
			if ring != null and is_instance_valid(ring):
				ring.visible = true
	_flame_main = maxf(_flame_main, 1.0)
	_flame_aux = maxf(_flame_aux, 1.0)


## Retorna a âncora resolvida (nome exato, ex.: "Thruster_Main_L"), ou null.
func get_anchor(anchor_name: String) -> Node3D:
	var node: Variant = _anchors.get(anchor_name, null)
	if node is Node3D and is_instance_valid(node):
		return node as Node3D
	return null


## True se a âncora foi criada como fallback (nó original não existia).
func is_anchor_fallback(anchor_name: String) -> bool:
	var node := get_anchor(anchor_name)
	return node != null and _fallback_anchors.has(node)


func is_attached() -> bool:
	return _jetpack_root != null and is_instance_valid(_jetpack_root)


## Direção de exaustão atual de um propulsor, em espaço do jetpack.
func get_exhaust_direction(anchor_name: String) -> Vector3:
	for data: Dictionary in _thrusters:
		if String(data["anchor_name"]) == anchor_name:
			return data["exhaust_dir"]
	return Vector3.DOWN


# ---------------------------------------------------------------------------
# Processamento
# ---------------------------------------------------------------------------

func _process(delta: float) -> void:
	if _jetpack_root == null:
		return
	if not is_instance_valid(_jetpack_root):
		_cleanup()
		return
	_time += delta

	var k := 1.0 - exp(-mode_smoothing * delta)
	var kw := 1.0 - exp(-wing_smoothing * delta)

	_burst = maxf(0.0, _burst - delta / maxf(dash_burst_duration, 0.01))
	var dash_target := 1.0 if _mode == Mode.DASH else 0.0
	_dash_power = lerpf(_dash_power, dash_target, k)

	var t_main := 0.0
	var t_aux := 0.0
	var t_glow := 1.0
	var t_shock := 0.0
	var t_open := 0.0
	var t_tilt := 0.0
	match _mode:
		Mode.BOOST:
			t_main = 1.0
			t_aux = 0.85
			t_shock = 1.0
			t_open = 1.0
			t_tilt = 1.0
		Mode.DASH:
			t_main = 1.2
			t_aux = 1.15
			t_shock = 1.0
			t_open = 2.0
			t_tilt = 2.0
		_:
			pass

	# Pico do burst: chamas estouram além do nível de dash e voltam suavemente.
	var burst_peak := _burst * _burst
	t_main += burst_peak * 0.35
	t_aux += burst_peak * 0.45

	_flame_main = lerpf(_flame_main, t_main, k)
	_flame_aux = lerpf(_flame_aux, t_aux, k)
	_glow = lerpf(_glow, t_glow, k)
	_shock = lerpf(_shock, t_shock, k)
	_wing_open = lerpf(_wing_open, t_open, kw)
	_wing_tilt = lerpf(_wing_tilt, t_tilt, kw)
	var bank_goal := _bank_target if _mode == Mode.DASH else 0.0
	_bank = lerpf(_bank, bank_goal, kw)

	_apply_visuals()
	_apply_wings()


func _snap_to_mode() -> void:
	match _mode:
		Mode.BOOST:
			_flame_main = 1.0
			_flame_aux = 0.85
			_shock = 1.0
			_wing_open = 1.0
			_wing_tilt = 1.0
		Mode.DASH:
			_flame_main = 1.2
			_flame_aux = 1.15
			_shock = 1.0
			_wing_open = 2.0
			_wing_tilt = 2.0
		_:
			_flame_main = 0.0
			_flame_aux = 0.0
			_shock = 0.0
			_wing_open = 0.0
			_wing_tilt = 0.0
	_glow = 1.0


# ---------------------------------------------------------------------------
# Busca de âncoras
# ---------------------------------------------------------------------------

func _resolve_anchor(anchor_name: String, fallback_pos: Vector3) -> Node3D:
	var found := _find_anchor(_jetpack_root, anchor_name)
	if found == null:
		found = Node3D.new()
		found.name = anchor_name + FALLBACK_SUFFIX
		_jetpack_root.add_child(found)
		found.transform = Transform3D(Basis.IDENTITY, fallback_pos)
		_fallback_anchors.append(found)
	_anchors[anchor_name] = found
	return found


func _find_anchor(root: Node, anchor_name: String) -> Node3D:
	# 1) Nome exato (case-insensitive), em largura, incluindo a própria raiz.
	var exact := _search(root, anchor_name.to_lower(), true)
	if exact != null:
		return exact
	# 2) Nome parcial tolerante (ex.: "Empty_Thruster_Main_L.001", "thruster-main-l").
	return _search(root, _normalize(anchor_name), false)


func _search(root: Node, key: String, exact: bool) -> Node3D:
	var queue: Array[Node] = [root]
	while not queue.is_empty():
		var node: Node = queue.pop_front()
		for child in node.get_children():
			queue.append(child)
		if not (node is Node3D):
			continue
		var raw := String(node.name)
		if raw.ends_with(FALLBACK_SUFFIX) or raw.begins_with(RIG_PREFIX):
			continue
		var n := raw.to_lower()
		if exact:
			if n == key:
				return node as Node3D
		else:
			if _normalize(n).contains(key):
				return node as Node3D
	return null


func _normalize(s: String) -> String:
	return s.to_lower().replace("_", "").replace("-", "").replace(".", "").replace(" ", "")


# ---------------------------------------------------------------------------
# Orientação da exaustão
# ---------------------------------------------------------------------------

func _jetpack_dir_to_anchor_local(anchor: Node3D, dir_jp: Vector3) -> Vector3:
	var jp_basis := _jetpack_root.global_transform.basis.orthonormalized()
	var a_basis := anchor.global_transform.basis.orthonormalized()
	var world := jp_basis * dir_jp
	return (a_basis.inverse() * world).normalized()


func _compute_exhaust_local(anchor: Node3D, is_main: bool, side: float, is_fallback: bool) -> Vector3:
	var back := tan(deg_to_rad(exhaust_back_tilt_deg))
	var outward := 0.0
	if not is_main:
		outward = tan(deg_to_rad(aux_outward_deg)) * side
	elif main_inward_deg != 0.0:
		outward = -tan(deg_to_rad(main_inward_deg)) * side
	var back_dir := _safe_axis(backward_axis)
	var desired_jp := (Vector3(outward, -1.0, 0.0) + back_dir * back).normalized()
	var desired_local := _jetpack_dir_to_anchor_local(anchor, desired_jp)
	if is_fallback or not respect_anchor_orientation:
		return desired_local

	# Nó real: descobre qual eixo local aponta mais para baixo (-Y do jetpack).
	var down_local := _jetpack_dir_to_anchor_local(anchor, Vector3.DOWN)
	var axes: Array[Vector3] = [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]
	var best := Vector3.DOWN
	var best_dot := -2.0
	for ax: Vector3 in axes:
		var d := ax.dot(down_local)
		if d > best_dot:
			best_dot = d
			best = ax
	if best_dot < 0.55:
		# Nenhum eixo claramente para baixo: usa a direção padrão no espaço do jetpack.
		return desired_local
	if best.is_equal_approx(Vector3.DOWN):
		# O eixo -Y local é a exaustão. Se o nó está rotacionado (caso do jetpack_universal.glb,
		# cujos bocais já trazem a inclinação para trás/fora), respeita a orientação do modelador.
		var rel := _relative_basis_to_jetpack(anchor)
		if rel.is_equal_approx(Basis.IDENTITY):
			return desired_local
		return Vector3.DOWN
	# Outro eixo local foi apontado para baixo pelo modelador: ele É a direção de exaustão.
	return best


## Lado lateral (+1 = +X, -1 = -X) do nó no espaço do jetpack; usa o nome se estiver no centro.
func _lateral_sign(anchor: Node3D, default_side: float) -> float:
	var jp_inv := _jetpack_root.global_transform.affine_inverse()
	var local := jp_inv * anchor.global_position
	if absf(local.x) > 0.005:
		return signf(local.x)
	return default_side


func _relative_basis_to_jetpack(anchor: Node3D) -> Basis:
	var jp_basis := _jetpack_root.global_transform.basis.orthonormalized()
	var a_basis := anchor.global_transform.basis.orthonormalized()
	return (jp_basis.inverse() * a_basis).orthonormalized()


## Base com +Z alinhado a dir.
func _basis_from_z(dir: Vector3) -> Basis:
	var z := dir.normalized()
	var helper := Vector3.UP
	if absf(z.dot(helper)) > 0.98:
		helper = Vector3.BACK
	var x := helper.cross(z).normalized()
	var y := z.cross(x).normalized()
	return Basis(x, y, z)


# ---------------------------------------------------------------------------
# Construção dos propulsores
# ---------------------------------------------------------------------------

func _build_thruster(anchor: Node3D, is_main: bool, side: float, time_offset: float) -> void:
	var anchor_name := ""
	for key: Variant in _anchors.keys():
		if _anchors[key] == anchor:
			anchor_name = String(key)
	var is_fallback := _fallback_anchors.has(anchor)
	var exhaust_local := _compute_exhaust_local(anchor, is_main, side, is_fallback)

	var rig := Node3D.new()
	rig.name = RIG_PREFIX + ("Main" if is_main else "Aux") + ("L" if side < 0.0 else "R")
	anchor.add_child(rig)
	rig.transform = Transform3D(_basis_from_z(exhaust_local), Vector3.ZERO)
	_rigs.append(rig)

	var r := main_nozzle_radius if is_main else aux_nozzle_radius
	var base_len := main_flame_length if is_main else aux_flame_length
	var data: Dictionary = {
		"rig": rig,
		"anchor_name": anchor_name,
		"is_main": is_main,
		"side": side,
		"radius": r,
		"base_length": base_len,
		"time_offset": time_offset,
		"layers": [],
		"rings": [],
	}
	var jp_basis := _jetpack_root.global_transform.basis.orthonormalized()
	var rig_basis := rig.global_transform.basis.orthonormalized()
	data["exhaust_dir"] = (jp_basis.inverse() * (rig_basis * Vector3.BACK)).normalized()

	# 1. Cone externo de plasma: ciano-elétrico -> azul-plasma, longo e suave.
	var outer := _make_flame_layer(rig, "FlameOuter", r * 1.05, r * 0.08, base_len * 1.15, 28, 20, {
		"core_color": Color(0.8, 0.96, 1.0),
		"mid_color": COLOR_CYAN,
		"outer_color": COLOR_PLASMA,
		"tail_accent_amount": 0.0,
		"edge_softness": 0.7,
		"core_end": 0.12,
		"mid_end": 0.45,
		"shock_diamond_count": 5.0 if is_main else 4.0,
		"shock_diamond_intensity": 0.7,
		"brightness": 1.25,
		"opacity": 0.72,
		"fresnel_power": 1.3,
		"length_fade_power": 1.6,
		"turbulence_strength": 0.6,
		"vertex_turbulence": 0.07,
		"noise_speed": 4.2 if is_main else 5.6,
		"time_offset": time_offset,
	})
	var layers: Array = [{"node": outer, "len": 1.0, "wid": 1.0}]

	if is_main:
		# 2. Cone médio com Mach shock diamonds fortes.
		var mid := _make_flame_layer(rig, "FlameMid", r * 0.8, r * 0.06, base_len * 0.82, 28, 20, {
			"core_color": Color(0.8, 0.96, 1.0),
			"mid_color": Color(0.35, 0.82, 1.0),
			"outer_color": COLOR_PLASMA,
			"tail_accent_amount": 0.0,
			"core_end": 0.28,
			"mid_end": 0.72,
			"shock_diamond_count": 6.0,
			"shock_diamond_intensity": 3.2,
			"shock_diamond_speed": 11.0,
			"shock_diamond_sharpness": 4.0,
			"brightness": 0.85,
			"opacity": 0.62,
			"fresnel_power": 1.1,
			"edge_softness": 0.55,
			"length_fade_power": 1.7,
			"turbulence_strength": 0.35,
			"vertex_turbulence": 0.05,
			"time_offset": time_offset * 1.3,
		})
		layers.append({"node": mid, "len": 1.0, "wid": 1.0})

	# Núcleo interno branco-quente (principais) / branco-ciano (auxiliares), curto e afilado.
	var core := _make_flame_layer(rig, "FlameCore", r * (0.36 if is_main else 0.42), r * 0.03, base_len * (0.40 if is_main else 0.48), 22, 14, {
		"core_color": COLOR_CORE,
		"mid_color": Color(0.7, 0.95, 1.0) if is_main else Color(0.55, 0.92, 1.0),
		"outer_color": COLOR_CYAN,
		"tail_accent_amount": 0.0,
		"core_end": 0.6,
		"mid_end": 0.95,
		"shock_diamond_count": 4.0,
		"shock_diamond_intensity": 0.6,
		"brightness": 0.9,
		"opacity": 0.6,
		"fresnel_power": 0.8,
		"edge_softness": 0.35,
		"length_fade_power": 1.4,
		"turbulence_strength": 0.2,
		"vertex_turbulence": 0.03,
		"pulse_speed": 14.0 if is_main else 18.0,
		"time_offset": time_offset * 0.7,
	})
	layers.append({"node": core, "len": 1.0, "wid": 1.0})
	data["layers"] = layers

	# Disco emissivo no plano do bocal (plano XY do rig, perpendicular à exaustão).
	var disc := MeshInstance3D.new()
	disc.name = "NozzleGlowDisc"
	var quad := QuadMesh.new()
	quad.size = Vector2(r * 2.3, r * 2.3)
	disc.mesh = quad
	disc.position = Vector3(0.0, 0.0, r * 0.08)
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var disc_mat := _make_flame_material({
		"disc_mode": true,
		"core_color": COLOR_CORE,
		"mid_color": Color(0.45, 0.88, 1.0),
		"outer_color": COLOR_CYAN,
		"brightness": 1.7,
		"time_offset": time_offset,
	})
	disc.material_override = disc_mat
	rig.add_child(disc)
	data["disc"] = disc
	data["disc_mat"] = disc_mat

	# Luz pulsante logo abaixo do bocal.
	if enable_lights:
		var light := OmniLight3D.new()
		light.name = "ThrusterLight"
		light.light_color = light_color
		light.omni_range = 1.6 if is_main else 0.9
		light.omni_attenuation = 1.6
		light.position = Vector3(0.0, 0.0, r * 1.5)
		light.shadow_enabled = false
		rig.add_child(light)
		data["light"] = light

	# Faíscas / energia jorrando pela exaustão.
	var sparks := _make_sparks(r, base_len, is_main)
	rig.add_child(sparks)
	data["sparks"] = sparks

	# Rajada extra de faíscas (one-shot) do dash.
	var burst_sparks := _make_sparks(r, base_len, is_main)
	burst_sparks.name = "DashBurstSparks"
	burst_sparks.one_shot = true
	burst_sparks.explosiveness = 0.85
	burst_sparks.emitting = false
	burst_sparks.amount = 26 if is_main else 14
	burst_sparks.spread = 22.0
	burst_sparks.initial_velocity_min *= 1.35
	burst_sparks.initial_velocity_max *= 1.45
	rig.add_child(burst_sparks)
	data["burst_sparks"] = burst_sparks

	# Anéis de choque viajando pela pluma.
	var ring_count := 3 if is_main else 2
	var rings: Array = []
	for i in range(ring_count):
		var ring := _make_ring("ShockRing%d" % i, r * 0.58, r * 0.07, COLOR_CYAN.lerp(COLOR_CORE, 0.5))
		rig.add_child(ring)
		rings.append(ring)
	data["rings"] = rings

	# Anel expansivo de burst (dash) nos propulsores principais.
	if is_main:
		var bring := _make_ring("DashBurstRing", r * 1.0, r * 0.12, COLOR_CORE)
		bring.visible = false
		rig.add_child(bring)
		data["burst_ring"] = bring

	_thrusters.append(data)


func _make_flame_layer(rig: Node3D, layer_name: String, radius: float, tip_radius: float, length: float, segments: int, rings: int, params: Dictionary) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = layer_name
	mi.mesh = _make_cone_mesh(radius, tip_radius, length, segments, rings)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.material_override = _make_flame_material(params)
	mi.extra_cull_margin = length
	rig.add_child(mi)
	return mi


func _make_flame_material(params: Dictionary) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	if _flame_shader != null:
		mat.shader = _flame_shader
	for key: Variant in params.keys():
		mat.set_shader_parameter(StringName(str(key)), params[key])
	mat.set_shader_parameter(&"thrust_intensity", 1.0)
	return mat


## Cone aberto ao longo de +Z: z = 0 no bocal (UV.y = 0) até z = length na ponta (UV.y = 1).
func _make_cone_mesh(radius: float, tip_radius: float, length: float, segments: int, rings: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring in range(rings + 1):
		var v := float(ring) / float(rings)
		var bulge := 1.0 + 0.14 * sin(v * PI) * (1.0 - v)
		var rad := lerpf(radius, tip_radius, pow(v, 0.85)) * bulge
		var z := v * length
		for seg in range(segments + 1):
			var u := float(seg) / float(segments)
			var a := u * TAU
			var n := Vector3(cos(a), sin(a), 0.0)
			st.set_normal(n)
			st.set_uv(Vector2(u, v))
			st.add_vertex(Vector3(n.x * rad, n.y * rad, z))
	var stride := segments + 1
	for ring in range(rings):
		for seg in range(segments):
			var i0 := ring * stride + seg
			var i1 := i0 + 1
			var i2 := i0 + stride
			var i3 := i2 + 1
			st.add_index(i0)
			st.add_index(i2)
			st.add_index(i1)
			st.add_index(i1)
			st.add_index(i2)
			st.add_index(i3)
	return st.commit()


func _particle_material() -> ShaderMaterial:
	if _particle_shader == null:
		_particle_shader = Shader.new()
		_particle_shader.code = PARTICLE_SHADER_CODE
	var mat := ShaderMaterial.new()
	mat.shader = _particle_shader
	mat.set_shader_parameter(&"softness", 1.6)
	return mat


func _gradient(colors: Array[Color], offsets: Array[float]) -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(offsets)
	g.colors = PackedColorArray(colors)
	return g


func _make_sparks(r: float, base_len: float, is_main: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = "Sparks"
	p.amount = 30 if is_main else 16
	p.lifetime = 0.38 if is_main else 0.28
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = r * 0.5
	p.direction = Vector3(0.0, 0.0, 1.0)
	p.spread = 10.0 if is_main else 14.0
	p.gravity = Vector3(0.0, -1.2, 0.0)
	var speed := base_len * (4.5 if is_main else 5.5)
	p.initial_velocity_min = speed * 0.7
	p.initial_velocity_max = speed * 1.3
	p.damping_min = 0.5
	p.damping_max = 1.5
	p.scale_amount_min = 0.4
	p.scale_amount_max = 1.0
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 1.0))
	curve.add_point(Vector2(1.0, 0.05))
	p.scale_amount_curve = curve
	p.color_ramp = _gradient(
		[Color(1.0, 1.0, 1.0, 1.0), Color(0.55, 0.92, 1.0, 0.95), COLOR_CYAN * Color(1, 1, 1, 0.8), COLOR_PLASMA * Color(1, 1, 1, 0.0)],
		[0.0, 0.3, 0.7, 1.0])
	var q := QuadMesh.new()
	var s := r * (0.32 if is_main else 0.28)
	q.size = Vector2(s, s)
	q.material = _particle_material()
	p.mesh = q
	p.position = Vector3(0.0, 0.0, r * 0.4)
	p.emitting = false
	return p


## Anel (torus) no plano XY do rig, ou seja, perpendicular à exaustão (+Z).
func _make_ring(ring_name: String, radius: float, thickness: float, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = ring_name
	var torus := TorusMesh.new()
	torus.inner_radius = maxf(radius - thickness, 0.001)
	torus.outer_radius = radius + thickness
	torus.rings = 28
	torus.ring_segments = 8
	mi.mesh = torus
	mi.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(color.r, color.g, color.b, 0.0)
	mat.no_depth_test = false
	mi.material_override = mat
	mi.set_meta("base_rotation", mi.rotation)
	return mi


# ---------------------------------------------------------------------------
# Asas
# ---------------------------------------------------------------------------

func _register_wing(wing: Node3D, side: float) -> void:
	_wings.append({
		"node": wing,
		"side": side,
		"base_rotation": wing.rotation,
		"base_basis": wing.transform.basis,
		"written_basis": wing.transform.basis,
		"applied": false,
		"is_fallback": _fallback_anchors.has(wing),
	})


func _apply_wings() -> void:
	if _jetpack_root == null or not is_instance_valid(_jetpack_root):
		return
	var jp_basis := _jetpack_root.global_transform.basis.orthonormalized()
	for w: Dictionary in _wings:
		var wing := w["node"] as Node3D
		if wing == null or not is_instance_valid(wing):
			continue
		var side := float(w["side"])
		# Níveis: open 0..1 boost, até 2 no dash.
		var open_deg := lerpf(0.0, wing_open_boost_deg, minf(_wing_open, 1.0)) + maxf(_wing_open - 1.0, 0.0) * (wing_open_dash_deg - wing_open_boost_deg)
		var tilt_deg := lerpf(0.0, wing_tilt_boost_deg, minf(_wing_tilt, 1.0)) + maxf(_wing_tilt - 1.0, 0.0) * (wing_tilt_dash_deg - wing_tilt_boost_deg)
		open_deg += _burst * _burst * 4.0
		var bank_deg := _bank * wing_bank_deg

		# Abertura simétrica: asa esquerda gira para um lado, direita para o outro (para trás).
		var open_rot := Basis(_safe_axis(wing_open_axis), deg_to_rad(open_deg * side * wing_open_sign))
		var tilt_rot := Basis(_safe_axis(wing_tilt_axis), deg_to_rad(tilt_deg))
		var bank_rot := Basis(_safe_axis(wing_bank_axis), deg_to_rad(bank_deg))
		var delta_jp := bank_rot * tilt_rot * open_rot

		# Converte a rotação do espaço do jetpack para o espaço do pai da asa.
		var parent := wing.get_parent() as Node3D
		var parent_basis := Basis.IDENTITY
		if parent != null:
			parent_basis = parent.global_transform.basis.orthonormalized()
		var to_parent := parent_basis.inverse() * jp_basis
		var delta_parent := to_parent * delta_jp * to_parent.inverse()

		# Se ninguém mexeu na asa desde o último frame, parte da base original.
		var current := wing.transform.basis
		var base: Basis = w["base_basis"]
		if bool(w["applied"]) and not current.is_equal_approx(w["written_basis"]):
			base = current
			w["base_basis"] = base
			w["base_rotation"] = wing.rotation
		if absf(open_deg) < 0.15 and absf(tilt_deg) < 0.15 and absf(bank_deg) < 0.15:
			delta_parent = Basis.IDENTITY
		var new_basis := delta_parent * base
		wing.transform = Transform3D(new_basis, wing.transform.origin)
		w["written_basis"] = wing.transform.basis
		w["applied"] = true


func _safe_axis(axis: Vector3) -> Vector3:
	if axis.length_squared() < 0.000001:
		return Vector3.UP
	return axis.normalized()


func _restore_wings() -> void:
	for w: Dictionary in _wings:
		var wing := w["node"] as Node3D
		if wing == null or not is_instance_valid(wing):
			continue
		if bool(w["is_fallback"]):
			continue
		if bool(w["applied"]) and wing.transform.basis.is_equal_approx(w["written_basis"]):
			var origin := wing.transform.origin
			wing.transform = Transform3D(w["base_basis"], origin)
	for w: Dictionary in _wings:
		w["applied"] = false


# ---------------------------------------------------------------------------
# Visual por frame
# ---------------------------------------------------------------------------

func _apply_visuals() -> void:
	for data: Dictionary in _thrusters:
		var is_main := bool(data["is_main"])
		var level := _flame_main if is_main else _flame_aux
		var r := float(data["radius"])
		var off := float(data["time_offset"])
		var flicker := 0.94 + 0.04 * sin(_time * 31.0 + off) + 0.02 * sin(_time * 53.0 + off * 1.7)
		var breath := 0.5 + 0.5 * sin(_time * idle_pulse_speed + off * 0.35)

		var flame_vis := smoothstep(0.02, 0.25, level)
		var len_scale := lerpf(0.35, 1.0, clampf(level, 0.0, 1.0)) * lerpf(1.0, 1.32, clampf(level - 1.0, 0.0, 0.6) / 0.6) * flicker
		var wid_scale := lerpf(0.6, 1.0, clampf(level, 0.0, 1.0)) * lerpf(1.0, 1.18, clampf(level - 1.0, 0.0, 0.6) / 0.6)
		var thrust_param := clampf(level * 1.05, 0.0, 1.5)

		var layers: Array = data["layers"]
		for layer: Dictionary in layers:
			var node := layer["node"] as MeshInstance3D
			if node == null or not is_instance_valid(node):
				continue
			node.visible = flame_vis > 0.01
			node.scale = Vector3(wid_scale, wid_scale, maxf(len_scale * flame_vis, 0.001))
			var mat := node.material_override as ShaderMaterial
			if mat != null:
				mat.set_shader_parameter(&"thrust_intensity", thrust_param * flame_vis)

		# Disco do bocal: sempre visível; no idle respira em ciano suave.
		var disc := data["disc"] as MeshInstance3D
		if disc != null and is_instance_valid(disc):
			var idle_amount := (1.0 - flame_vis) * _glow
			var ds := lerpf(0.55 + 0.25 * breath, 1.05, flame_vis) * lerpf(1.0, 1.15, clampf(level - 1.0, 0.0, 0.5) / 0.5)
			disc.scale = Vector3(ds, ds, ds)
			var dm := data["disc_mat"] as ShaderMaterial
			if dm != null:
				var idle_thrust := (0.32 + 0.22 * breath) * idle_amount
				dm.set_shader_parameter(&"thrust_intensity", maxf(idle_thrust, thrust_param * flame_vis))
				dm.set_shader_parameter(&"brightness", lerpf(1.1 + 0.5 * breath, 1.2, flame_vis))

		var light := data.get("light") as OmniLight3D
		if light != null and is_instance_valid(light):
			var base_energy := main_light_energy if is_main else aux_light_energy
			var idle_e := base_energy * 0.18 * (0.65 + 0.35 * breath)
			var active_e := base_energy * clampf(level, 0.0, 1.5) * flicker
			light.light_energy = lerpf(idle_e, active_e, flame_vis) + base_energy * _burst * 0.8
			light.visible = light.light_energy > 0.01

		var sparks := data["sparks"] as CPUParticles3D
		if sparks != null and is_instance_valid(sparks):
			sparks.emitting = level > 0.2
			sparks.speed_scale = lerpf(0.7, 1.5, clampf(level / 1.4, 0.0, 1.0))

		# Anéis de choque viajando do bocal até a ponta da chama.
		var rings: Array = data["rings"]
		var ring_vis := _shock * flame_vis
		var travel_speed := 2.6 if is_main else 3.6
		var flame_len := float(data["base_length"]) * len_scale
		for i in range(rings.size()):
			var ring := rings[i] as MeshInstance3D
			if ring == null or not is_instance_valid(ring):
				continue
			var phase := fposmod(_time * travel_speed + float(i) / float(rings.size()) + off * 0.1, 1.0)
			ring.visible = ring_vis > 0.02
			ring.position = Vector3(0.0, 0.0, r * 0.3 + phase * flame_len * 0.85)
			var rs := lerpf(0.75, 1.25, phase) * wid_scale
			ring.scale = Vector3(rs, rs, rs)
			var rm := ring.material_override as StandardMaterial3D
			if rm != null:
				var fade := smoothstep(0.0, 0.15, phase) * (1.0 - smoothstep(0.6, 1.0, phase))
				rm.albedo_color.a = 0.85 * ring_vis * fade

		# Anel expansivo do burst de dash.
		var bring := data.get("burst_ring") as MeshInstance3D
		if bring != null and is_instance_valid(bring):
			var bt := 1.0 - _burst
			if _burst <= 0.001:
				bring.visible = false
			else:
				bring.visible = true
				var ease_out := 1.0 - pow(1.0 - bt, 2.0)
				var bs := lerpf(0.6, 2.3, ease_out)
				bring.scale = Vector3(bs, bs, bs)
				bring.position = Vector3(0.0, 0.0, r * 0.5 + ease_out * float(data["base_length"]) * 0.35)
				var bm := bring.material_override as StandardMaterial3D
				if bm != null:
					bm.albedo_color.a = 0.95 * (1.0 - bt) * (1.0 - bt)


# ---------------------------------------------------------------------------
# Limpeza
# ---------------------------------------------------------------------------

func _cleanup() -> void:
	_restore_wings()
	for rig: Node3D in _rigs:
		if is_instance_valid(rig):
			var parent := rig.get_parent()
			if parent != null:
				parent.remove_child(rig)
			rig.free()
	_rigs.clear()
	for anchor: Node3D in _fallback_anchors:
		if is_instance_valid(anchor):
			var parent := anchor.get_parent()
			if parent != null:
				parent.remove_child(anchor)
			anchor.free()
	_fallback_anchors.clear()
	_anchors.clear()
	_thrusters.clear()
	_wings.clear()
	_jetpack_root = null
	_burst = 0.0
