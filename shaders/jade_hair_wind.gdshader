shader_type spatial;
// Jade — cabelo dinâmico (micro-animação de detalhamento) para GL Compatibility (Godot 4.8).
// Preserva a aparência base de Mat_Jade_Hair (albedo, roughness, metallic, textura opcional).
// Deslocamento de vértices mascarado pela distância até a raiz do cabelo, calibrado na malha real
// de assets/characters/jade.glb (espaço local da malha, pés y=0, +Z = frente da Jade):
//   - pontas traseiras: y 1.059 .. 1.10 (z < -0.17)
//   - franja / mechas laterais: y ~1.10 .. 1.30
//   - raiz / couro cabeludo: y ~1.40 .. 1.47 (fica firme)
//   - ahoge no topo: y 1.475 .. 1.548 (x 0.00 .. 0.107)
// Sem draw calls extras: substitui apenas o material da superfície do cabelo.
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec4 albedo_color : source_color = vec4(0.84, 0.88, 0.93, 1.0);
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform bool use_texture = false;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.48;
uniform float metallic_value : hint_range(0.0, 1.0) = 0.0;
uniform float specular_value : hint_range(0.0, 1.0) = 0.5;

uniform float wind_strength : hint_range(0.0, 0.1) = 0.011;
uniform float wind_speed : hint_range(0.0, 10.0) = 1.7;
// Velocidade aparente do ar no espaço local da malha (m/s), já suavizada pelo JadeDetailAnimator.
uniform vec3 motion_velocity = vec3(0.0);
uniform float motion_influence : hint_range(0.0, 0.02) = 0.0026;
uniform float motion_max_offset : hint_range(0.0, 0.1) = 0.024;
// Ganho extra durante a queda livre / paraquedas (vento forte de cima).
uniform float airflow_boost : hint_range(0.0, 4.0) = 0.0;

// Calibração da máscara (espaço local da malha).
uniform float hair_root_y = 1.405;
uniform float hair_tip_y = 1.06;
uniform float ahoge_base_y = 1.462;
uniform float ahoge_tip_y = 1.548;

varying float v_mask;

float hair_mask(vec3 p) {
	// Mechas pendentes: 0 na raiz, 1 nas pontas (traseiras chegam a ~1.06).
	float hang = clamp((hair_root_y - p.y) / max(hair_root_y - hair_tip_y, 0.001), 0.0, 1.0);
	hang = hang * hang * (3.0 - 2.0 * hang);
	hang = pow(hang, 1.25);
	// Topo da cabeça (acima da raiz) fica firme, exceto o ahoge.
	hang *= 1.0 - smoothstep(hair_root_y + 0.005, hair_root_y + 0.05, p.y);
	// Franja e mechas laterais: reforço leve nas pontas frontais/laterais (sem mexer na raiz).
	float front_side = max(smoothstep(0.05, 0.14, p.z), smoothstep(0.17, 0.25, abs(p.x)));
	float bang_band = smoothstep(1.08, 1.16, p.y) * (1.0 - smoothstep(1.30, 1.39, p.y));
	hang = clamp(hang + front_side * bang_band * 0.18 * hang, 0.0, 1.0);
	// Ahoge: nasce em ~1.462 e balança até a ponta em ~1.548.
	float ahoge = clamp((p.y - ahoge_base_y) / max(ahoge_tip_y - ahoge_base_y, 0.001), 0.0, 1.0);
	ahoge = ahoge * ahoge * (3.0 - 2.0 * ahoge);
	return max(hang, ahoge * 0.9);
}

void vertex() {
	float m = hair_mask(VERTEX);
	v_mask = m;
	float t = TIME * wind_speed;
	// Fase varia com a posição: mechas diferentes não balançam em sincronia perfeita.
	float ph = VERTEX.x * 9.0 + VERTEX.z * 7.0 + VERTEX.y * 4.0;
	float sway_x = sin(t * 1.35 + ph) * 0.75 + sin(t * 2.31 + ph * 1.7 + 1.1) * 0.25;
	float sway_z = cos(t * 1.12 + ph * 0.8 + 0.6) * 0.7 + sin(t * 1.93 + ph * 1.3) * 0.3;
	float flutter = sin(t * 3.7 + ph * 2.2);
	// Ahoge tem um balanço próprio, um pouco mais rápido e vertical.
	float ahoge_w = smoothstep(ahoge_base_y, ahoge_base_y + 0.05, VERTEX.y);
	float ahoge_sway = sin(t * 2.05 + 0.4) * 0.6 + sin(t * 3.3) * 0.25;

	vec3 breeze = vec3(sway_x, 0.0, sway_z * 0.8);
	breeze.x = mix(breeze.x, ahoge_sway, ahoge_w);
	breeze.y = mix(flutter * 0.12, ahoge_sway * 0.35, ahoge_w);

	// Inércia: o cabelo fica para trás em relação ao movimento (atraso), com leve tremor.
	vec3 mv = motion_velocity;
	float mv_len = length(mv);
	vec3 inertia = -mv * motion_influence;
	float il = length(inertia);
	if (il > motion_max_offset) {
		inertia *= motion_max_offset / il;
	}
	// Tremor secundário proporcional à velocidade (corrida / giro rápido).
	float speed_n = clamp(mv_len / 7.0, 0.0, 1.5);
	vec3 shake = vec3(sin(t * 4.3 + ph), 0.0, cos(t * 3.9 + ph * 1.4)) * speed_n * 0.22;

	float boost = 1.0 + airflow_boost;
	vec3 offset = (breeze * wind_strength * boost + (inertia + shake * wind_strength) * m) * m;
	// Limite de segurança para nunca atravessar a cabeça.
	float ol = length(offset);
	float max_off = motion_max_offset + wind_strength * 1.6;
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
