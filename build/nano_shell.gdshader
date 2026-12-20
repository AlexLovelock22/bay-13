shader_type spatial;
// A shell of light round one block that nano beams are healing, for build/effects.gd.
// COLOR: r is how far through its life it is, g a random number, b how bright, a is 1 for a block locking back on and 0 for a wave passing over,
// and 2 more than that on an enemy, where it's red.
render_mode unshaded, blend_add, cull_back, shadows_disabled, depth_draw_never;

uniform sampler2D noise_map : hint_default_white, filter_linear_mipmap, repeat_enable;

varying vec3 at;
varying flat vec3 side;

vec3 reddened(vec3 c) { // as RCStage.reddened()
	return vec3(c.b, c.g * 0.30 + c.r * 0.35, c.r * 0.45);
}

void vertex() {
	at = VERTEX * 2.0; // -1 to 1 across the block
	side = abs(NORMAL);
}

void fragment() {
	vec2 p = side.x > 0.5 ? at.yz : (side.y > 0.5 ? at.xz : at.xy);
	float age = COLOR.r;
	float rim = max(abs(p.x), abs(p.y));
	float edge = smoothstep(0.72, 1.0, rim);
	float noise = texture(noise_map, p * 0.22 + vec2(COLOR.g * 7.0, COLOR.g * 3.0 + TIME * 0.5)).r;
	float vein = smoothstep(0.07, 0.0, abs(noise - 0.5));
	float wave = sin(clamp(age, 0.0, 1.0) * PI);
	float passing = wave * wave * (edge * 0.40 + vein * 0.34 + 0.05);
	// Locking on: a cage closing in, a flash as it bites, and the light dying away from the middle out.
	float shut = smoothstep(0.30, 0.36, age);
	float gone = 1.0 - smoothstep(0.36, 1.0, age);
	float locking = mix(smoothstep(0.0, 0.12, age) * (edge * 1.3 + vein * 0.5 + 0.08), gone * gone * (1.1 + edge * 1.2 + vein), shut);
	float light = mix(passing, locking, COLOR.a - 2.0 * step(1.5, COLOR.a)) * COLOR.b;
	ALBEDO = mix(vec3(0.06, 0.42, 1.0), vec3(0.55, 0.90, 1.0), clamp(light * 0.6, 0.0, 1.0)) * light * 2.2;
	ALBEDO = mix(ALBEDO, reddened(ALBEDO), step(1.5, COLOR.a));
}
