shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// The fighter's engines: a soft steady blue, kept dim enough not to set off the glow.

void fragment() {
	float through = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 1.5);
	float left = pow(1.0 - clamp(UV.y, 0.0, 1.0), 2.0);
	ALBEDO = mix(vec3(0.05, 0.16, 0.45), vec3(0.16, 0.30, 0.42), left) * left * through * 0.7;
}
