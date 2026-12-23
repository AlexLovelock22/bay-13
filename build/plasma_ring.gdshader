shader_type spatial;
// What a plasma shell does along whatever it hit: a shock wave, lightning crawling outwards, and what it's scorched, still glowing.
// COLOR's alpha is how far through it is.
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled; // haze would show as a pale box
#include "res://build/plasma.gdshaderinc"

varying flat float own;
varying flat float t;
varying flat vec3 color;

void vertex() {
	own = fract(dot(MODEL_MATRIX[3].xyz, vec3(0.731, 1.317, 0.977)));
	t = COLOR.a;
	color = COLOR.rgb;
	vec4 here = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec4 near = PROJECTION_MATRIX * vec4(here.xyz * max(1.0 - 0.35 / length(here.xyz), 0.5), 1.0); // over bumps in the ground
	POSITION = PROJECTION_MATRIX * here;
	POSITION.z = near.z / near.w * POSITION.w;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p);
	float round_ = atan(p.y, p.x) / TAU;
	float left = clamp(1.0 - t, 0.0, 1.0);
	float big = textureLod(noise_map, p * 0.55 + own * 5.0, 0.0).r;
	float small = textureLod(noise_map, p * 1.6 + own * 3.0, 0.0).g;
	float ragged = textureLod(noise_map, vec2(round_ * 3.0 + own, own), 0.0).r - 0.5;

	float wave_t = clamp(t / 0.38, 0.0, 1.0);
	float at = (1.0 - pow(1.0 - wave_t, 2.6)) * 0.94;
	float off = d - at * (1.0 + ragged * 0.12);
	float wave = (exp(-squared(off / 0.030)) + smoothstep(-0.32, 0.0, off) * step(off, 0.0) * 0.30 * small) * pow(1.0 - wave_t, 1.4);

	float glow = smoothstep(0.42 + t * 0.35, 0.72 + t * 0.2, big * 0.55 + small * 0.6) * exp(-d * d * 7.0) * left * left;

	float light = 0.0;
	for (int i = 0; i < 8; i++) {
		float clock = t * 19.0 + float(i) * 0.31;
		vec2 seed = vec2(floor(clock) + own * 173.0, float(i) * 5.1 + own * 59.0);
		if (random(seed) < 0.15 + t * 0.95) {
			continue;
		}
		float angle = (float(i) + random(seed + 1.3)) / 8.0 * TAU;
		float turn = angle + (random(seed + 2.9) - 0.5) * 1.2;
		light += arc(p, vec2(cos(angle), sin(angle)) * 0.08, vec2(cos(turn), sin(turn)) * mix(0.35, 0.92, random(seed + 4.1)), seed, 0.011, 0.45) * (1.0 - 0.6 * fract(clock));
	}
	vec3 made = heated(color, 0.35 + wave * 0.5) * wave * 1.8;
	made += heated(color, glow * 1.1) * glow * 1.8;
	made += heated(color, 0.72) * light * 1.4;
	ALBEDO = made * smoothstep(1.0, 0.88, d);
}
