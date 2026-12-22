shader_type spatial;
// Hot metal: all over once it's been hit, cooling from its edges in, or only the last few layers as it's printed.
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;

uniform float heat = 0.0;
uniform float cut_at = 1000.0; // how high it's been printed up to

void fragment() {
	float up = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).y;
	if (up > cut_at) {
		discard;
	}
	float middle = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float all = clamp(heat * 1.6 - (1.0 - middle) * 0.6 - 0.05, 0.0, 1.4) * step(0.001, heat);
	float below = cut_at - up;
	float layers = exp(-below * 13.0) * (0.72 + 0.28 * sin(up * 420.0));
	float here = max(all * (0.35 + 0.5 * middle), layers * 1.1);
	ALBEDO = mix(vec3(0.7, 0.04, 0.0), vec3(1.0, 0.36, 0.05), smoothstep(0.1, 0.9, here)) * here;
}
