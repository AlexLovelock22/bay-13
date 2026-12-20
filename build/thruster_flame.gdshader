shader_type spatial;
// A thruster's exhaust (the mesh is made in build/models.gd): three sheaths of fire, one inside the other, torn into tongues by
// noise rushing down them. INSTANCE_CUSTOM: how hard it pushes, 0 to 1; a number of its own, so no two look alike; and the
// burst as it lights, 1 fading to 0.
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never;

uniform sampler2D noise_map : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float brightness = 1.0;
uniform float hostile = 0.0; // 1 on an enemy: red

varying flat float fire;
varying flat float own;
varying flat float burst;
varying float reach;

vec3 reddened(vec3 c) { // as RCStage.reddened()
	return vec3(c.b, c.g * 0.30 + c.r * 0.35, c.r * 0.45);
}

void vertex() {
	fire = INSTANCE_CUSTOM.x;
	own = INSTANCE_CUSTOM.y;
	burst = INSTANCE_CUSTOM.z;
	float inner = UV2.x; // 0 the outside, 1 the core
	float along = UV.y;
	float surge = textureLod(noise_map, vec2(TIME * 0.9 + own, own), 2.0).r - 0.5; // it never burns quite evenly
	reach = mix(0.34, 2.5, fire) * mix(1.0, 0.50, inner) * (1.0 + 0.30 * surge + 0.45 * burst);
	float down = along * reach;
	// Widest just out of the nozzle, then drawn in.
	float wide = mix(0.285, 0.125, inner) * mix(0.85, 1.0, fire) * (1.0 + 0.35 * burst);
	wide *= pow(1.0 - along, 0.6) * (1.0 + 0.45 * smoothstep(0.0, 0.22, along) * (1.0 - along));
	// Lumps of it run down the sides, and its tail whips about.
	float lump = textureLod(noise_map, vec2(UV.x + own, down * 0.34 - TIME * 2.3), 1.0).r - 0.5;
	wide *= 1.0 + lump * 1.5 * smoothstep(0.0, 0.5, along) * (1.0 - 0.5 * inner);
	vec2 whip = vec2(textureLod(noise_map, vec2(own, down * 0.22 - TIME * 1.7), 1.0).r, textureLod(noise_map, vec2(own + 0.5, down * 0.22 - TIME * 1.7), 1.0).g) - 0.5;
	VERTEX = vec3(NORMAL.xy * wide + whip * 0.42 * along * along * fire, -down);
}

void fragment() {
	float inner = UV2.x;
	float along = clamp(UV.y, 0.0, 1.0); // a hair past 1 would make pow() give nonsense, which the glow turns into a white ball
	float down = along * reach;
	float big = texture(noise_map, vec2(UV.x * 2.0 + own, down * 0.40 - TIME * 2.9)).r;
	float fine = texture(noise_map, vec2(UV.x * 4.0 + own * 3.0, down * 0.95 - TIME * 4.6)).g;
	float n = big * 0.6 + fine * 0.4;
	float cut = mix(0.10, 0.74, pow(along, 0.75)); // solid at the nozzle, in shreds at the tip
	float torn = smoothstep(cut - 0.10, cut + 0.14, n);
	float through = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), mix(1.3, 0.8, inner));
	float left = pow(1.0 - along, mix(0.9, 1.2, inner));
	float heat = torn * through * left;
	float knots = 0.55 + 0.9 * pow(0.5 + 0.5 * cos(down * 14.0), 3.0); // the bright knots in a hard-driven jet
	vec3 skin = mix(vec3(0.01, 0.10, 0.75), vec3(0.08, 0.55, 1.25), clamp(heat * 1.5, 0.0, 1.0)); // deep blue where it's thin, cyan where it's thick
	vec3 core = mix(vec3(0.10, 0.55, 1.2), vec3(1.0, 1.15, 1.25), clamp(heat * 1.2, 0.0, 1.0)) * knots;
	ALBEDO = mix(skin, core, inner) * heat * mix(0.18, 1.35, fire) * (1.0 + 0.9 * burst) * brightness;
	ALBEDO = mix(ALBEDO, reddened(ALBEDO), hostile);
}
