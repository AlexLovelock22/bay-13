shader_type spatial;
// A plasma shell going off: a flash, a ball of fire that's torn apart as it swells, and lightning thrown out of it. Always faces you.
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
	float size = length(MODEL_MATRIX[0].xyz);
	vec4 middle = VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0);
	vec4 here = middle + vec4(VERTEX.xy * size, 0.0, 0.0);
	// Drawn as if it were nearer, so the ground it's on doesn't cut it off flat.
	vec4 near = PROJECTION_MATRIX * vec4(here.xyz * max(1.0 - 0.22 * size / length(middle.xyz), 0.3), 1.0);
	POSITION = PROJECTION_MATRIX * here;
	POSITION.z = near.z / near.w * POSITION.w;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p);
	float round_ = atan(p.y, p.x) / TAU;
	float left = clamp(1.0 - t, 0.0, 1.0);
	float swell = 1.0 - pow(left, 3.5);
	float reach = mix(0.14, 0.70, swell);

	vec2 blown = p / mix(0.45, 1.25, swell); // the noise is carried out with it
	float big = textureLod(noise_map, blown * 0.42 + own * 7.0, 0.0).r;
	float small = textureLod(noise_map, blown * 1.05 + vec2(own * 3.0, -t * 0.35) + big * 0.22, 0.0).g;
	float spikes = textureLod(noise_map, vec2(round_ * 3.0 + own * 5.0, d * 0.16 - swell * 0.5), 0.0).r;
	float edge = reach * (0.55 + 0.75 * big + 0.5 * (spikes - 0.5));
	float ball = smoothstep(edge, edge * 0.45, d);
	float hollow = smoothstep(reach * (swell * 1.05 - 0.25), reach * (swell * 1.05 + 0.25), d + (big - 0.5) * 0.35); // it burns out from the middle
	float eaten = smoothstep(t * 0.95 - 0.22, t * 0.95 + 0.12, small * 0.75 + big * 0.4);
	float fire = ball * mix(1.0, hollow, smoothstep(0.1, 0.45, t)) * eaten;
	float heat = fire * mix(0.95, 0.3, smoothstep(0.0, 0.45, t)) * (0.6 + 0.7 * small);

	float flash = exp(-d * d * 13.0) * pow(left, 9.0) * 1.7;
	float rays = pow(smoothstep(0.50, 0.90, spikes), 2.0) * exp(-d * 2.6) * pow(left, 5.0) * 4.0;

	float light = 0.0;
	for (int i = 0; i < 9; i++) {
		float clock = t * 13.0 + float(i) * 0.29;
		vec2 seed = vec2(floor(clock) + own * 211.0, float(i) * 3.9 + own * 77.0);
		if (random(seed) < t * 0.95) {
			continue; // fewer and fewer
		}
		float angle = (float(i) + random(seed + 1.3)) / 9.0 * TAU;
		float turn = angle + (random(seed + 2.9) - 0.5) * 0.9;
		vec2 from = vec2(cos(angle), sin(angle)) * reach * 0.25;
		vec2 to = vec2(cos(turn), sin(turn)) * mix(0.55, 0.96, random(seed + 4.1));
		light += arc(p, from, to, seed, 0.011, 0.34) * (1.0 - 0.7 * fract(clock));
		vec2 fork = mix(from, to, 0.45); // and it forks
		float off = turn + (random(seed + 6.7) - 0.5) * 2.2;
		light += arc(p, fork, fork + vec2(cos(off), sin(off)) * 0.30, seed + 9.1, 0.008, 0.4) * 0.7 * (1.0 - 0.7 * fract(clock));
	}
	vec3 made = heated(color, heat) * fire * mix(1.0, 0.7, t);
	made += heated(color, 0.9) * (flash + rays * 0.5);
	made += heated(color, 0.74) * light * 1.7 * sqrt(left);
	ALBEDO = made * smoothstep(1.0, 0.82, d) * smoothstep(0.0, 0.12, left);
}
