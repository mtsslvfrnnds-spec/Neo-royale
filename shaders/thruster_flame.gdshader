shader_type spatial;
// Neo Royale — Drop Ship: fogo/plasma estilizado de propulsor a jato.
// Compatível com gl_compatibility, Mobile e Forward+ (sem recursos exclusivos de Forward+).
// Convenção de malha: UV.y = 0.0 no bocal -> 1.0 na ponta da cauda (cones);
// para o disco do bocal (disc_mode = true) UV é planar 0..1 com centro em 0.5.
render_mode blend_add, unshaded, cull_disabled, depth_draw_never;

group_uniforms Cores;
uniform vec4 core_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 mid_color : source_color = vec4(0.2196, 0.7412, 0.9725, 1.0);
uniform vec4 outer_color : source_color = vec4(0.1451, 0.3882, 0.9216, 1.0);
uniform vec4 tail_accent_color : source_color = vec4(1.0, 0.6196, 0.1725, 1.0);
// Posição (UV.y) onde o núcleo branco termina e onde o ciano domina.
uniform float core_end : hint_range(0.01, 0.9) = 0.22;
uniform float mid_end : hint_range(0.05, 1.0) = 0.62;
// Quanto do acento laranja-dourado aparece nas bordas/cauda (0 = só azul-plasma).
uniform float tail_accent_amount : hint_range(0.0, 1.0) = 0.55;
// Brilho próprio do acento nas bordas (halo quente visível mesmo com borda suave).
uniform float tail_accent_glow : hint_range(0.0, 3.0) = 0.0;

group_uniforms Intensidade;
uniform float thrust_intensity : hint_range(0.0, 1.5) = 1.0;
uniform float time_offset : hint_range(0.0, 100.0) = 0.0;
uniform float brightness : hint_range(0.0, 8.0) = 1.6;
uniform float opacity : hint_range(0.0, 1.0) = 1.0;
uniform float pulse_speed : hint_range(0.0, 40.0) = 9.0;
uniform float pulse_amount : hint_range(0.0, 1.0) = 0.12;

group_uniforms MachDiamonds;
uniform float shock_diamond_count : hint_range(0.0, 24.0) = 6.0;
uniform float shock_diamond_intensity : hint_range(0.0, 4.0) = 1.2;
uniform float shock_diamond_speed : hint_range(0.0, 30.0) = 7.0;
uniform float shock_diamond_sharpness : hint_range(0.5, 12.0) = 3.5;

group_uniforms Turbulencia;
uniform float noise_scale : hint_range(0.1, 30.0) = 5.0;
uniform float noise_speed : hint_range(0.0, 20.0) = 3.2;
uniform float turbulence_strength : hint_range(0.0, 1.0) = 0.45;
uniform float vertex_turbulence : hint_range(0.0, 0.5) = 0.06;

group_uniforms Bordas;
uniform float fresnel_power : hint_range(0.1, 8.0) = 1.6;
uniform float edge_softness : hint_range(0.0, 1.0) = 0.75;
uniform float length_fade_power : hint_range(0.1, 8.0) = 1.8;
uniform float root_fade : hint_range(0.0, 0.5) = 0.04;
// 0 = cone (volume visto de lado), 1 = disco de brilho do bocal.
uniform bool disc_mode = false;
uniform bool mobile_lite = false;

varying float v_pulse;
varying float v_time;

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float value_noise(vec2 p) {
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
	for (int i = 0; i < 4; i++) {
		v += amp * value_noise(p);
		p = p * 2.07 + vec2(13.7, 7.1);
		amp *= 0.5;
	}
	return v;
}

void vertex() {
	v_time = TIME + time_offset;
	float thrust = clamp(thrust_intensity, 0.0, 1.5);
	float pulse = sin(v_time * pulse_speed) * 0.6 + sin(v_time * pulse_speed * 2.37 + 1.3) * 0.4;
	v_pulse = 1.0 + pulse * pulse_amount * (0.5 + 0.5 * thrust);

	if (!disc_mode && !mobile_lite) {
		float along = UV.y;
		// Fluxo de calor correndo para a cauda.
		vec2 np = vec2(UV.x * noise_scale, along * noise_scale * 0.8 - v_time * noise_speed);
		float n = fbm(np) - 0.5;
		// Compressão/expansão sutil dos anéis de choque.
		float shock = sin((along * shock_diamond_count - v_time * shock_diamond_speed) * TAU);
		float radial = n * vertex_turbulence * along * (0.4 + thrust) + shock * vertex_turbulence * 0.35 * along;
		VERTEX += NORMAL * radial;
		// Tremulação longitudinal da ponta.
		VERTEX.z += n * vertex_turbulence * 0.6 * along * along;
	}
}

void fragment() {
	float thrust = clamp(thrust_intensity, 0.0, 1.5);
	float thrust_vis = smoothstep(0.0, 0.25, thrust) * (0.35 + 0.65 * thrust);

	if (mobile_lite) {
		if (disc_mode) {
			float r = length(UV - vec2(0.5)) * 2.0;
			float disc = pow(1.0 - smoothstep(0.0, 1.0, r), 1.6);
			ALBEDO = mix(mid_color.rgb, core_color.rgb, disc) * brightness * v_pulse;
			ALPHA = disc * opacity * thrust_vis;
		} else {
			float along = UV.y;
			float fade = smoothstep(0.0, max(root_fade, 0.001), along) * pow(1.0 - along, length_fade_power);
			vec3 c = mix(core_color.rgb, mid_color.rgb, smoothstep(0.0, core_end + 0.15, along));
			c = mix(c, outer_color.rgb, smoothstep(core_end, mid_end, along));
			ALBEDO = c * brightness * v_pulse * (0.6 + 0.4 * thrust);
			ALPHA = fade * opacity * thrust_vis * 0.85;
		}
	} else if (disc_mode) {
		vec2 c = UV - vec2(0.5);
		float r = length(c) * 2.0;
		float ang = atan(c.y, c.x);
		float n = fbm(vec2(ang * 1.2, r * noise_scale * 0.5 - v_time * noise_speed));
		float disc = 1.0 - smoothstep(0.0, 1.0, r);
		disc = pow(disc, 1.0 + edge_softness * 1.5);
		float hot = pow(1.0 - smoothstep(0.0, 0.55, r), 1.5);
		vec3 col = mix(mid_color.rgb, core_color.rgb, hot);
		col = mix(outer_color.rgb, col, smoothstep(0.55, 0.95, 1.0 - r) * 0.6 + 0.4);
		float flick = 0.85 + 0.3 * n;
		ALBEDO = col * brightness * thrust_vis * v_pulse * flick * (0.6 + 1.2 * hot);
		ALPHA = disc * opacity * thrust_vis;
	} else {
		float along = clamp(UV.y, 0.0, 1.0);

		// Turbulência de calor fluindo para trás, distorcendo a coordenada longitudinal.
		vec2 flow = vec2(UV.x * noise_scale, along * noise_scale - v_time * noise_speed);
		float n1 = fbm(flow);
		float n2 = fbm(flow * 1.9 + vec2(5.2, -v_time * noise_speed * 0.7));
		float turb = (n1 - 0.5) * turbulence_strength;
		float warped = clamp(along + turb * 0.25 * (0.3 + along), 0.0, 1.0);

		// Gradiente térmico ao longo do eixo.
		float to_mid = smoothstep(0.0, core_end, warped);
		float to_outer = smoothstep(core_end, mid_end, warped);
		float to_tail = smoothstep(mid_end, 1.0, warped);
		vec3 col = mix(core_color.rgb, mid_color.rgb, to_mid);
		col = mix(col, outer_color.rgb, to_outer);

		// Bordas suaves: faces de frente para a câmera = interior do volume (mais quente).
		float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
		float body = pow(facing, fresnel_power);
		float edge = 1.0 - body;
		float soft_edge = mix(1.0, body, edge_softness);

		// Acento laranja-dourado nas bordas e na cauda, misturado ao azul-plasma.
		float accent = tail_accent_amount * clamp(edge * 0.9 + to_tail * 0.85, 0.0, 1.0) * smoothstep(0.12, 0.55, along);
		col = mix(col, tail_accent_color.rgb, min(accent * 1.0, 0.92));
		// Interior mais branco-quente.
		col = mix(col, core_color.rgb, pow(body, 2.0) * (1.0 - to_outer) * 0.55);

		// Anéis de choque (Mach diamonds): picos luminosos nítidos que viajam pela chama.
		float phase = along * shock_diamond_count - v_time * shock_diamond_speed + turb * 0.35;
		float band = 0.5 + 0.5 * cos(phase * TAU);
		float diamond = pow(band, shock_diamond_sharpness);
		// Estrutura em losango: modula ao redor do cone.
		float lobe = 0.65 + 0.35 * cos(UV.x * TAU * 2.0 + phase * PI);
		float shock_window = smoothstep(0.02, 0.18, along) * (1.0 - smoothstep(0.55, 1.0, along));
		float shock = diamond * lobe * shock_window * shock_diamond_intensity * (0.45 + 0.55 * body);
		// Vales entre os diamantes escurecem para o padrão ficar legível.
		float valley = (1.0 - band) * shock_window * clamp(shock_diamond_intensity * 0.22, 0.0, 0.6);
		vec3 shock_col = mix(core_color.rgb, mid_color.rgb, 0.35 + 0.4 * to_outer);

		// Modulação de turbulência no brilho (filamentos de calor).
		float filaments = mix(1.0, 0.55 + 0.9 * n2, turbulence_strength);

		// Fades longitudinais: raiz do bocal e ponta da cauda.
		float root = smoothstep(0.0, max(root_fade, 0.0001), along);
		float tip = pow(1.0 - along, length_fade_power);
		float length_fade = root * tip;

		float energy = (0.55 + 0.75 * body) * filaments * (1.0 - valley);
		vec3 final_col = col * energy + shock_col * shock * 1.4;
		final_col += tail_accent_color.rgb * accent * tail_accent_glow * (0.35 + 0.65 * edge);
		float alpha = soft_edge * length_fade * opacity * thrust_vis;
		alpha = clamp(alpha * (1.0 + shock * 0.5), 0.0, 1.0);

		ALBEDO = final_col * brightness * v_pulse * (0.6 + 0.4 * thrust);
		ALPHA = alpha;
	}
}
