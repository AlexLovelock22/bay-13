shader_type spatial;
// The light of the forcefield round a map, for build/field.gd: nothing until you're close, then a faint net of hexagons with
// energy drifting through it. Where it's hit, it spasms: a ring runs out, and behind it hexagons flicker and veins crawl.
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;

#include "res://build/field.gdshaderinc"

uniform float water = -10000.0; // it isn't seen under this

const float SEEN = 52.0; // metres off that it starts to show
const float BRIGHT = 1.08; // the net at rest
const vec3 DEEP = vec3(0.10, 0.55, 1.0);
const vec3 PALE = vec3(0.72, 0.95, 1.0);

varying vec3 world;

float random(vec2 at) {
	return fract(sin(dot(mod(at, 289.0), vec2(127.1, 311.7))) * 43758.5453);
}

// Where in its hexagon this is, and which one that is.
vec4 hexagon(vec2 p) {
	const vec2 s = vec2(1.0, 1.7320508);
	vec4 middles = floor(vec4(p, p - vec2(0.5, 1.0)) / s.xyxy) + 0.5;
	vec4 off = vec4(p - middles.xy * s, p - (middles.zw + 0.5) * s);
	return dot(off.xy, off.xy) < dot(off.zw, off.zw) ? vec4(off.xy, middles.xy) : vec4(off.zw, middles.zw + 0.5);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float near = closeness(world, SEEN);
	bool struck = false;
	for (int i = 0; i < hit_count; i++) {
		struck = struck || distance(world, hits[i].xyz) < powers[i].x * 1.2;
	}
	float wide = max(length(dFdx(UV)), length(dFdy(UV))); // hexagons to a pixel
	vec4 hex = hexagon(UV);
	if (world.y < water || (near <= 0.0 && !struck)) {
		discard;
	}
	vec2 q = abs(hex.xy);
	float inward = 0.5 - max(dot(q, vec2(0.5, 0.8660254)), q.x); // 0 at a hexagon's edge
	float thick = max(0.022, wide * 0.8);
	float line = (1.0 - smoothstep(thick * 0.5, thick * 1.5, inward)) * min(0.022 / thick * 1.6, 1.0);
	float rim = exp(-inward * 11.0) * (1.0 - smoothstep(0.15, 0.5, wide)); // and a soft glow just inside it
	float own = random(hex.zw);

	// At rest.
	float bank = textureLod(noise_map, noise_at(UV, 0.045, vec2(TIME * 0.012, -TIME * 0.03)), 0.0).r;
	float drift = smoothstep(0.42, 0.75, bank);
	float breath = 0.5 + 0.5 * sin(TIME * (0.7 + own) + own * 40.0);
	float light = near * near * (line * (0.03 + 0.30 * drift) + rim * (0.01 + 0.07 * drift) + 0.010 + 0.03 * drift * breath);
	light += pow(near, 8.0) * (line * 0.28 + rim * 0.10); // pressing on it
	light *= BRIGHT;

	// Hit.
	float beat = floor(TIME * 26.0);
	float crooked = textureLod(noise_map, noise_at(UV, 0.11, vec2(beat * 0.37, beat * 0.61)), 0.0).r;
	float vein = exp(-abs(crooked - 0.5) * 75.0) + 0.35 * exp(-abs(crooked - 0.5) * 16.0);
	for (int i = 0; i < hit_count; i++) {
		float far = distance(world, hits[i].xyz) / powers[i].x;
		if (far > 1.2) {
			continue;
		}
		float age = hits[i].w;
		float left = 1.0 - age;
		far += (crooked - 0.5) * 0.12; // ragged
		float out_ = front(age);
		float ring = exp(-pow((far - out_) * 11.0, 2.0));
		float behind = smoothstep(out_ + 0.04, out_ - 0.25, far) * (1.0 - smoothstep(0.55, 1.0, far));
		float flicker = step(0.35 + 0.55 * age, random(hex.zw + beat * 3.0 + powers[i].z * 97.0)); // fewer and fewer are lit
		float twitch = 0.65 + 0.35 * random(vec2(beat, powers[i].z * 31.0));
		float heart = exp(-far * far * 60.0) * left * left * smoothstep(0.0, 0.1, age);
		light += powers[i].y * left * twitch * (ring * (0.16 + line * 1.6 + rim * 0.8)
			+ behind * (flicker * (line * 1.5 + rim * 0.7 + 0.10) + vein * 0.9 * left)
			+ heart * 1.2);
	}
	ALBEDO = mix(DEEP, PALE, smoothstep(0.05, 0.9, light)) * light * 1.5;
}
