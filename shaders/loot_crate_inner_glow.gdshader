shader_type spatial;
// Neo Royale — Baú de Loot: pad de brilho radial suave no fundo interno (quad horizontal).
// Falloff gaussiano chegando a 0 antes da borda do quad: zero quina quadrada.
render_mode blend_add, unshaded, cull_disabled, depth_draw_never;

uniform vec4 glow_color : source_color = vec4(0.2196, 0.7412, 0.9725, 1.0); // #38BDF8
uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform float strength : hint_range(0.0, 1.0) = 0.42;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float g = exp(-r * r * 3.6);
	g *= 1.0 - smoothstep(0.55, 0.92, r);
	float pulse = 0.92 + 0.08 * sin(TIME * 2.6);
	ALBEDO = glow_color.rgb;
	ALPHA = clamp(g * strength * pulse * intensity, 0.0, 0.6);
}
