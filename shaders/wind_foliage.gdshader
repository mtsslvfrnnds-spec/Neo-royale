shader_type spatial;
// Vento suave + folhagem estilizada em 3 tons de verde (estilo Sausage Man) para copas de árvores.
// Compatível com Mobile e GL Compatibility (sem recursos exclusivos de Forward+).
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx, depth_draw_opaque;

uniform vec4 albedo_color : source_color = vec4(0.357, 0.651, 0.141, 1.0);
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform bool use_texture = false;
// Recorte de alpha para folhas/grama em cartões (0 = desligado).
uniform float alpha_scissor_threshold : hint_range(0.0, 1.0) = 0.0;

uniform float wind_strength : hint_range(0.0, 2.0) = 0.18;
uniform float wind_speed : hint_range(0.0, 10.0) = 1.6;
uniform vec2 wind_direction = vec2(1.0, 0.35);
uniform float sway_frequency : hint_range(0.0, 4.0) = 0.35;
uniform float height_influence : hint_range(0.2, 6.0) = 1.6;
// 0 = UV.y (1 na base), 1 = UV.y (0 na base), 2 = VERTEX.y normalizado pela altura da malha.
uniform int anchor_mode : hint_range(0, 2) = 1;
uniform float mesh_height : hint_range(0.01, 50.0) = 1.0;
uniform float mesh_base_y = 0.0;
uniform float flutter_strength : hint_range(0.0, 1.0) = 0.25;

uniform vec4 tip_tint : source_color = vec4(0.561, 0.820, 0.208, 1.0);
uniform float tip_tint_strength : hint_range(0.0, 1.0) = 0.35;
uniform float color_variation : hint_range(0.0, 1.0) = 0.10;

// 3 tons de verde estilizado vibrante guiados pelo sol e altura da copa (Sausage Man)
uniform vec3 foliage_top_color : source_color = vec3(0.561, 0.820, 0.208);    // #8FD135
uniform vec3 foliage_mid_color : source_color = vec3(0.357, 0.651, 0.141);    // #5BA624
uniform vec3 foliage_shadow_color : source_color = vec3(0.192, 0.420, 0.098); // #316B19
uniform vec3 sun_direction = vec3(0.42, 0.78, 0.46);
uniform float cluster_scale : hint_range(0.5, 12.0) = 3.4;

uniform float roughness_value : hint_range(0.0, 1.0) = 0.88;
uniform float specular_value : hint_range(0.0, 1.0) = 0.08;
uniform float translucency : hint_range(0.0, 1.0) = 0.22;

varying float v_height;
varying float v_variation;
varying vec3 v_world_normal;
varying vec3 v_world_pos;
varying vec3 v_local_pos;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// Textura procedural leve de tufos de folhas em 3D (triplanar simplificado) para quebrar aspecto de bola lisa
float leaf_cluster_pattern(vec3 p) {
	float n_xy = noise2(p.xy * cluster_scale);
	float n_zy = noise2(p.zy * cluster_scale + vec2(4.7, 1.9));
	float n_xz = noise2(p.xz * (cluster_scale * 1.15) + vec2(2.3, 6.1));
	float macro_tuft = (n_xy + n_zy + n_xz) * 0.3333;

	float fine_a = noise2((p.xy + p.zy) * (cluster_scale * 2.35) + vec2(macro_tuft * 1.6));
	float fine_b = noise2((p.xz + p.yx) * (cluster_scale * 2.85) + vec2(3.1, 5.4));
	float micro_leaf = (fine_a + fine_b) * 0.5;

	return macro_tuft * 0.62 + micro_leaf * 0.38;
}

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec2 dir = wind_direction;
	float dir_len = length(dir);
	dir = dir_len > 0.0001 ? dir / dir_len : vec2(1.0, 0.0);

	float h;
	if (anchor_mode == 0) {
		h = 1.0 - UV.y;
	} else if (anchor_mode == 1) {
		h = UV.y;
	} else {
		h = (VERTEX.y - mesh_base_y) / max(mesh_height, 0.001);
	}
	h = clamp(h, 0.0, 1.0);
	float mask = pow(h, height_influence);
	v_height = h;
	v_local_pos = VERTEX;

	float obj_phase = hash12(floor(origin.xz * 0.37) + vec2(origin.y * 0.13)) * 6.2831853;
	float spatial = dot(origin.xz + VERTEX.xz * 0.5, dir) * sway_frequency;
	float t = TIME * wind_speed;
	float wave = sin(t + spatial + obj_phase);
	wave += 0.45 * sin(t * 1.73 + spatial * 2.1 + obj_phase * 1.3);
	wave += 0.2 * sin(t * 0.41 + obj_phase * 0.7);
	float flutter = sin(t * 4.3 + VERTEX.x * 7.0 + VERTEX.z * 5.0 + obj_phase) * flutter_strength;

	float sway = (wave * 0.6 + flutter * 0.25) * wind_strength * mask;
	float lean = 0.35 * wind_strength * mask * (0.6 + 0.4 * sin(t * 0.37 + obj_phase));

	vec3 offset_world = vec3(dir.x, 0.0, dir.y) * (sway + lean);
	vec2 side = vec2(-dir.y, dir.x);
	offset_world += vec3(side.x, 0.0, side.y) * sway * 0.25;
	offset_world.y -= abs(sway) * 0.3 * mask;

	mat3 inv_basis = inverse(mat3(MODEL_MATRIX));
	VERTEX += inv_basis * offset_world;

	v_variation = hash12(origin.xz * 0.91) * 2.0 - 1.0;
	v_world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float alpha = albedo_color.a;
	vec3 tex_rgb = vec3(1.0);
	if (use_texture) {
		vec4 tex = texture(albedo_texture, UV);
		tex_rgb = tex.rgb;
		alpha = albedo_color.a * tex.a;
	}
	if (alpha_scissor_threshold > 0.0 && alpha < alpha_scissor_threshold) {
		discard;
	}

	// Padrão procedural de folhas agrupadas (quebra qualquer aspecto de esfera/bola lisa)
	float clusters = leaf_cluster_pattern(v_world_pos * 0.55 + v_local_pos * 0.45);
	float leaf_crevice = smoothstep(0.24, 0.44, clusters);
	float leaf_speck = smoothstep(0.68, 0.86, clusters);

	// Direção do sol + altura na copa determinam os 3 tons de verde vibrante
	vec3 n_world = normalize(v_world_normal);
	vec3 s_dir = normalize(sun_direction);
	float sun_dot = dot(n_world, s_dir) * 0.5 + 0.5;
	float canopy_lit = clamp(sun_dot * 0.62 + v_height * 0.38 + (clusters - 0.5) * 0.32, 0.0, 1.0);

	// 3 degraus suaves: sombra inferior #316B19 -> meio #5BA624 -> topo verde-limão #8FD135
	float band_mid = smoothstep(0.26, 0.48, canopy_lit);
	float band_top = smoothstep(0.60, 0.80, canopy_lit);

	vec3 col = mix(foliage_shadow_color, foliage_mid_color, band_mid);
	col = mix(col, foliage_top_color, band_top);

	// Pequenos bolsões sombreados entre tufos e pontinhas iluminadas
	col *= mix(0.84, 1.04, leaf_crevice);
	col = mix(col, foliage_top_color * 1.05, leaf_speck * band_mid * 0.28);

	// Integra textura opcional (se usada) e leve variação por árvore
	if (use_texture) {
		float tex_luma = clamp(dot(tex_rgb, vec3(0.299, 0.587, 0.114)), 0.55, 1.25);
		col *= mix(vec3(tex_luma), tex_rgb, 0.35);
	}
	col *= 1.0 + v_variation * color_variation;

	ALBEDO = clamp(col, 0.0, 1.0);
	ALPHA = alpha;
	ROUGHNESS = clamp(roughness_value, 0.65, 1.0);
	SPECULAR = specular_value;
	// Translucidez quente suave apenas nas áreas iluminadas da copa
	BACKLIGHT = col * vec3(0.95, 1.05, 0.55) * translucency * smoothstep(0.25, 1.0, canopy_lit);
}
