shader_type spatial;
// Jade — roupa dinâmica (barra da saia / barra do casaco) para GL Compatibility (Godot 4.8).
// Aplicado a Mat_Jade_Turquoise, Mat_Jade_CoatWhite e Mat_Jade_PinkAccent, preservando a cor e
// as propriedades originais de cada superfície (uniforms preenchidos pelo JadeDetailAnimator).
//
// Calibração na malha real de assets/characters/jade.glb (espaço local, pés y=0):
//   - barra da saia/casaco: CoatWhite y 0.584, Turquoise y 0.596, PinkAccent y 0.585
//   - cintura / quadril alto: y ~0.70 .. 0.76
//   - ABAIXO da barra existem peças das PERNAS com os mesmos materiais:
//       Turquoise y 0.28 .. 0.51 (meias/perneiras, ossos Shin/Thigh)
//       PinkAccent y 0.062 .. 0.105 (detalhe das botas) e y 0.30 .. 0.382 (meias)
//     Por isso a máscara é uma FAIXA: sobe de 0.545 até a barra (~0.585) e desce até 0
//     na cintura (~0.735). Canelas, botas, tronco, braços e mangas ficam firmes.
// Sem draw calls extras: substitui apenas o material das superfícies-alvo.
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec4 albedo_color : source_color = vec4(1.0);
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform bool use_texture = false;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.5;
uniform float metallic_value : hint_range(0.0, 1.0) = 0.0;
uniform float specular_value : hint_range(0.0, 1.0) = 0.5;

uniform float wind_strength : hint_range(0.0, 0.1) = 0.0075;
uniform float wind_speed : hint_range(0.0, 10.0) = 1.45;
// Velocidade aparente do ar no espaço local da malha (m/s), já suavizada pelo JadeDetailAnimator.
uniform vec3 motion_velocity = vec3(0.0);
uniform float motion_influence : hint_range(0.0, 0.02) = 0.0022;
uniform float motion_max_offset : hint_range(0.0, 0.1) = 0.022;
uniform float airflow_boost : hint_range(0.0, 4.0) = 0.0;

// Faixa da máscara (espaço local da malha).
uniform float leg_top_y = 0.545;
uniform float hem_y = 0.585;
uniform float waist_start_y = 0.625;
uniform float waist_end_y = 0.735;

void vertex() {
	float y = VERTEX.y;
	// 0 nas pernas (<= leg_top_y), 1 na barra, volta a 0 na cintura.
	float lower = smoothstep(leg_top_y, hem_y, y);
	float upper = 1.0 - smoothstep(waist_start_y, waist_end_y, y);
	float m = lower * upper;
	m = m * m * (3.0 - 2.0 * m) * 0.35 + m * 0.65;

	float t = TIME * wind_speed;
	float ang = atan(VERTEX.x, VERTEX.z);
	// Brisa ambiente: ondulação ao redor da saia + leve abertura/fechamento radial.
	float wave = sin(t * 1.25 + ang * 2.0) * 0.65 + sin(t * 2.05 + ang * 3.0 + 1.7) * 0.35;
	float flutter = sin(t * 2.6 + ang * 4.0 + VERTEX.y * 9.0) * 0.3;
	vec3 radial = vec3(VERTEX.x, 0.0, VERTEX.z);
	float rl = length(radial);
	radial = rl > 0.0001 ? radial / rl : vec3(0.0, 0.0, 1.0);
	vec3 breeze = radial * (wave * 0.8 + flutter) + vec3(sin(t * 0.9 + 0.3), 0.0, cos(t * 0.77)) * 0.35;

	// Movimento: a barra fica para trás em relação ao deslocamento; ao subir/cair (pulo) a barra atrasa em Y.
	vec3 mv = motion_velocity;
	vec3 inertia = -mv * motion_influence;
	float il = length(inertia);
	if (il > motion_max_offset) {
		inertia *= motion_max_offset / il;
	}
	float speed_n = clamp(length(mv) / 7.0, 0.0, 1.5);
	vec3 shake = radial * sin(t * 4.1 + ang * 3.0) * speed_n * 0.25;

	float boost = 1.0 + airflow_boost;
	vec3 offset = breeze * wind_strength * boost * m + (inertia + shake * wind_strength) * m;
	float ol = length(offset);
	float max_off = motion_max_offset + wind_strength * 1.8;
	if (ol > max_off) {
		offset *= max_off / ol;
	}
	VERTEX += offset;
}

void fragment() {
	vec4 base = albedo_color;
	if (use_texture) {
		base *= texture(albedo_texture, UV);
	}
	ALBEDO = base.rgb;
	ALPHA = base.a;
	ROUGHNESS = roughness_value;
	METALLIC = metallic_value;
	SPECULAR = specular_value;
}
