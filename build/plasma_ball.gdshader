shader_type spatial;
// A plasma shell in flight: a white-hot middle that boils, flames licking off it and arcs jumping out. Always faces you.
render_mode unshaded, blend_premul_alpha, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled; // haze would show as a pale box
#include "res://build/plasma.gdshaderinc"

uniform vec3 color = vec3(0.3, 0.45, 1.0);
instance uniform float own = 0.0;

varying flat float dim;
varying flat float far; // 0 to 1. From there it needs a deep blue edge, or against the sky it is only a white dot

void vertex() {
	vec4 middle = VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0);
	dim = from_afar(length(middle.xyz));
	far = smoothstep(25.0, 110.0, length(middle.xyz));
	POSITION = PROJECTION_MATRIX * (middle + vec4(VERTEX.xy * swollen(length(middle.xyz)), 0.0, 0.0));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p);
	float t = TIME + own * 37.0;
	float round_ = atan(p.y, p.x) / TAU;
	float swirl = textureLod(noise_map, p * 0.42 + vec2(t * 0.9, -t * 0.6) + own, 0.0).r;
	float counter = textureLod(noise_map, p.yx * 0.75 + vec2(-t * 1.3, t * 0.8), 0.0).g;
	float flames = textureLod(noise_map, vec2(round_ * 2.0 + own, d * 0.55 - t * 1.9), 0.0).r;
	float boil = (swirl + counter * 1.2) * 0.5;
	float pulse = 0.92 + 0.08 * sin(t * 61.0) + 0.10 * (random(vec2(floor(t * 40.0), own)) - 0.5);

	float edge = 0.19 + (boil - 0.5) * 0.12;
	float core = smoothstep(edge + 0.05, edge - 0.12, d);
	float veins = smoothstep(0.42, 0.62, swirl) * smoothstep(0.62, 0.40, counter);
	float corona = smoothstep(0.34 + d * 0.42, 0.80, flames) * exp(-d * 4.2) * 3.2;
	float halo = exp(-d * d * 11.0) * 0.55 + exp(-d * 4.0) * 0.16;

	float light = 0.0;
	for (int i = 0; i < 5; i++) {
		float clock = t * 21.0 + float(i) * 0.41;
		vec2 seed = vec2(mod(floor(clock), 512.0), own * 91.0 + float(i) * 3.7);
		if (random(seed) < 0.35) {
			continue;
		}
		float angle = random(seed + 1.3) * TAU;
		float turn = angle + (random(seed + 2.9) - 0.5) * 1.9;
		light += arc(p, vec2(cos(angle), sin(angle)) * 0.13, vec2(cos(turn), sin(turn)) * mix(0.38, 0.88, random(seed + 4.1)), seed, 0.016, 0.42) * (1.0 - 0.6 * fract(clock));
	}
	vec3 made = heated(color, 0.62 + 0.5 * core - veins * 0.35) * core * 1.9;
	made += heated(color, corona * 0.55) * corona * 0.8;
	made += mix(color * 0.55, max(color - color.g * 0.6, 0.0) * 0.22, far) * halo;
	made += heated(color, 0.75) * light * 1.6;
	float fade = smoothstep(1.0, 0.80, d) * dim;
	ALBEDO = made * pulse * fade;
	ALPHA = min(mix(1.0, 1.5, far) * clamp(core + corona * 0.7 + halo * mix(1.1, 2.4, far) + light * 0.35, 0.0, 0.92) * fade, 1.0); // as build/plasma_trail.gdshader
}
