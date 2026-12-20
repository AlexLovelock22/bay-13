shader_type spatial;
// The plasma between a hoverblade's blades: bright streaks spiralling in towards the hub. Drawn on a flat disc that turns with the rotor.
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never;

uniform sampler2D noise_map : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float strength = 0.9;
uniform float hostile = 0.0; // 1 on an enemy: red

varying vec2 at;

vec3 reddened(vec3 c) { // as RCStage.reddened()
	return vec3(c.b, c.g * 0.30 + c.r * 0.35, c.r * 0.45);
}

void vertex() {
	at = VERTEX.xz;
}

void fragment() {
	float r = length(at) / 0.374;
	float turn = atan(at.y, at.x) / TAU;
	float spiral = turn * 3.0 + r * 0.9;
	// Two layers sliding past each other, so it never looks like one picture going round. Whole turns only, or there'd be a seam.
	float a = textureLod(noise_map, vec2(spiral, r * 0.35 + TIME * 0.21), 1.0).r;
	float b = textureLod(noise_map, vec2(spiral * 2.0 + 0.37, r * 0.5 + TIME * 0.34), 1.0).r;
	float streak = smoothstep(0.75, 1.25, a + b);
	float edge = smoothstep(0.27, 0.42, r) * smoothstep(1.0, 0.86, r);
	float light = edge * (0.22 + streak * 1.1) * strength;
	ALBEDO = mix(vec3(0.0, 0.22, 0.75), vec3(0.12, 0.65, 1.0), streak) * light + vec3(0.5, 0.8, 1.0) * pow(streak, 3.0) * light * 0.35;
	ALBEDO = mix(ALBEDO, reddened(ALBEDO), hostile);
}
