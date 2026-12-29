class_name LootCrateAnimator
extends Node3D
## Micro-animação do Baú de Loot do Neo Royale (abertura estilo Battle Royale).
## - Controla o nó "LidPivot" de assets/weapons/loot_crate.glb (aceita variações: Lid, Tampa, Top,
##   Cover...) abrindo para trás de 0° a -105° em ~0,55 s, com micro-tremor de destravamento das
##   travas antes e leve bounce mecânico no final.
## - Fallback seguro (modelo v1, malha única sem LidPivot): pop/squash-stretch suave no nó raiz.
## - Brilho ciano-turquesa suave subindo do interior (sem planos cruzados nem cone opaco):
##   feixe em cone aberto com shader (fade vertical + Fresnel invertido, bordas 100% macias,
##   blend_mix para nunca estourar em branco), pad radial gaussiano no fundo interno,
##   OmniLight3D ciano leve e CPUParticles3D com texturas procedurais redondas (motas) e
##   estrelinhas de 4 pontas subindo em espiral (compatível com GL Compatibility / mobile).
## - Salto parabólico (pop-out) dos itens: arco saindo do interior, leve giro, escala elástica e
##   quique suave na aterrissagem.
## Uso: adicione como filho do nó do baú (auto-detecção) ou chame bind_crate(crate_root).
## Compatível com Godot 4.x (testado no 4.8).

signal opened
signal closed
signal item_popped(item: Node3D)
signal all_items_popped

enum State { CLOSED, OPENING, OPEN, CLOSING }

const LID_NAME_HINTS: Array[String] = [
	"lidpivot", "lid_pivot", "lid", "tampa", "coverpivot", "cover", "toppivot", "top_pivot", "hatch", "top",
]
const LATCH_NAME_HINTS: Array[String] = ["latch", "trava", "lock", "clasp", "bolt_lock"]
const FX_META := &"loot_crate_fx"

@export var crate_path: NodePath ## Opcional: caminho do nó raiz do baú (padrão: pai)
@export var auto_bind_parent: bool = true
@export var open_angle_deg: float = -105.0
@export var open_duration: float = 0.55
@export var close_duration: float = 0.42
@export var unlock_duration: float = 0.12 ## micro-tremor das travas antes de abrir
@export var bounce_degrees: float = 5.0 ## overshoot mecânico além do ângulo final
@export var lid_axis: Vector3 = Vector3.RIGHT ## eixo local da dobradiça
@export var hologram_enabled: bool = true
@export var hologram_color: Color = Color(0.12, 0.88, 1.0, 1.0)
@export var hologram_height: float = 1.35
@export var particle_amount: int = 14
@export var pop_duration: float = 0.62
@export var pop_arc_height: float = 0.85
@export var pop_spread_radius: float = 0.95

var _crate: Node3D = null
var _lid: Node3D = null
var _latches: Array[Node3D] = []
var _latch_base_pos: Array[Vector3] = []
var _latch_base_rot: Array[Vector3] = []
var _lid_base_basis: Basis = Basis.IDENTITY
var _root_base_pos: Vector3 = Vector3.ZERO
var _root_base_scale: Vector3 = Vector3.ONE
var _root_base_rot: Vector3 = Vector3.ZERO

var _state: int = State.CLOSED
var _time: float = 0.0
var _lid_angle: float = 0.0 ## fração 0..1 do ângulo de abertura (pode passar de 1 no bounce)
var _fx_amount: float = 0.0 ## 0..1 intensidade do holograma
var _pulse_time: float = 0.0

# Geometria estimada do baú (espaço local do baú)
var _interior_local: Vector3 = Vector3(0.0, 0.40, 0.0)
var _crate_half_extents: Vector3 = Vector3(0.5, 0.29, 0.32)
var _crate_base_y: float = 0.0

var _fx_root: Node3D = null
var _beam: MeshInstance3D = null
var _beam_mat: ShaderMaterial = null
var _inner_pad: MeshInstance3D = null
var _pad_mat: ShaderMaterial = null
var _inner_light: OmniLight3D = null
var _particles: CPUParticles3D = null
var _sparkles: CPUParticles3D = null
var _floor_local_y: float = 0.08 ## fundo interno estimado (espaço local do baú)

var _pops: Array[Dictionary] = []


func _ready() -> void:
	if crate_path != NodePath():
		var n := get_node_or_null(crate_path) as Node3D
		if n != null:
			bind_crate(n)
	elif _crate == null and auto_bind_parent:
		var p := get_parent() as Node3D
		if p != null:
			bind_crate(p)
	set_process(true)


## Vincula o nó raiz do baú (instância do GLB ou nó que a contém). Seguro chamar de novo.
func bind_crate(crate_root: Node3D) -> void:
	if crate_root == null:
		return
	_restore_pose()
	_crate = crate_root
	_lid = _find_by_hints(_crate, LID_NAME_HINTS)
	_latches.clear()
	_latch_base_pos.clear()
	_latch_base_rot.clear()
	_collect_latches(_crate)
	if _lid != null:
		_lid_base_basis = _lid.transform.basis
	_root_base_pos = _crate.position
	_root_base_scale = _crate.scale
	_root_base_rot = _crate.rotation
	_estimate_crate_bounds()
	_build_fx()
	_apply_state_pose()


func has_lid_pivot() -> bool:
	return _lid != null and is_instance_valid(_lid)


func get_lid_node() -> Node3D:
	return _lid


func get_crate_root() -> Node3D:
	return _crate


func is_open() -> bool:
	return _state == State.OPEN


func is_animating() -> bool:
	return _state == State.OPENING or _state == State.CLOSING


func get_state() -> int:
	return _state


## Abre o baú: destravamento (micro-tremor) + abertura elástica com bounce mecânico.
func play_open() -> void:
	if _crate == null:
		_try_autobind()
	if _state == State.OPEN or _state == State.OPENING:
		return
	_state = State.OPENING
	# Se estava fechando no meio, continua de onde parou (sem salto).
	_time = _lid_angle * open_duration if _lid_angle > 0.001 else -unlock_duration


## Fecha o baú (tampa volta a 0°, holograma apaga).
func play_close() -> void:
	if _crate == null:
		_try_autobind()
	if _state == State.CLOSED or _state == State.CLOSING:
		return
	_state = State.CLOSING
	_time = (1.0 - clampf(_lid_angle, 0.0, 1.0)) * close_duration


## Volta instantaneamente ao estado fechado e restaura as poses originais.
func reset() -> void:
	_state = State.CLOSED
	_time = 0.0
	_lid_angle = 0.0
	_fx_amount = 0.0
	_restore_pose()
	_update_fx(0.0)
	for p in _pops:
		_finish_pop(p, false)
	_pops.clear()


## Lança um único item em arco parabólico para fora do baú.
## landing_global: posição global de aterrissagem; Vector3.INF = calcula automaticamente à frente/ao redor.
func pop_out_item(item: Node3D, landing_global: Vector3 = Vector3.INF, delay: float = 0.0) -> void:
	if item == null or not is_instance_valid(item):
		return
	if _crate == null:
		_try_autobind()
	var target := landing_global
	if not target.is_finite():
		target = _default_landing(0, 1)
	_start_pop(item, target, delay)


## Lança vários itens em arco, espalhados em leque à frente do baú, com pequeno atraso entre eles.
func pop_out_items(items: Array[Node3D], landing_points: Array[Vector3] = [], stagger: float = 0.09) -> void:
	if _crate == null:
		_try_autobind()
	var valid: Array[Node3D] = []
	for it in items:
		if it != null and is_instance_valid(it):
			valid.append(it)
	var n := valid.size()
	for i in n:
		var target: Vector3
		if i < landing_points.size() and landing_points[i].is_finite():
			target = landing_points[i]
		else:
			target = _default_landing(i, n)
		_start_pop(valid[i], target, float(i) * maxf(stagger, 0.0))


func get_active_pop_count() -> int:
	return _pops.size()


# ----------------------------------------------------------------------------------------------
# Loop
# ----------------------------------------------------------------------------------------------
func _process(delta: float) -> void:
	_pulse_time += delta
	match _state:
		State.OPENING:
			_time += delta
			if _time < 0.0:
				# Fase de destravamento: micro-tremor
				var u := 1.0 + _time / maxf(unlock_duration, 0.001) # 0..1
				_apply_unlock_shake(u)
				_lid_angle = 0.0
			else:
				_clear_unlock_shake()
				var t := clampf(_time / maxf(open_duration, 0.001), 0.0, 1.0)
				_lid_angle = _open_curve(t)
				_fx_amount = _smooth(clampf((t - 0.25) / 0.6, 0.0, 1.0))
				if t >= 1.0:
					_lid_angle = 1.0
					_fx_amount = 1.0
					_state = State.OPEN
					_apply_state_pose()
					opened.emit()
			_apply_state_pose()
			if _time < 0.0:
				# O tremor das travas/tampa é aplicado depois da pose para não ser sobrescrito.
				_apply_unlock_shake(1.0 + _time / maxf(unlock_duration, 0.001))
		State.CLOSING:
			_time += delta
			var tc := clampf(_time / maxf(close_duration, 0.001), 0.0, 1.0)
			# Fecha com leve aceleração e pequeno assentamento no fim
			_lid_angle = 1.0 - _close_curve(tc)
			_fx_amount = 1.0 - _smooth(clampf(tc / 0.7, 0.0, 1.0))
			if tc >= 1.0:
				_lid_angle = 0.0
				_fx_amount = 0.0
				_state = State.CLOSED
				_apply_state_pose()
				closed.emit()
			else:
				_apply_state_pose()
		State.OPEN:
			_fx_amount = 1.0
		_:
			_fx_amount = 0.0
	_update_fx(delta)
	_update_pops(delta)


# ----------------------------------------------------------------------------------------------
# Curvas
# ----------------------------------------------------------------------------------------------
## Abertura: arranque rápido, desaceleração e bounce mecânico (overshoot + retorno) no final.
func _open_curve(t: float) -> float:
	if t >= 1.0:
		return 1.0
	var over := bounce_degrees / maxf(absf(open_angle_deg), 1.0)
	if t < 0.78:
		var u := t / 0.78
		# ease-out cúbico até o overshoot
		var e := 1.0 - pow(1.0 - u, 3.0)
		return e * (1.0 + over)
	var v := (t - 0.78) / 0.22
	# retorno amortecido do overshoot até 1.0 com micro-oscilação
	var damp := exp(-4.0 * v) * cos(v * PI * 1.5)
	return 1.0 + over * damp * (1.0 - v) + (0.0 if v < 1.0 else 0.0)


func _close_curve(t: float) -> float:
	# ease-in-out suave
	return t * t * (3.0 - 2.0 * t)


func _smooth(t: float) -> float:
	var x := clampf(t, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


func _elastic_out(t: float) -> float:
	if t <= 0.0:
		return 0.0
	if t >= 1.0:
		return 1.0
	var c4 := TAU / 3.0
	return pow(2.0, -10.0 * t) * sin((t * 10.0 - 0.75) * c4) + 1.0


# ----------------------------------------------------------------------------------------------
# Poses
# ----------------------------------------------------------------------------------------------
func _apply_state_pose() -> void:
	if _crate == null or not is_instance_valid(_crate):
		return
	if _lid != null and is_instance_valid(_lid):
		var axis := lid_axis.normalized() if lid_axis.length_squared() > 0.0001 else Vector3.RIGHT
		var rot := Basis(axis, deg_to_rad(open_angle_deg * _lid_angle))
		_lid.transform.basis = _lid_base_basis * rot
	else:
		_apply_fallback_pop()


## Fallback v1 (sem LidPivot): pop/squash-stretch suave no nó raiz.
func _apply_fallback_pop() -> void:
	var a := _lid_angle
	var active := _state == State.OPENING or _state == State.CLOSING or absf(a) > 0.001
	if not active:
		_crate.scale = _root_base_scale
		_crate.position = _root_base_pos
		return
	var s := clampf(a, 0.0, 1.25)
	# antecipação: achata um pouco; depois estica e assenta com leve pulso
	var anticip := 0.0
	if _state == State.OPENING and _time < 0.0:
		anticip = sin((1.0 + _time / maxf(unlock_duration, 0.001)) * PI) * 0.06
	var bump := sin(clampf(s, 0.0, 1.0) * PI)
	var sy := 1.0 - anticip + 0.10 * bump + 0.025 * s
	var sxz := 1.0 + anticip * 0.6 - 0.05 * bump
	_crate.scale = Vector3(_root_base_scale.x * sxz, _root_base_scale.y * sy, _root_base_scale.z * sxz)
	_crate.position = _root_base_pos + Vector3(0.0, 0.035 * bump, 0.0)


func _apply_unlock_shake(u: float) -> void:
	var env := sin(clampf(u, 0.0, 1.0) * PI) # entra e sai suave
	var shake := sin(u * TAU * 3.0) * env
	if not _latches.is_empty():
		for i in _latches.size():
			var l := _latches[i]
			if l == null or not is_instance_valid(l):
				continue
			l.position = _latch_base_pos[i] + Vector3(0.0, 0.006 * shake, -0.004 * absf(shake))
			l.rotation = _latch_base_rot[i] + Vector3(deg_to_rad(4.0 * shake), 0.0, deg_to_rad(2.0 * shake))
	elif _lid != null and is_instance_valid(_lid):
		# Sem travas separadas: a própria tampa treme de leve contra a trava.
		var axis := lid_axis.normalized() if lid_axis.length_squared() > 0.0001 else Vector3.RIGHT
		_lid.transform.basis = _lid_base_basis * Basis(axis, deg_to_rad(-1.6 * absf(shake)))
	if (_lid == null or not is_instance_valid(_lid)) and _crate != null:
		_crate.rotation = _root_base_rot + Vector3(0.0, deg_to_rad(0.8 * shake), deg_to_rad(0.6 * shake))


func _clear_unlock_shake() -> void:
	for i in _latches.size():
		var l := _latches[i]
		if l != null and is_instance_valid(l):
			l.position = _latch_base_pos[i]
			l.rotation = _latch_base_rot[i]
	if _crate != null and is_instance_valid(_crate) and _lid == null:
		_crate.rotation = _root_base_rot


func _restore_pose() -> void:
	if _crate == null or not is_instance_valid(_crate):
		return
	if _lid != null and is_instance_valid(_lid):
		_lid.transform.basis = _lid_base_basis
	_crate.scale = _root_base_scale
	_crate.position = _root_base_pos
	_crate.rotation = _root_base_rot
	_clear_unlock_shake()


func _try_autobind() -> void:
	var p := get_parent() as Node3D
	if p != null:
		bind_crate(p)
	else:
		bind_crate(self)


# ----------------------------------------------------------------------------------------------
# Busca de nós
# ----------------------------------------------------------------------------------------------
func _find_by_hints(root: Node, hints: Array[String]) -> Node3D:
	# Prioriza a ordem dos hints (LidPivot antes de Top, etc.)
	for h in hints:
		var found := _find_name_contains(root, h)
		if found != null:
			return found
	return null


func _find_name_contains(node: Node, hint: String) -> Node3D:
	for c in node.get_children():
		if c == _fx_root:
			continue
		var n3 := c as Node3D
		if n3 != null and String(c.name).to_lower().contains(hint) and not c.has_meta(FX_META):
			return n3
		var deeper := _find_name_contains(c, hint)
		if deeper != null:
			return deeper
	return null


func _collect_latches(node: Node) -> void:
	for c in node.get_children():
		var n3 := c as Node3D
		if n3 != null and not c.has_meta(FX_META):
			var lname := String(c.name).to_lower()
			for h in LATCH_NAME_HINTS:
				if lname.contains(h):
					_latches.append(n3)
					_latch_base_pos.append(n3.position)
					_latch_base_rot.append(n3.rotation)
					break
		_collect_latches(c)


func _estimate_crate_bounds() -> void:
	if _crate == null:
		return
	var aabb := AABB()
	var has := false
	var inv := _crate.global_transform.affine_inverse() if _crate.is_inside_tree() else Transform3D.IDENTITY
	var stack: Array[Node] = [_crate]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			if not c.has_meta(FX_META):
				stack.append(c)
		var mi := n as MeshInstance3D
		if mi != null and mi.mesh != null and not mi.has_meta(FX_META):
			var local_aabb := mi.get_aabb()
			var xf := Transform3D.IDENTITY
			if mi.is_inside_tree() and _crate.is_inside_tree():
				xf = inv * mi.global_transform
			var tb := xf * local_aabb
			aabb = tb if not has else aabb.merge(tb)
			has = true
	if not has:
		aabb = AABB(Vector3(-0.5, 0.0, -0.33), Vector3(1.0, 0.58, 0.66))
	_crate_half_extents = aabb.size * 0.5
	_crate_base_y = aabb.position.y
	# Fundo interno aproximado: um pouco acima da base (paredes/fundo do modelo).
	_floor_local_y = aabb.position.y + aabb.size.y * 0.22
	var top := aabb.position.y + aabb.size.y
	# Interior: centro X/Z, um pouco abaixo do topo (logo abaixo da tampa)
	_interior_local = Vector3(aabb.get_center().x, lerpf(aabb.position.y, top, 0.68), aabb.get_center().z)


# ----------------------------------------------------------------------------------------------
# Brilho ciano-turquesa (feixe suave + brilho interno + partículas redondas)
# ----------------------------------------------------------------------------------------------
const BEAM_SHADER_PATH := "res://shaders/loot_crate_beam.gdshader"
const PAD_SHADER_PATH := "res://shaders/loot_crate_inner_glow.gdshader"
const GLOW_CYAN := Color(0.2196, 0.7412, 0.9725, 1.0) ## #38BDF8
const GLOW_TEAL := Color(0.0549, 0.6471, 0.9137, 1.0) ## #0EA5E9
const LIGHT_ENERGY := 1.15

static var _orb_tex: ImageTexture = null
static var _star_tex: ImageTexture = null

## Soft Glow Orb: círculo redondo com halo macio, alpha 0 absoluto antes da borda.
static func _get_orb_texture() -> ImageTexture:
	if _orb_tex != null:
		return _orb_tex
	var size := 64
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var u := (float(x) + 0.5) / float(size) * 2.0 - 1.0
			var v := (float(y) + 0.5) / float(size) * 2.0 - 1.0
			var r := sqrt(u * u + v * v)
			var a := exp(-r * r * 4.2) * 0.55 + exp(-r * r * 16.0) * 0.45
			a *= 1.0 - smoothstep(0.62, 0.92, r)
			if r >= 0.92:
				a = 0.0
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, clampf(a, 0.0, 1.0)))
	_orb_tex = ImageTexture.create_from_image(img)
	return _orb_tex


## Soft Sparkle Star: estrelinha de 4 pontas suave, núcleo brilhante, alpha 0 antes da borda.
static func _get_star_texture() -> ImageTexture:
	if _star_tex != null:
		return _star_tex
	var size := 64
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var u := (float(x) + 0.5) / float(size) * 2.0 - 1.0
			var v := (float(y) + 0.5) / float(size) * 2.0 - 1.0
			var r := sqrt(u * u + v * v)
			var core := exp(-r * r * 26.0)
			var arm_h := exp(-v * v * 160.0) * exp(-absf(u) * 3.2)
			var arm_v := exp(-u * u * 160.0) * exp(-absf(v) * 3.2)
			# halo redondo bem leve para suavizar a estrela
			var halo := exp(-r * r * 7.0) * 0.22
			var a := core + 0.85 * maxf(arm_h, arm_v) + halo
			a *= 1.0 - smoothstep(0.66, 0.92, r)
			if r >= 0.92:
				a = 0.0
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, clampf(a, 0.0, 1.0)))
	_star_tex = ImageTexture.create_from_image(img)
	return _star_tex


func _make_particle_material(tex: Texture2D) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.albedo_texture = tex
	m.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	m.vertex_color_use_as_albedo = true
	m.disable_receive_shadows = true
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	return m


func _make_fade_ramp(peak: Color, mid: Color) -> Gradient:
	var grad := Gradient.new()
	grad.set_color(0, Color(peak.r, peak.g, peak.b, 0.0))
	grad.set_color(1, Color(mid.r, mid.g, mid.b, 0.0))
	grad.add_point(0.18, peak)
	grad.add_point(0.62, mid)
	return grad


func _build_fx() -> void:
	if _crate == null or not hologram_enabled:
		return
	if _fx_root != null and is_instance_valid(_fx_root):
		_fx_root.queue_free()
	_beam = null
	_beam_mat = null
	_inner_pad = null
	_pad_mat = null
	_inner_light = null
	_particles = null
	_sparkles = null

	_fx_root = Node3D.new()
	_fx_root.name = "LootHologramFX"
	_fx_root.set_meta(FX_META, true)
	_crate.add_child(_fx_root)
	_fx_root.position = _interior_local

	var radius := clampf(minf(_crate_half_extents.x, _crate_half_extents.z) * 0.70, 0.14, 0.30)
	# Topo da boca do baú em relação ao fx_root (interior fica um pouco abaixo da boca).
	var mouth_y := (_crate_base_y + _crate_half_extents.y * 2.0) - _interior_local.y

	# --- Feixe luminoso suave: cone aberto (sem tampas), estreito na boca e abrindo para cima ---
	_beam = MeshInstance3D.new()
	_beam.name = "GlowBeam"
	_beam.set_meta(FX_META, true)
	var cone := CylinderMesh.new()
	cone.top_radius = 0.5 * 1.45
	cone.bottom_radius = 0.5 * 0.80
	cone.height = 1.0
	cone.radial_segments = 32
	cone.rings = 6
	cone.cap_top = false
	cone.cap_bottom = false
	_beam.mesh = cone
	_beam_mat = ShaderMaterial.new()
	var beam_shader := load(BEAM_SHADER_PATH) as Shader
	if beam_shader != null:
		_beam_mat.shader = beam_shader
		_beam_mat.set_shader_parameter("intensity", 0.0)
	_beam.material_override = _beam_mat
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var beam_bottom := -0.04
	_beam.scale = Vector3(radius * 2.0, hologram_height, radius * 2.0)
	_beam.position = Vector3(0.0, beam_bottom + hologram_height * 0.5, 0.0)
	_fx_root.add_child(_beam)

	# --- Pad de brilho radial no fundo interno ---
	_inner_pad = MeshInstance3D.new()
	_inner_pad.name = "InnerGlowPad"
	_inner_pad.set_meta(FX_META, true)
	var quad := QuadMesh.new()
	var pad_w := _crate_half_extents.x * 1.55
	var pad_d := _crate_half_extents.z * 1.55
	quad.size = Vector2(pad_w, pad_d)
	quad.orientation = PlaneMesh.FACE_Y
	_inner_pad.mesh = quad
	_pad_mat = ShaderMaterial.new()
	var pad_shader := load(PAD_SHADER_PATH) as Shader
	if pad_shader != null:
		_pad_mat.shader = pad_shader
		_pad_mat.set_shader_parameter("intensity", 0.0)
	_inner_pad.material_override = _pad_mat
	_inner_pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_inner_pad.position = Vector3(0.0, (_floor_local_y - _interior_local.y) + 0.015, 0.0)
	_fx_root.add_child(_inner_pad)

	# --- Luz interna ciano suave (sem sombras) ---
	_inner_light = OmniLight3D.new()
	_inner_light.name = "InnerGlowLight"
	_inner_light.set_meta(FX_META, true)
	_inner_light.light_color = GLOW_CYAN
	_inner_light.light_energy = 0.0
	_inner_light.shadow_enabled = false
	_inner_light.omni_range = 1.9
	_inner_light.omni_attenuation = 1.4
	_inner_light.light_specular = 0.3
	_inner_light.position = Vector3(0.0, mouth_y + 0.10, 0.0)
	_fx_root.add_child(_inner_light)

	# --- Motas luminosas redondas subindo ---
	_particles = CPUParticles3D.new()
	_particles.name = "GlowMotes"
	_particles.set_meta(FX_META, true)
	_particles.emitting = false
	_particles.amount = maxi(particle_amount, 1)
	_particles.lifetime = 2.0
	_particles.preprocess = 0.0
	_particles.local_coords = true
	_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_particles.emission_box_extents = Vector3(radius * 0.75, 0.02, radius * 0.75)
	_particles.direction = Vector3(0.0, 1.0, 0.0)
	_particles.spread = 8.0
	_particles.gravity = Vector3(0.0, 0.08, 0.0)
	_particles.initial_velocity_min = 0.28
	_particles.initial_velocity_max = 0.55
	_particles.orbit_velocity_min = 0.10
	_particles.orbit_velocity_max = 0.22
	_particles.tangential_accel_min = 0.05
	_particles.tangential_accel_max = 0.15
	_particles.scale_amount_min = 0.09
	_particles.scale_amount_max = 0.16
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 0.35))
	curve.add_point(Vector2(0.25, 1.0))
	curve.add_point(Vector2(1.0, 0.25))
	_particles.scale_amount_curve = curve
	_particles.color_ramp = _make_fade_ramp(
		Color(GLOW_CYAN.r, GLOW_CYAN.g, GLOW_CYAN.b, 0.85),
		Color(GLOW_TEAL.r, GLOW_TEAL.g, GLOW_TEAL.b, 0.55))
	var mote_mesh := QuadMesh.new()
	mote_mesh.size = Vector2(1.0, 1.0)
	mote_mesh.material = _make_particle_material(_get_orb_texture())
	_particles.mesh = mote_mesh
	_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_particles.position = Vector3(0.0, 0.03, 0.0)
	_fx_root.add_child(_particles)

	# --- Faíscas / estrelinhas brilhantes menores em espiral ---
	_sparkles = CPUParticles3D.new()
	_sparkles.name = "GlowSparkles"
	_sparkles.set_meta(FX_META, true)
	_sparkles.emitting = false
	_sparkles.amount = maxi(int(round(float(particle_amount) * 0.6)), 4)
	_sparkles.lifetime = 1.5
	_sparkles.lifetime_randomness = 0.3
	_sparkles.preprocess = 0.0
	_sparkles.local_coords = true
	_sparkles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_sparkles.emission_box_extents = Vector3(radius * 0.6, 0.02, radius * 0.6)
	_sparkles.direction = Vector3(0.0, 1.0, 0.0)
	_sparkles.spread = 12.0
	_sparkles.gravity = Vector3(0.0, 0.12, 0.0)
	_sparkles.initial_velocity_min = 0.40
	_sparkles.initial_velocity_max = 0.75
	_sparkles.orbit_velocity_min = 0.25
	_sparkles.orbit_velocity_max = 0.45
	_sparkles.angular_velocity_min = -60.0
	_sparkles.angular_velocity_max = 60.0
	_sparkles.angle_min = -180.0
	_sparkles.angle_max = 180.0
	_sparkles.scale_amount_min = 0.10
	_sparkles.scale_amount_max = 0.18
	var spark_curve := Curve.new()
	spark_curve.add_point(Vector2(0.0, 0.2))
	spark_curve.add_point(Vector2(0.15, 1.0))
	spark_curve.add_point(Vector2(0.5, 0.55))
	spark_curve.add_point(Vector2(0.7, 0.9))
	spark_curve.add_point(Vector2(1.0, 0.0))
	_sparkles.scale_amount_curve = spark_curve
	# Núcleo levemente claro, mas ainda ciano (nunca branco sólido).
	_sparkles.color_ramp = _make_fade_ramp(
		Color(0.62, 0.90, 1.0, 0.95),
		Color(GLOW_CYAN.r, GLOW_CYAN.g, GLOW_CYAN.b, 0.6))
	var spark_mesh := QuadMesh.new()
	spark_mesh.size = Vector2(1.0, 1.0)
	spark_mesh.material = _make_particle_material(_get_star_texture())
	_sparkles.mesh = spark_mesh
	_sparkles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sparkles.position = Vector3(0.0, 0.04, 0.0)
	_fx_root.add_child(_sparkles)

	_fx_root.visible = false


func _update_fx(_delta: float) -> void:
	if _fx_root == null or not is_instance_valid(_fx_root):
		return
	var a := clampf(_fx_amount, 0.0, 1.0)
	var show := a > 0.001
	if _fx_root.visible != show:
		_fx_root.visible = show
	for ps in [_particles, _sparkles]:
		if ps != null and is_instance_valid(ps):
			if ps.emitting != show:
				ps.emitting = show
	if _inner_light != null and is_instance_valid(_inner_light):
		_inner_light.visible = show
	if not show:
		if _inner_light != null and is_instance_valid(_inner_light):
			_inner_light.light_energy = 0.0
		return
	var pulse := 0.92 + 0.08 * sin(_pulse_time * 3.0)
	var grow := _smooth(a)
	# Feixe "sobe": cresce em altura conforme acende.
	var h_scale := lerpf(0.25, 1.0, grow)
	if _beam != null and is_instance_valid(_beam):
		var beam_bottom := -0.04
		var radius := clampf(minf(_crate_half_extents.x, _crate_half_extents.z) * 0.70, 0.14, 0.30)
		var radial := radius * 2.0 * lerpf(0.7, 1.0, grow)
		_beam.scale = Vector3(radial, hologram_height * h_scale, radial)
		_beam.position.y = beam_bottom + hologram_height * 0.5 * h_scale
	if _beam_mat != null and _beam_mat.shader != null:
		_beam_mat.set_shader_parameter("intensity", a * pulse)
	if _pad_mat != null and _pad_mat.shader != null:
		_pad_mat.set_shader_parameter("intensity", a * pulse)
	if _inner_light != null and is_instance_valid(_inner_light):
		_inner_light.light_energy = LIGHT_ENERGY * grow * pulse


# ----------------------------------------------------------------------------------------------
# Pop-out parabólico dos itens
# ----------------------------------------------------------------------------------------------
func _crate_xform() -> Transform3D:
	if _crate != null and is_instance_valid(_crate) and _crate.is_inside_tree():
		return _crate.global_transform
	if is_inside_tree():
		return global_transform
	return Transform3D.IDENTITY


func _default_landing(index: int, count: int) -> Vector3:
	var xf := _crate_xform()
	# Leque à frente do baú. v1: trava frontal em -Z. v2: LidPivot na dobradiça traseira em -Z,
	# então a frente (fecho) fica em +Z.
	var front_sign := -1.0
	if _lid != null and is_instance_valid(_lid):
		var hinge := _lid.position
		if _lid.get_parent() != _crate and _lid.is_inside_tree() and _crate.is_inside_tree():
			hinge = (_crate.global_transform.affine_inverse() * _lid.global_transform).origin
		if hinge.z < -0.01:
			front_sign = 1.0
		elif hinge.z > 0.01:
			front_sign = -1.0
	var spread := 0.0
	if count > 1:
		spread = lerpf(-0.9, 0.9, float(index) / float(count - 1))
	var dir_local := Vector3(sin(spread), 0.0, front_sign * cos(spread))
	var dist := pop_spread_radius + 0.12 * float(index % 2)
	var local := Vector3(_interior_local.x, _crate_base_y, _interior_local.z) + dir_local * dist
	var g := xf * local
	return g


func _start_pop(item: Node3D, landing_global: Vector3, delay: float) -> void:
	if not item.is_inside_tree():
		var host: Node = null
		if _crate != null and is_instance_valid(_crate) and _crate.is_inside_tree():
			host = _crate.get_parent()
		if host == null and is_inside_tree():
			host = get_parent()
		if host == null:
			return
		host.add_child(item)
	var xf := _crate_xform()
	var start := xf * _interior_local
	var base_scale := item.scale
	var base_rot := item.rotation
	var bottom_offset := _item_bottom_offset(item)
	var land := landing_global + Vector3(0.0, bottom_offset, 0.0)
	var rng_spin := randf_range(-1.0, 1.0)
	_pops.append({
		"item": item,
		"start": start,
		"land": land,
		"t": -delay,
		"base_scale": base_scale,
		"base_rot": base_rot,
		"spin": rng_spin * TAU * randf_range(0.6, 1.1),
		"apex": pop_arc_height * randf_range(0.9, 1.12),
		"done_flight": false,
	})
	item.global_position = start
	item.scale = base_scale * 0.05


func _item_bottom_offset(item: Node3D) -> float:
	# Distância da origem do item até sua base, para assentar no chão.
	var mi := item as MeshInstance3D
	if mi == null:
		for c in item.get_children():
			if c is MeshInstance3D:
				mi = c as MeshInstance3D
				break
	if mi != null and mi.mesh != null:
		var ab := mi.get_aabb()
		var s := mi.global_transform.basis.get_scale().y if mi.is_inside_tree() else mi.scale.y
		var local_bottom := ab.position.y
		if mi != item:
			local_bottom += mi.position.y
		return maxf(-local_bottom * s, 0.0)
	return 0.0


func _update_pops(delta: float) -> void:
	if _pops.is_empty():
		return
	var remaining: Array[Dictionary] = []
	var finished_any := false
	for p in _pops:
		var item := p["item"] as Node3D
		if item == null or not is_instance_valid(item) or not item.is_inside_tree():
			continue
		var t: float = float(p["t"]) + delta
		p["t"] = t
		if t < 0.0:
			remaining.append(p)
			continue
		var base_scale: Vector3 = p["base_scale"]
		var base_rot: Vector3 = p["base_rot"]
		var flight := maxf(pop_duration, 0.05)
		var bounce_time := 0.28
		if t < flight:
			var u := t / flight
			var start: Vector3 = p["start"]
			var land: Vector3 = p["land"]
			var pos := start.lerp(land, _smooth(u) * 0.35 + u * 0.65)
			var apex: float = p["apex"]
			pos.y = lerpf(start.y, land.y, u) + 4.0 * apex * u * (1.0 - u)
			item.global_position = pos
			var sc := _elastic_out(clampf(u / 0.55, 0.0, 1.0))
			item.scale = base_scale * maxf(sc, 0.05)
			var spin: float = p["spin"]
			item.rotation = base_rot + Vector3(0.0, spin * (1.0 - pow(1.0 - u, 2.0)), deg_to_rad(12.0) * sin(u * PI))
			remaining.append(p)
		elif t < flight + bounce_time:
			# Quique suave: 2 pequenos saltos amortecidos + squash na aterrissagem
			var b := (t - flight) / bounce_time
			var land2: Vector3 = p["land"]
			var hop := absf(sin(b * TAU)) * (1.0 - b) * 0.12
			item.global_position = land2 + Vector3(0.0, hop, 0.0)
			var squash := sin(b * TAU * 2.0) * (1.0 - b) * 0.10
			item.scale = Vector3(base_scale.x * (1.0 + squash * 0.6), base_scale.y * (1.0 - squash), base_scale.z * (1.0 + squash * 0.6))
			item.rotation = base_rot + Vector3(0.0, float(p["spin"]), 0.0)
			if not bool(p["done_flight"]):
				p["done_flight"] = true
			remaining.append(p)
		else:
			_finish_pop(p, true)
			finished_any = true
	_pops = remaining
	if finished_any and _pops.is_empty():
		all_items_popped.emit()


func _finish_pop(p: Dictionary, emit_signal: bool) -> void:
	var item := p["item"] as Node3D
	if item == null or not is_instance_valid(item):
		return
	if item.is_inside_tree():
		item.global_position = p["land"]
	item.scale = p["base_scale"]
	var br: Vector3 = p["base_rot"]
	item.rotation = br + Vector3(0.0, float(p["spin"]), 0.0)
	if emit_signal:
		item_popped.emit(item)
