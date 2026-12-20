shader_type spatial;
// The cloud of nanites over whatever is being healed, for build/effects.gd: swirling blue vapour, lightning in it, and rings running out.
// COLOR: r is how strong it is, g a random number, b how far a single burst has got (0 for the cloud that stays),
// a is 2 on an enemy, where it's red, or else 1.
render_mode unshaded, blend_mix, cull_disabled, shadows_disabled, depth_draw_never;

uniform sampler2D noise_map : hint_default_white, filter_linear_mipmap, repeat_enable;

vec3 reddened(vec3 c) { // as RCStage.reddened()
	return vec3(c.b, c.g * 0.30 + c.r * 0.35, c.r * 0.45);
}

void vertex() {
	float size = length(MODEL_MATRIX[0].xyz);
	vec4 middle = VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0);
	vec4 here = middle + vec4(VERTEX.xy * size, 0.0, 0.0);
	// Drawn as if nearer, so the robot doesn't slice through it.
	vec4 near = PROJECTION_MATRIX * vec4(here.xyz * max(1.0 - size * 0.45 / length(middle.xyz), 0.1), 1.0);
	POSITION = PROJECTION_MATRIX * here;
	POSITION.z = near.z / near.w * POSITION.w;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float far = length(p);
	float own = COLOR.g * 17.0;
	float turn = TIME * 0.9 + own + (1.0 - far) * 2.2; // the middle is wound up further
	vec2 q = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * p;
	float big = texture(noise_map, q * 0.20 + own).r;
	float fine = texture(noise_map, q * 0.46 - p * TIME * 0.05 + big * 0.12 + own * 1.7).r;
	float body = smoothstep(1.0, 0.15, far + (big - 0.5) * 0.7);
	float wisp = smoothstep(0.38, 0.72, big * 0.5 + fine * 0.5);
	float jump = floor(TIME * 14.0) * 0.37;
	float crack = texture(noise_map, p * 0.28 + vec2(jump + own, jump * 1.9)).r;
	float arc = smoothstep(0.022, 0.0, abs(crack - 0.5)) * smoothstep(0.95, 0.35, far);
	float beat = fract(TIME * 1.5 + COLOR.g);
	float ring = exp(-pow((far - beat * 0.95) * 13.0, 2.0)) * (1.0 - beat) * (0.5 + wisp);

	float burst = COLOR.b;
	float lone = step(0.0001, burst);
	float front = exp(-pow((far - 0.15 - burst * 0.75) * mix(6.0, 14.0, burst), 2.0)) * (0.5 + wisp);
	float flare = exp(-far * far * 9.0) * pow(1.0 - burst, 3.0);

	float stay = body * (0.12 + wisp * 0.42) + arc * 0.9 + ring * 0.40;
	float once = (front * 0.9 + flare + arc * 0.5) * (1.0 - burst);
	float light = mix(stay, once, lone) * COLOR.r * smoothstep(1.0, 0.85, far);
	float hot = clamp(arc + mix(ring * 0.4, flare * 1.5 + front * 0.4, lone), 0.0, 1.0);
	ALBEDO = mix(vec3(0.05, 0.42, 1.30), vec3(1.3, 2.4, 3.0), hot);
	ALBEDO = mix(ALBEDO, reddened(ALBEDO), step(1.5, COLOR.a));
	ALPHA = clamp(light, 0.0, 0.92);
}
