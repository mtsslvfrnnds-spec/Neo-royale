shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec4 albedo_color : source_color = vec4(0.97, 0.98, 0.99, 1.0);
uniform vec4 accent_color : source_color = vec4(0.086, 0.827, 0.788, 1.0);
uniform vec4 emission_color : source_color = vec4(0.086, 0.827, 0.788, 1.0);
uniform float emission_strength : hint_range(0.0, 2.0) = 0.14;
uniform float roughness_val : hint_range(0.05, 1.0) = 0.42;
uniform float wind_strength : hint_range(0.0, 2.5) = 1.0;
uniform float flutter_speed : hint_range(0.5, 12.0) = 4.6;
uniform float steer_bias : hint_range(-1.0, 1.0) = 0.0;
uniform float unfold_progress : hint_range(0.0, 1.0) = 1.0;
uniform float translucency : hint_range(0.0, 1.0) = 0.34;
uniform float phase_offset = 0.0;

varying float v_chord;
varying float v_span;
varying float v_anchor;

void vertex() {
	v_span = UV.x;
	v_chord = UV.y;
	v_anchor = COLOR.r;

	float t = TIME * flutter_speed + phase_offset;
	float edge_dist = abs(UV.x - 0.5) * 2.0;
	float trailing = smoothstep(0.12, 1.0, UV.y);

	float wave_main = sin(UV.y * 7.5 - t + UV.x * 4.5);
	float wave_flutter = sin(UV.y * 16.0 - t * 1.9 + UV.x * 11.0) * 0.35;
	float cell_breath = sin(TIME * 2.5 + UV.x * 22.0 + phase_offset) * 0.024;

	float disp_y = (wave_main * 0.048 + wave_flutter * 0.032) * (0.25 + trailing * 0.75) * (0.65 + edge_dist * 0.45);
	disp_y += cell_breath * (1.0 - trailing * 0.3);

	float disp_x = cos(UV.y * 6.0 - t * 0.85) * 0.018 * edge_dist * trailing;

	float side_sign = (UV.x - 0.5) * 2.0;
	float brake_pull = max(0.0, side_sign * steer_bias) * trailing * 0.16;
	float unfurl_ripple = (1.0 - unfold_progress) * sin(UV.x * 24.0 + TIME * 12.0) * 0.06;

	float freedom = clamp(v_anchor, 0.0, 1.0) * wind_strength;
	VERTEX.y += (disp_y - brake_pull + unfurl_ripple) * freedom;
	VERTEX.x += disp_x * freedom;
	VERTEX.z += (wave_main * 0.015 * trailing) * freedom;
}

void fragment() {
	// Subtle hand-painted seam & inflated cell rib shading (no heavy black outlines)
	float cell_u = fract(v_span * 7.0);
	float rib_soft = smoothstep(0.0, 0.09, cell_u) * smoothstep(1.0, 0.91, cell_u);
	float chord_seam = smoothstep(0.0, 0.06, v_chord) * smoothstep(1.0, 0.90, v_chord);
	vec3 base_col = mix(albedo_color.rgb * 0.89, albedo_color.rgb, 0.35 + 0.65 * rib_soft * chord_seam);

	// Stylized warm-cyan sunlit nylon translucency
	float fresnel = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 2.2);
	float sun_trans = translucency * (0.35 + 0.65 * v_chord) * (0.45 + 0.55 * fresnel);
	vec3 glow_col = mix(albedo_color.rgb, accent_color.rgb, 0.38);

	ALBEDO = base_col;
	ROUGHNESS = roughness_val;
	METALLIC = 0.0;
	SPECULAR = 0.30;
	EMISSION = emission_color.rgb * emission_strength + glow_col * sun_trans * 0.30;
}
