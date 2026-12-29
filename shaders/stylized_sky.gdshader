shader_type sky;
render_mode use_debanding;

// Neo Royale — céu estilizado tropical dourado (Battle Royale anime).
// 100% procedural (sem texturas), compatível com GL Compatibility / llvmpipe / mobile.

uniform vec3 zenith_color : source_color = vec3(0.03, 0.22, 0.72);
uniform vec3 mid_color : source_color = vec3(0.08, 0.50, 0.96);
uniform vec3 horizon_color : source_color = vec3(0.32, 0.80, 0.99);
uniform vec3 horizon_warm_color : source_color = vec3(1.0, 0.72, 0.46);
uniform vec3 horizon_cyan_color : source_color = vec3(0.34, 0.88, 0.98);
uniform vec3 ground_color : source_color = vec3(0.30, 0.58, 0.92);
uniform vec3 sun_color : source_color = vec3(1.0, 0.96, 0.82);
uniform vec3 sun_halo_color : source_color = vec3(1.0, 0.74, 0.40);

uniform vec3 fallback_sun_dir = vec3(0.61, 0.41, -0.68);

uniform float sun_disc_size : hint_range(0.001, 0.1) = 0.034;
uniform float sun_disc_intensity : hint_range(0.0, 8.0) = 2.2;
uniform float sun_halo_strength : hint_range(0.0, 2.0) = 1.15;

uniform bool mobile_lite = false;
uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.40;
uniform float cloud_speed : hint_range(0.0, 0.1) = 0.004;
uniform float cloud_opacity : hint_range(0.0, 1.0) = 0.97;
uniform vec3 cloud_lit_color : source_color = vec3(0.93, 0.94, 0.97);
uniform vec3 cloud_shadow_color : source_color = vec3(0.50, 0.62, 0.86);
uniform vec3 cloud_warm_color : source_color = vec3(1.0, 0.82, 0.64);

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float amp = 0.5;
	mat2 rot = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	for (int i = 0; i < 5; i++) {
		v += amp * vnoise(p);
		p = rot * p * 2.02 + vec2(1.7, 9.2);
		amp *= 0.5;
	}
	return v;
}

// Camada de nuvens projetada num plano acima da câmera (perspectiva natural, sem esticar no zênite).
vec2 plane_uv(vec3 dir) {
	float py = max(dir.y, 0.0) + 0.22;
	return dir.xz / py;
}

// Cúmulos estilizados pintados à mão: massas arredondadas, borda macia porém definida.
float cumulus(vec2 uv, float cov, float soft) {
	vec2 w = vec2(vnoise(uv * 0.8 + 3.1), vnoise(uv * 0.8 + 8.7)) - 0.5;
	float n = fbm(uv + w * 0.45);
	float edge = 0.66 - cov * 0.42;
	float puff = smoothstep(edge, edge + soft, n);
	puff = smoothstep(0.08, 0.92, puff);
	return puff;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	vec3 sun_dir = fallback_sun_dir;
	if (LIGHT0_ENABLED) {
		sun_dir = LIGHT0_DIRECTION;
	}
	sun_dir = normalize(sun_dir);

	float h = dir.y;
	float up = clamp(h, 0.0, 1.0);
	float sun_dot = dot(dir, sun_dir);
	float sun_side = clamp(sun_dot * 0.5 + 0.5, 0.0, 1.0);

	// --- Gradiente: zênite cerúleo profundo -> azul vivo -> horizonte azul saturado
	vec3 col = mix(mid_color, zenith_color, smoothstep(0.15, 0.95, pow(up, 0.8)));
	float horizon_band = 1.0 - smoothstep(0.0, 0.38, up);
	col = mix(col, horizon_color, horizon_band * 0.9);

	// --- Horizonte: ciano-azulado longe do sol, pêssego/dourado perto do sol
	float horiz_glow = pow(1.0 - clamp(abs(h), 0.0, 1.0), 6.0);
	float sun_prox = pow(sun_side, 3.0);
	vec3 glow_tint = mix(horizon_cyan_color, horizon_warm_color, sun_prox);
	col = mix(col, glow_tint, horiz_glow * (0.35 + 0.6 * sun_prox));

	// --- Halo dourado ao redor do sol
	float halo_wide = pow(max(sun_dot, 0.0), 5.0);
	float halo_tight = pow(max(sun_dot, 0.0), 40.0);
	col += sun_halo_color * halo_wide * sun_halo_strength * 0.22;
	col += sun_halo_color * halo_tight * sun_halo_strength * 0.5;

	// --- Disco solar nítido
	float ang = acos(clamp(sun_dot, -1.0, 1.0));
	float disc = 1.0 - smoothstep(sun_disc_size * 0.85, sun_disc_size * 1.08, ang);
	float disc_rim = 1.0 - smoothstep(sun_disc_size, sun_disc_size * 2.6, ang);

	// disco solar desenhado antes das nuvens, para cúmulos poderem cobri-lo
	col += sun_color * disc * sun_disc_intensity;
	col += sun_halo_color * disc_rim * 0.30;

	// --- Nuvens em camadas
	float cloud_mask = 0.0;
	if (h > -0.03 && mobile_lite) {
		// Caminho ultra-leve mobile: apenas 2 vnoise por pixel (14x mais rapido que 28 vnoise!)
		float t = TIME * cloud_speed;
		vec2 base = plane_uv(dir);
		vec2 uv1 = base * 1.15 + vec2(t, 0.0);
		float n_fast = vnoise(uv1) * 0.65 + vnoise(uv1 * 2.1 + vec2(3.7, 1.9)) * 0.35;
		float edge = 0.64 - cloud_coverage * 0.38;
		float c1 = smoothstep(edge, edge + 0.18, n_fast);
		float horizon_fade = smoothstep(-0.02, 0.08, h);
		float aerial = 1.0 - smoothstep(0.02, 0.28, h);
		vec3 c_col = mix(cloud_shadow_color, cloud_lit_color, smoothstep(0.3, 0.85, n_fast));
		c_col = mix(c_col, mix(horizon_color, glow_tint, sun_prox * 0.5), aerial * 0.5);
		float a1 = c1 * cloud_opacity * 0.92 * horizon_fade;
		col = mix(col, c_col, a1);
		cloud_mask = a1;
	} else if (h > -0.03) {
		float t = TIME * cloud_speed;
		vec2 base = plane_uv(dir);

		// Camada 1: cúmulos grandes
		vec2 uv1 = base * 1.25 + vec2(t * 1.0, 0.0);
		float c1 = cumulus(uv1, cloud_coverage, 0.16);
		float c1_top = cumulus(uv1 + vec2(0.0, 0.10), cloud_coverage, 0.16);
		float shade1 = clamp(0.55 + (c1 - c1_top) * 1.6, 0.0, 1.0);

		// Camada 2: cúmulos médios, mais altos
		vec2 uv2 = base * 2.3 + vec2(4.2 + t * 1.4, 1.3);
		float c2 = cumulus(uv2, cloud_coverage * 0.72, 0.14);
		float c2_top = cumulus(uv2 + vec2(0.0, 0.09), cloud_coverage * 0.72, 0.14);
		float shade2 = clamp(0.55 + (c2 - c2_top) * 1.6, 0.0, 1.0);

		float horizon_fade = smoothstep(-0.02, 0.07, h);
		// perspectiva: nuvens perto do horizonte ficam mais azuladas (atmosfera)
		float aerial = 1.0 - smoothstep(0.02, 0.28, h);
		float warm_amt = pow(sun_side, 3.0) * (1.0 - smoothstep(0.04, 0.45, h));

		vec3 c1_col = mix(cloud_shadow_color, cloud_lit_color, shade1);
		c1_col = mix(c1_col, cloud_warm_color, warm_amt * 0.65);
		c1_col += sun_halo_color * halo_tight * 0.45;
		c1_col = mix(c1_col, mix(horizon_color, glow_tint, sun_prox * 0.6), aerial * 0.55);

		vec3 c2_col = mix(cloud_shadow_color * 1.04, cloud_lit_color, shade2);
		c2_col = mix(c2_col, cloud_warm_color, warm_amt * 0.55);
		c2_col = mix(c2_col, mix(horizon_color, glow_tint, sun_prox * 0.6), aerial * 0.45);

		float a1 = c1 * cloud_opacity * horizon_fade;
		float a2 = c2 * cloud_opacity * 0.85 * horizon_fade * smoothstep(0.05, 0.25, h) * (1.0 - c1 * 0.7);

		col = mix(col, c1_col, a1);
		col = mix(col, c2_col, a2);
		cloud_mask = clamp(a1 + a2, 0.0, 1.0);
	}

	// brilho do sol vazando por nuvens finas (o disco em si fica atrás das nuvens)
	col += sun_color * disc * sun_disc_intensity * 0.25 * (1.0 - cloud_mask);

	// --- Abaixo do horizonte: azul atmosférico distante
	if (h < 0.0) {
		float below = smoothstep(0.0, -0.30, h);
		vec3 g = mix(horizon_color, ground_color, below);
		col = mix(col, g, smoothstep(0.0, -0.03, h));
	}

	COLOR = col;
}
