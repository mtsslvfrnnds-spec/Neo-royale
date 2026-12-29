shader_type spatial;
// Neo Royale — Baú de Loot: feixe luminoso ciano-turquesa suave subindo do interior.
// Compatível com gl_compatibility / Mobile. Aplicado a um cone/cilindro aberto (sem tampas).
// Bordas 100% macias: Fresnel invertido apaga a silhueta lateral; fade vertical suave na base e no topo.
// blend_mix (alpha) em vez de aditivo: nunca estoura para branco; tampa e interior continuam visíveis.
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never;

uniform vec4 base_color : source_color = vec4(0.2196, 0.7412, 0.9725, 1.0); // #38BDF8
uniform vec4 top_color : source_color = vec4(0.0549, 0.6471, 0.9137, 1.0);  // #0EA5E9
uniform float intensity : hint_range(0.0, 1.0) = 0.0;      // 0..1 acende/apaga com a abertura
uniform float base_alpha : hint_range(0.0, 2.0) = 1.7;    // por face; com Fresnel ~2.2 o centro fica ~0.30-0.38 somando frente+verso
uniform float fresnel_power : hint_range(0.5, 6.0) = 2.2;
uniform float top_fade_power : hint_range(0.3, 4.0) = 1.35;
uniform float shimmer_amount : hint_range(0.0, 0.5) = 0.10;
uniform float streak_amount : hint_range(0.0, 0.5) = 0.12;

varying float v_h; // 0 = base do feixe, 1 = topo

void vertex() {
	// CylinderMesh centrado na origem: VERTEX.y vai de -0.5*altura a +0.5*altura (altura unitária escalada no nó).
	v_h = clamp(VERTEX.y + 0.5, 0.0, 1.0);
}

void fragment() {
	float h = v_h;
	// Fade vertical: base macia (sem linha dura) e decaimento suave até 0 no topo.
	float base_fade = smoothstep(0.0, 0.10, h);
	float rise = pow(1.0 - smoothstep(0.06, 1.0, h), top_fade_power);
	// Fresnel invertido: centro (de frente para a câmera) visível, laterais somem sem silhueta.
	float ndv = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float fres = pow(clamp(ndv, 0.0, 1.0), fresnel_power);
	// Variação animada sutil: respiração lenta + faixas de luz subindo.
	float shimmer = 1.0 - shimmer_amount + shimmer_amount * sin(TIME * 2.3 + h * 5.0);
	float streak = 1.0 - streak_amount + streak_amount * (0.5 + 0.5 * sin(UV.x * TAU * 4.0 + TIME * 0.9 - h * 3.0))
		* (0.5 + 0.5 * sin(h * 9.0 - TIME * 1.7));
	vec3 col = mix(base_color.rgb, top_color.rgb, smoothstep(0.0, 0.85, h));
	// Leve clareamento no núcleo perto da boca, sem chegar perto do branco.
	col = mix(col, base_color.rgb * 1.08 + vec3(0.04, 0.06, 0.05), 0.25 * fres * (1.0 - h));
	ALBEDO = min(col, vec3(0.62, 0.90, 1.0));
	ALPHA = clamp(base_alpha * base_fade * rise * fres * shimmer * streak * intensity, 0.0, 0.72);
}
