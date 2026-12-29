shader_type spatial;
// Água azul-ciano estilizada (Fire on Water / Genshin / BotW): ondas suaves animadas,
// espuma branca perto das margens (depth texture com fallback procedural) e brilho fresnel.
// Compatível com Mobile e GL Compatibility.
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec4 shallow_color : source_color = vec4(0.14, 0.88, 0.92, 0.78);
uniform vec4 deep_color : source_color = vec4(0.03, 0.42, 0.86, 0.94);
uniform vec4 foam_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 horizon_color : source_color = vec4(0.62, 0.90, 0.98, 1.0);

uniform float wave_speed : hint_range(0.0, 5.0) = 0.8;
uniform float wave_amplitude : hint_range(0.0, 2.0) = 0.12;
uniform float wave_scale : hint_range(0.001, 2.0) = 0.08;

uniform float foam_distance : hint_range(0.01, 30.0) = 3.0;
uniform float foam_cutoff : hint_range(0.0, 1.0) = 0.5;
uniform float foam_noise_scale : hint_range(0.001, 5.0) = 0.35;
uniform float foam_speed : hint_range(0.0, 3.0) = 0.25;
// Espuma nas cristas das ondas (sempre disponível, mesmo sem depth texture).
uniform float crest_foam : hint_range(0.0, 1.0) = 0.35;
// Fallback procedural de margem: espuma em faixas ao redor de "shore_center" com raio "shore_radius".
// Usado quando a depth texture não está disponível (ou se force_procedural_shore = true).
uniform bool force_procedural_shore = false;
uniform vec2 shore_center = vec2(0.0, 0.0);
uniform float shore_radius : hint_range(0.0, 5000.0) = 0.0;
uniform float shore_band_width : hint_range(0.1, 100.0) = 14.0;

uniform float depth_fade_distance : hint_range(0.1, 60.0) = 5.0;
uniform float water_alpha : hint_range(0.0, 1.0) = 0.85;
uniform float fresnel_strength : hint_range(0.0, 1.0) = 0.35;
uniform float specular_strength : hint_range(0.0, 2.0) = 1.05;
uniform bool mobile_lite = false;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.05;

uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;

varying vec3 v_world;
varying float v_wave;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 3; i++) {
		v += value_noise(p) * amp;
		p = p * 2.03 + vec2(17.1, 9.2);
		amp *= 0.5;
	}
	return v;
}

float wave_height(vec2 p, float t) {
	float w = 0.0;
	w += sin(dot(p, vec2(1.0, 0.35)) * wave_scale * 6.2831853 + t) * 0.55;
	w += sin(dot(p, vec2(-0.45, 1.0)) * wave_scale * 9.1 + t * 1.27) * 0.30;
	w += sin(dot(p, vec2(0.7, -0.8)) * wave_scale * 14.3 - t * 0.83) * 0.15;
	return w;
}

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * wave_speed;
	float h = wave_height(world.xz, t);
	v_wave = h;
	VERTEX.y += h * wave_amplitude;

	// Normal aproximada pelas derivadas da onda.
	float e = 0.35;
	float hx = wave_height(world.xz + vec2(e, 0.0), t) - h;
	float hz = wave_height(world.xz + vec2(0.0, e), t) - h;
	vec3 n_world = normalize(vec3(-hx * wave_amplitude / e, 1.0, -hz * wave_amplitude / e));
	NORMAL = normalize((inverse(MODEL_MATRIX) * vec4(n_world, 0.0)).xyz);
	v_world = world;
}

void fragment() {
	float t = TIME * wave_speed;
	vec2 p = v_world.xz;
	if (mobile_lite) {
		// Água turquesa vibrante estilo Farlight 84: ZERO fbm / ZERO depth_texture (super rápida em 90Hz mobile!)
		float d_shore = shore_radius > 0.0 ? abs(length(p - shore_center) - shore_radius) : 40.0;
		float depth_f = smoothstep(0.0, max(shore_band_width * 2.8, 12.0), d_shore);
		vec3 col = mix(shallow_color.rgb, deep_color.rgb, depth_f);
		// Faixas de brilho de onda trigonométricas baratas
		float wband = sin(p.x * 0.19 + t * 1.1) * cos(p.y * 0.17 - t * 0.85);
		col = mix(col, shallow_color.rgb * 1.16, smoothstep(0.30, 0.90, wband) * 0.24 * (1.0 - depth_f * 0.45));
		// Espuma estilizada nas margens e cristas
		float shore_edge = shore_radius > 0.0 ? (1.0 - smoothstep(0.0, shore_band_width * 0.85, d_shore)) : 0.0;
		float foam_wave = sin(p.x * 0.45 + p.y * 0.35 + t * 1.6) * 0.5 + 0.5;
		float foam = clamp(max(smoothstep(0.42, 0.78, shore_edge + foam_wave * 0.25), smoothstep(0.65, 0.95, v_wave) * crest_foam * 0.6), 0.0, 1.0);
		// Fresnel azul-celeste + brilho especular do sol
		float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.2) * (fresnel_strength + 0.12);
		col = mix(col, horizon_color.rgb * 1.06, fres);
		col = mix(col, foam_color.rgb, foam * 0.92);
		ALBEDO = col;
		ALPHA = clamp(mix(mix(shallow_color.a, deep_color.a, depth_f) * water_alpha, 0.98, foam), 0.0, 1.0);
		ROUGHNESS = mix(0.05, 0.65, foam);
		SPECULAR = 0.85;
		METALLIC = 0.05;
		return;
	}

	// --- Profundidade da cena ---
	float raw_depth = texture(depth_texture, SCREEN_UV).x;
	// Forward+/Mobile usam reverse-Z (NDC z = depth); GL Compatibility usa NDC z = depth*2-1.
	// OUTPUT_IS_SRGB é true apenas no Compatibility.
	float ndc_z = OUTPUT_IS_SRGB ? raw_depth * 2.0 - 1.0 : raw_depth;
	vec4 view_pos = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, ndc_z, 1.0);
	view_pos.xyz /= view_pos.w;
	float scene_dist = -view_pos.z;
	float water_dist = -VERTEX.z;
	float depth_diff = scene_dist - water_dist;
	// Depth inválida (sem depth texture / céu não conta como margem): usa fallback.
	bool depth_ok = !force_procedural_shore && raw_depth > 0.0000001 && depth_diff > -0.05 && depth_diff < 5000.0;
	depth_diff = max(depth_diff, 0.0);

	float depth_factor;
	if (depth_ok) {
		depth_factor = clamp(depth_diff / depth_fade_distance, 0.0, 1.0);
	} else {
		// Sem profundidade: água mais rasa perto da margem procedural, profunda no resto.
		float d = abs(length(p - shore_center) - shore_radius);
		depth_factor = shore_radius > 0.0 ? clamp(d / (shore_band_width * 3.0), 0.0, 1.0) : 0.75;
	}
	depth_factor = smoothstep(0.0, 1.0, depth_factor);

	vec3 col = mix(shallow_color.rgb, deep_color.rgb, depth_factor);
	// Faixas suaves pintadas à mão acompanhando as ondas.
	float bands = sin(v_wave * 3.0 + fbm(p * wave_scale * 2.0 + t * 0.1) * 4.0);
	col = mix(col, shallow_color.rgb * 1.08, smoothstep(0.35, 0.95, bands) * 0.25 * (1.0 - depth_factor * 0.5));

	// --- Espuma ---
	float n = fbm(p * foam_noise_scale + vec2(TIME * foam_speed, -TIME * foam_speed * 0.6));
	float n2 = fbm(p * foam_noise_scale * 2.7 - vec2(TIME * foam_speed * 0.8, TIME * foam_speed * 0.3));
	float foam_noise = n * 0.65 + n2 * 0.35;

	float shore_foam = 0.0;
	if (depth_ok) {
		float edge = 1.0 - clamp(depth_diff / foam_distance, 0.0, 1.0);
		// Linhas de espuma que avançam e recuam suavemente.
		float pulse = 0.08 * sin(TIME * 1.3 + depth_diff * 2.0);
		shore_foam = smoothstep(foam_cutoff - 0.18, foam_cutoff + 0.18, edge + (foam_noise - 0.5) * 0.55 + pulse);
		// Filete branco fino bem na linha d'água.
		shore_foam = max(shore_foam, smoothstep(0.92, 1.0, edge) * 0.9);
	} else if (shore_radius > 0.0) {
		float d = abs(length(p - shore_center) - shore_radius);
		float edge = 1.0 - clamp(d / shore_band_width, 0.0, 1.0);
		shore_foam = smoothstep(foam_cutoff - 0.18, foam_cutoff + 0.18, edge + (foam_noise - 0.5) * 0.6);
	}

	float crest = smoothstep(0.55, 0.95, v_wave) * smoothstep(0.45, 0.75, foam_noise) * crest_foam;
	float foam = clamp(max(shore_foam, crest), 0.0, 1.0);

	// --- Fresnel e brilho ---
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0) * fresnel_strength;
	col = mix(col, horizon_color.rgb, fres);
	col = mix(col, foam_color.rgb, foam);

	float alpha = mix(shallow_color.a, deep_color.a, depth_factor) * water_alpha;
	if (depth_ok) {
		// Água bem rasa fica mais transparente para mostrar o fundo/areia.
		alpha *= mix(0.55, 1.0, clamp(depth_diff / max(foam_distance, 0.01), 0.0, 1.0));
	}
	alpha = mix(alpha, foam_color.a, foam);

	ALBEDO = col;
	ALPHA = clamp(alpha, 0.0, 1.0);
	ROUGHNESS = mix(roughness_value, 0.7, foam);
	SPECULAR = specular_strength * 0.5;
	METALLIC = 0.0;
}
