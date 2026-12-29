shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform float wind_speed : hint_range(0.2, 5.0) = 1.65;
uniform float wind_strength : hint_range(0.0, 0.45) = 0.14;
uniform float wind_turbulence : hint_range(0.02, 0.5) = 0.085;
uniform float fade_start : hint_range(20.0, 220.0) = 95.0;
uniform float fade_end : hint_range(40.0, 300.0) = 165.0;
uniform float sun_tip_boost : hint_range(0.0, 0.6) = 0.22;
uniform float translucency : hint_range(0.0, 0.8) = 0.28;
uniform float roughness_value : hint_range(0.3, 1.0) = 0.84;

// Paleta verde-prado quente estilo Sausage Man (sem brilho branco/menta)
uniform vec3 grass_root_color : source_color = vec3(0.165, 0.380, 0.215); // #2A6137 raiz esmeralda fria (coesao Heroina)
uniform vec3 grass_body_color : source_color = vec3(0.290, 0.575, 0.265); // #4A9344 corpo verde limpo
uniform vec3 grass_tip_color : source_color = vec3(0.500, 0.760, 0.310);  // #80C24F ponta ensolarada limpa

varying float v_tip;
varying float v_wind_wave;
varying vec3 v_col;
varying float v_patch;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void vertex() {
	// UV.y goes 0.0 at ground root to 1.0 at blade/petal tip
	float h = clamp(UV.y, 0.0, 1.0);
	v_tip = h;
	v_col = COLOR.rgb;

	// Suaviza normais para cima: visual estilizado limpo sem vincos escuros duros
	NORMAL = normalize(mix(NORMAL, vec3(0.0, 1.0, 0.0), 0.78));

	vec3 inst_world = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 cam_pos = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float dist = length(cam_pos - inst_world);

	// Smooth distance shrink so distant grass/flowers vanish cleanly with zero pop or alpha cost
	float vis = 1.0 - smoothstep(fade_start, fade_end, dist);
	VERTEX *= vis;

	// Variação orgânica suave por touceira no campo
	v_patch = hash12(floor(inst_world.xz * 0.22)) * 0.14 - 0.07;

	// Onda de vento fluida pelo prado + tremulação leve nas pontas finas
	float spatial_wave = inst_world.x * wind_turbulence + inst_world.z * (wind_turbulence * 0.78);
	float phase = TIME * wind_speed + spatial_wave;
	float roll_wave = sin(phase) * 0.72 + sin(phase * 0.53 - inst_world.z * wind_turbulence * 0.45) * 0.28;

	float micro_phase = TIME * (wind_speed * 2.05) + inst_world.x * 1.13 + inst_world.z * 0.87 + VERTEX.x * 3.2;
	float tip_flutter = sin(micro_phase) * 0.22;

	float h2 = h * h;
	float bend_curve = mix(h2, h2 * h, 0.35);
	float bend = bend_curve * wind_strength * vis;
	float flutter_bend = (h2 * h) * (wind_strength * 0.42) * vis;

	float sway_x = roll_wave * bend + tip_flutter * flutter_bend;
	float sway_z = cos(phase * 0.71 + 0.6) * bend * 0.58 + cos(micro_phase * 0.85) * flutter_bend * 0.42;
	float dip_y = -abs(roll_wave) * bend * 0.18;

	v_wind_wave = clamp(roll_wave * 0.5 + 0.5, 0.0, 1.0);

	vec3 world_offset = vec3(sway_x, dip_y, sway_z);
	mat3 rot = mat3(MODEL_MATRIX);
	VERTEX += transpose(rot) * world_offset;
}

void fragment() {
	// Detecta se é lâmina de grama (verde dominante) ou pétala de flor colorida
	float is_grass = smoothstep(0.015, 0.12, v_col.g - max(v_col.r * 0.90, v_col.b));

	// Sombreamento estilizado em 3 degraus suaves (estilo Sausage Man):
	// Raiz #476E22 -> Corpo #6C9B34 -> Ponta #96C245, sem brilho branco/menta
	float h_shifted = clamp(v_tip + v_patch * 0.35, 0.0, 1.0);
	float step_root_body = smoothstep(0.18, 0.44, h_shifted);
	float step_body_tip = smoothstep(0.60, 0.86, h_shifted);

	vec3 meadow_col = mix(grass_root_color, grass_body_color, step_root_body);
	meadow_col = mix(meadow_col, grass_tip_color, step_body_tip * clamp(0.78 + sun_tip_boost, 0.0, 1.0));

	// Leve variação quente por touceira e pela passagem da onda de vento (sem lavar a cor)
	float tuft_mod = 1.0 + v_patch * 0.65 + (v_wind_wave - 0.5) * 0.06 * step_body_tip;
	meadow_col *= tuft_mod;

	// Preserva flores coloridas com sombreamento quente suave
	vec3 flower_col = v_col * mix(0.84, 1.06, smoothstep(0.15, 0.9, v_tip));
	vec3 final_col = mix(flower_col, meadow_col, is_grass);

	ALBEDO = clamp(final_col, 0.0, 1.0);
	ROUGHNESS = clamp(roughness_value, 0.45, 1.0);
	SPECULAR = 0.06;

	// Translucidez suave verde-dourada quente (sem estourar para branco ou menta)
	BACKLIGHT = final_col * vec3(0.95, 1.02, 0.58) * (translucency * 0.48) * smoothstep(0.32, 1.0, v_tip);
}
