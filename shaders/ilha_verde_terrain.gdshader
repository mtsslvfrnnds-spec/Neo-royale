shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D base_splatmap : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D detail_grass : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D detail_sand : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D detail_stone : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D detail_dirt : source_color, filter_linear_mipmap, repeat_enable;

// Normal maps pintados (OpenGL / Godot, tangent-space) derivados dos mesmos heightmaps
uniform sampler2D normal_grass : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_sand : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_stone : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_dirt : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool mobile_lite = false;
uniform float normal_strength : hint_range(0.0, 2.0) = 0.85;

uniform float detail_scale : hint_range(0.05, 0.6) = 0.24;
uniform float macro_scale : hint_range(0.01, 0.12) = 0.042;
uniform float detail_strength : hint_range(0.0, 1.0) = 0.88;
uniform float detail_fade_start : hint_range(15.0, 140.0) = 55.0;
uniform float detail_fade_end : hint_range(80.0, 420.0) = 240.0;
uniform float cliff_stone_strength : hint_range(0.0, 1.0) = 0.88;
uniform float sun_warmth : hint_range(0.0, 0.35) = 0.14;
uniform float roughness_base : hint_range(0.4, 1.0) = 0.92;
uniform float edge_breakup : hint_range(0.0, 1.0) = 0.75;

// Calibração Sausage Man: gramado verde-campo quente e estradas bege-areia quente
uniform vec3 meadow_grass_deep : source_color = vec3(0.185, 0.530, 0.265); // #2F8744 esmeralda estilizado Farlight 84
uniform vec3 meadow_grass_sun : source_color = vec3(0.415, 0.725, 0.285);  // #6AB949 verde luminoso ensolarado
uniform vec3 warm_dirt_road : source_color = vec3(0.845, 0.725, 0.490);    // #D7B97D areia dourada vibrante

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying float v_cam_dist;

vec3 blend_soft_light(vec3 base_c, vec3 blend_c) {
	vec3 low = 2.0 * base_c * blend_c + base_c * base_c * (1.0 - 2.0 * blend_c);
	vec3 high = sqrt(max(base_c, vec3(0.0001))) * (2.0 * blend_c - 1.0) + 2.0 * base_c * (1.0 - blend_c);
	return mix(low, high, step(vec3(0.5), blend_c));
}

vec3 blend_overlay(vec3 base_c, vec3 blend_c) {
	vec3 low = 2.0 * base_c * blend_c;
	vec3 high = 1.0 - 2.0 * (1.0 - base_c) * (1.0 - blend_c);
	return mix(low, high, step(vec3(0.5), base_c));
}

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	vec4 wp = MODEL_MATRIX * vec4(VERTEX, 1.0);
	v_world_pos = wp.xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 cam_pos = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	v_cam_dist = length(cam_pos - wp.xyz);
}

void fragment() {
	vec3 base = texture(base_splatmap, UV).rgb;
	if (mobile_lite) {
		// Caminho ultra-leve Farlight 84 mobile: apenas 2 texture fetches + variação macro solar barata
		float green_dom = clamp((base.g - max(base.r, base.b)) * 4.4, 0.0, 1.0);
		float dirt_m = clamp((base.r - base.g) * 5.8, 0.0, 1.0) * (1.0 - green_dom);
		float beach_m = smoothstep(3.8, 0.6, v_world_pos.y) * (1.0 - green_dom * 0.5);
		float slope = clamp(1.0 - clamp(v_world_normal.y, 0.0, 1.0), 0.0, 1.0);
		float cliff_w = smoothstep(0.16, 0.42, slope) * cliff_stone_strength;
		vec3 g_tex = texture(detail_grass, v_world_pos.xz * detail_scale).rgb;
		float g_luma = dot(g_tex, vec3(0.299, 0.587, 0.114));
		// Variação orgânica de manchas de sol no gramado (custo ~2 ops trig)
		float sun_patch = sin(v_world_pos.x * 0.032) * cos(v_world_pos.z * 0.029) * 0.5 + 0.5;
		vec3 grass_c = mix(meadow_grass_deep, meadow_grass_sun, clamp(g_luma * 0.85 + sun_patch * 0.35, 0.0, 1.0));
		vec3 col = mix(base * 0.92, grass_c, green_dom * 0.84);
		col = mix(col, warm_dirt_road * (0.86 + g_luma * 0.26), clamp(dirt_m * 0.80 + beach_m * 0.55, 0.0, 1.0));
		// Rocha estilizada com leve tom azul-ardósia nas sombras
		vec3 rock_c = mix(vec3(0.36, 0.41, 0.48), vec3(0.58, 0.57, 0.53), clamp(g_luma * 1.25, 0.0, 1.0));
		col = mix(col, rock_c, cliff_w * 0.84);
		ALBEDO = clamp(col, 0.0, 1.0);
		ROUGHNESS = mix(0.86, 0.72, cliff_w);
		SPECULAR = 0.10;
	} else {
	vec3 base_rich = pow(max(base, vec3(0.001)), vec3(1.25)) * 0.78;

	// World-space planar UVs: fine painterly strokes + rotated macro octave to break repetition
	vec2 uv_fine = v_world_pos.xz * detail_scale;
	vec2 uv_macro = v_world_pos.xz * macro_scale;
	vec2 uv_macro_rot = vec2(
		uv_macro.x * 0.8 - uv_macro.y * 0.6,
		uv_macro.x * 0.6 + uv_macro.y * 0.8
	) + vec2(1.73, 3.19);

	vec3 g_fine = texture(detail_grass, uv_fine).rgb;
	vec3 g_macro = texture(detail_grass, uv_macro_rot).rgb;
	vec3 grass_tex = mix(g_fine, g_macro, 0.30);

	vec3 s_fine = texture(detail_sand, uv_fine * 1.15).rgb;
	vec3 s_macro = texture(detail_sand, uv_macro_rot * 1.05).rgb;
	vec3 sand_tex = mix(s_fine, s_macro, 0.28);

	vec3 d_fine = texture(detail_dirt, uv_fine * 0.92).rgb;
	vec3 d_macro = texture(detail_dirt, uv_macro_rot * 0.95).rgb;
	vec3 dirt_tex = mix(d_fine, d_macro, 0.32);

	vec3 r_fine = texture(detail_stone, uv_fine * 0.72).rgb;
	vec3 r_macro = texture(detail_stone, uv_macro_rot * 0.78).rgb;
	vec3 stone_tex = mix(r_fine, r_macro, 0.36);

	// Smooth biome classification from base splatmap so all 12 POI colors & roads stay faithful
	float green_dom = clamp((base.g - max(base.r, base.b)) * 4.2, 0.0, 1.0);
	float warmth = clamp((base.r - base.b) * 2.4, 0.0, 1.0);
	float bright = dot(base, vec3(0.3333));

	float w_sand = smoothstep(0.56, 0.74, base.r) * smoothstep(0.50, 0.68, base.g) * smoothstep(0.08, 0.26, warmth) * (1.0 - green_dom * 0.8);
	w_sand = clamp(w_sand + smoothstep(3.0, 1.0, v_world_pos.y) * 0.45 * (1.0 - green_dom), 0.0, 1.0);

	float w_dirt = smoothstep(0.04, 0.20, base.r - base.g) * smoothstep(0.05, 0.22, base.g - base.b) * (1.0 - w_sand);
	// Estradas do splat são ocre médio (R>G>B, brilho ~0.50). A regra antiga lia só ~20% como terra
	// e misturava grama, deixando a estrada amarelada. Areia de praia é mais clara e fica preservada.
	float dirt_chroma = smoothstep(0.025, 0.070, base.r - base.g) * smoothstep(0.10, 0.22, base.g - base.b) * (1.0 - green_dom);
	float not_bright_sand = 1.0 - smoothstep(0.62, 0.72, bright) * (1.0 - smoothstep(0.055, 0.090, base.r - base.g));
	float road_dirt = dirt_chroma * not_bright_sand;
	float road_like = road_dirt * (1.0 - smoothstep(0.60, 0.70, bright));
	w_sand *= 1.0 - road_like;
	w_dirt = clamp(max(w_dirt, road_dirt), 0.0, 1.0);
	w_dirt *= 1.0 - w_sand * 0.85;
	float w_stone_flat = (1.0 - green_dom) * (1.0 - smoothstep(0.06, 0.20, warmth)) * smoothstep(0.22, 0.62, bright);
	float w_grass = clamp(green_dom + (1.0 - w_sand - w_dirt - w_stone_flat) * 0.65, 0.05, 1.0);
	w_grass *= 1.0 - clamp(w_dirt, 0.0, 1.0) * 0.82;

	// Ruído procedural suave para as bordas orgânicas
	float patch_n = value_noise(v_world_pos.xz * 0.085);
	float fine_stroke = value_noise(v_world_pos.xz * 1.40 + vec2(patch_n * 2.0));
	float edge_n = value_noise(v_world_pos.xz * 0.62 + vec2(7.3, 2.1));
	float tuft_n = value_noise(v_world_pos.xz * 2.6 + vec2(3.7, 9.1));

	// Automatic mossy stone on steep cliffs & hills using world normal slope
	float slope = clamp(1.0 - clamp(v_world_normal.y, 0.0, 1.0), 0.0, 1.0);
	float cliff_w = smoothstep(0.15, 0.42, slope) * cliff_stone_strength;

	// Distance-weighted painterly blending
	float dist_w = 1.0 - smoothstep(detail_fade_start, detail_fade_end, v_cam_dist);
	float strength = detail_strength * dist_w;

	// ---- Transição orgânica estrada <-> grama e areia <-> grama ----
	// Quebra a borda reta/borrada do splatmap com ruído, só perto da câmera (barato e sem cintilação longe)
	float breakup = edge_breakup * dist_w * (1.0 - cliff_w);
	float n_edge = (edge_n - 0.5) * 0.62 + (tuft_n - 0.5) * 0.26 + (fine_stroke - 0.5) * 0.12;
	float dirt_band = 4.0 * w_dirt * (1.0 - w_dirt);          // ~1 na borda da estrada
	float sand_band = 4.0 * w_sand * (1.0 - w_sand);
	float w_dirt_o = clamp(w_dirt + n_edge * breakup * dirt_band * 0.95, 0.0, 1.0);
	float w_sand_o = clamp(w_sand + n_edge * breakup * sand_band * 0.85, 0.0, 1.0);
	// tufinhos de grama invadindo a beirada: pequenas ilhas verdes dentro da faixa de transição
	float tuft_islands = smoothstep(0.56, 0.70, tuft_n * 0.65 + fine_stroke * 0.35);
	float dirt_fringe = 4.0 * w_dirt_o * (1.0 - w_dirt_o);
	float sand_fringe = 4.0 * w_sand_o * (1.0 - w_sand_o);
	w_dirt_o *= 1.0 - tuft_islands * dirt_fringe * breakup * 0.55;
	w_sand_o *= 1.0 - tuft_islands * sand_fringe * breakup * 0.45;
	float grass_gain = (w_dirt - w_dirt_o) + (w_sand - w_sand_o);
	w_dirt = w_dirt_o;
	w_sand = w_sand_o;
	w_grass = clamp(w_grass + grass_gain, 0.0, 1.0);

	float w_sum = max(w_grass + w_sand + w_dirt + w_stone_flat, 0.001);
	float grass_ratio = w_grass / w_sum;
	float dirt_ratio = w_dirt / w_sum;
	float sand_ratio = w_sand / w_sum;
	float stone_ratio = w_stone_flat / w_sum;

	// Calibra as texturas de detalhe de grama e estrada para a paleta quente Sausage Man preservando pinceladas
	float grass_luma = dot(grass_tex, vec3(0.299, 0.587, 0.114));
	vec3 grass_target = mix(meadow_grass_deep, meadow_grass_sun, smoothstep(0.22, 0.78, patch_n * 0.7 + fine_stroke * 0.3));
	vec3 grass_calibrated = grass_target * clamp(0.76 + (grass_luma - 0.42) * 0.85, 0.68, 1.24);

	float dirt_luma = dot(dirt_tex, vec3(0.299, 0.587, 0.114));
	vec3 dirt_calibrated = warm_dirt_road * clamp(0.84 + (dirt_luma - 0.45) * 0.65, 0.74, 1.16);

	vec3 detail_col = (
		grass_calibrated * w_grass +
		sand_tex * w_sand +
		dirt_calibrated * w_dirt +
		stone_tex * w_stone_flat
	) / w_sum;

	detail_col = mix(detail_col, stone_tex, cliff_w);

	// Faixa natural de terra batida na beirada da estrada (terra mais escura e compactada)
	float shoulder = dirt_fringe * (1.0 - tuft_islands) * breakup;
	detail_col = mix(detail_col, dirt_calibrated * vec3(0.93, 0.90, 0.84), shoulder * 0.35);
	// pedrinhas claras espalhadas na beirada (lê os seixos pintados da textura de terra)
	float pebble_mask = smoothstep(0.60, 0.74, dirt_luma) * max(dirt_fringe, sand_fringe * 0.6) * breakup;
	detail_col = mix(detail_col, mix(dirt_calibrated, vec3(0.86, 0.80, 0.66), 0.55), pebble_mask * 0.45);

	vec3 base_harmonized = mix(base_rich, grass_target, grass_ratio * (1.0 - cliff_w) * 0.72);
	base_harmonized = mix(base_harmonized, warm_dirt_road, dirt_ratio * (1.0 - cliff_w) * 0.78);

	vec3 detail_boosted = clamp((detail_col - vec3(0.46)) * 1.45 + vec3(0.5), 0.0, 1.0);
	vec3 blended = blend_overlay(base_harmonized, detail_boosted);
	vec3 soft_mix = blend_soft_light(base_harmonized, detail_col);
	vec3 close_col = mix(base_harmonized, mix(soft_mix, blended, 0.48), strength);

	// Presença direta das pinceladas e grãos de terra de perto, alinhada com a raiz da grama 3D
	close_col = mix(close_col, detail_col, strength * 0.58);

	// Manchas suaves de sol no prado (sem escurecer demais nem ficar artificial)
	float meadow_mod = mix(0.91, 1.09, patch_n * 0.65 + fine_stroke * 0.35);
	close_col *= mix(1.0, meadow_mod, (0.35 + dist_w * 0.45) * (1.0 - cliff_w));

	// Pedra esculpida nas encostas íngremes
	vec3 cliff_tint = mix(stone_tex * 0.90, stone_tex * (base_rich + vec3(0.36)), 0.42);
	close_col = mix(close_col, cliff_tint, cliff_w * (0.62 + 0.33 * dist_w));

	// Iluminação quente de campo (sombra oliva suave em vez de azul/ciano que causava contraste menta)
	vec3 sun_dir = normalize(vec3(0.40, 0.67, 0.62));
	float sun_facing = clamp(dot(v_world_normal, sun_dir) * 0.5 + 0.5, 0.0, 1.0);
	// Coesao Heroina: luz quente dourada nas cristas, sombra fria esmeralda/azul-ceu limpa
	vec3 warm_highlight = vec3(1.07, 1.02, 0.88);
	vec3 soft_shadow = vec3(0.84, 0.93, 0.97);
	vec3 mood_tint = mix(soft_shadow, warm_highlight, clamp(sun_facing + (patch_n - 0.5) * 0.24, 0.0, 1.0));
	close_col *= mix(vec3(1.0), mood_tint, sun_warmth * 1.65);

	// Saturação rica e natural (sem neon)
	float luma = dot(close_col, vec3(0.299, 0.587, 0.114));
	close_col = mix(vec3(luma), close_col, 1.08);


	float detail_luma = dot(detail_col, vec3(0.299, 0.587, 0.114));
	ALBEDO = clamp(close_col, 0.0, 1.0);

	// ---- Normal maps por bioma, mesmos pesos (bioma + encosta), com decaimento por distância ----
	vec3 n_g = texture(normal_grass, uv_fine).rgb;
	vec3 n_s = texture(normal_sand, uv_fine * 1.15).rgb;
	vec3 n_d = texture(normal_dirt, uv_fine * 0.92).rgb;
	vec3 n_r = texture(normal_stone, uv_fine * 0.72).rgb;
	vec3 n_blend = (n_g * w_grass + n_s * w_sand + n_d * w_dirt + n_r * w_stone_flat) / w_sum;
	n_blend = mix(n_blend, n_r, cliff_w);
	// seixos da beirada ganham um pouco mais de relevo
	n_blend = mix(n_blend, n_d, pebble_mask * 0.35);
	NORMAL_MAP = normalize(n_blend * 2.0 - 1.0) * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = normal_strength * dist_w;

	// Roughness: grama e terra bem foscas; seixos/pedras e areia úmida um pouco mais suaves ao sol
	float pebble_r = smoothstep(0.58, 0.74, dirt_luma) * dirt_ratio;
	float stone_r = clamp(stone_ratio + cliff_w, 0.0, 1.0);
	float rough = roughness_base - (detail_luma - 0.5) * 0.18 * dist_w;
	rough -= pebble_r * 0.10 * dist_w;
	rough -= stone_r * 0.05 * dist_w;
	rough += grass_ratio * 0.02 * dist_w;
	ROUGHNESS = clamp(rough, 0.72, 0.98);
	SPECULAR = 0.08;
	}
}
