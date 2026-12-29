shader_type spatial;
// An electroplate's pane: glass cut into triangles of light, blue, or red on enemies (RCModels.set_hostile). Each brightens and dims by itself, the rim's
// brightest, and light drifts about deeper in it. Every second or so a band of light sweeps up it, triangle by triangle. UV is metres on the plate laid flat (tools/make_plates.py), so the triangles keep their shape
// over its folds.
// INSTANCE_CUSTOM.x is how much of its shield is gone: bits of it go out one by one, and light up again as it charges.

uniform vec3 hue = vec3(0.10, 0.55, 1.0); // the light's colour, linear. RCModels.RED on enemies
uniform float across = 0.13; // metres, along a triangle's side
uniform float weave = 1.0; // how bright the lines are,
uniform float glow = 1.0; // the rim,
uniform float haze = 1.0; // and what drifts about in it
uniform float rim_wide = 0.09; // blocks
uniform float swipe = 1.0; // how bright the band that sweeps up it is,
uniform float swipe_every = 1.3; // seconds from one to the next,
uniform float swipe_takes = 1.1; // and to get to the top
uniform float swipe_wide = 0.45; // blocks, its tail
// The pane's edge, in blocks (RCElectroplate.pane_edge)
uniform vec4 sides[9]; // each straight bit, from and to
uniform vec4 turns[9]; // each rounded corner: its middle, how round, and the cosine of half how far it goes
uniform vec2 ways[9]; // and which way that is from its middle
uniform int corners = 0;
const float ROOT_3 = 1.7320508;
const float THICK = 0.0012; // half a line, in metres
const float DEEP = 0.14; // how far down the drifting light looks, in blocks

varying flat float seed; // so no two drift alike
varying flat float drained;
varying flat vec2 span; // its bottom and top, in blocks

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), f.x), f.y);
}

// How far in from the edge, in blocks.
float inside(vec2 p) {
	float off = 9.0;
	for (int i = 0; i < corners; i++) {
		vec2 side = sides[i].zw - sides[i].xy;
		vec2 to = p - sides[i].xy;
		off = min(off, length(to - side * clamp(dot(to, side) / max(dot(side, side), 1e-6), 0.0, 1.0)));
		vec2 out_ = p - turns[i].xy;
		float far = length(out_);
		if (dot(out_, ways[i]) >= turns[i].w * far) {
			off = min(off, abs(far - turns[i].z));
		}
	}
	return max(off - 0.01, 0.0); // the frame covers that much
}

void vertex() {
	seed = fract(float(INSTANCE_ID) * 0.618) * 40.0;
	drained = INSTANCE_CUSTOM.x;
	span = vec2(99.0, -99.0);
	for (int i = 0; i < corners; i++) {
		span = vec2(min(span.x, min(sides[i].y, sides[i].w)), max(span.y, max(sides[i].y, sides[i].w)));
	}
}

void fragment() {
	vec2 at = vec2(UV.x, 1.0 - UV.y); // metres
	vec2 blocks = at * 2.0;
	float in_by = inside(blocks);

	// The triangles: how far from the side of one, in metres, and which it is
	vec2 p = vec2(at.x - at.y / ROOT_3, at.y * 2.0 / ROOT_3) / across;
	vec2 f = fract(p);
	bool upper = f.x + f.y > 1.0;
	vec2 which = floor(p) * 2.0 + (upper ? 1.0 : 0.0);
	float off = (upper ? min(min(1.0 - f.x, 1.0 - f.y), f.x + f.y - 1.0) : min(min(f.x, f.y), 1.0 - f.x - f.y)) * 0.866 * across;
	float pixel = max(max(length(dFdx(at)), length(dFdy(at))), 0.0002);
	float line = 1.0 - smoothstep(THICK, THICK + max(pixel * 1.4, 0.0025), off);
	line = mix(line, 0.1, smoothstep(0.25, 0.7, pixel * 1.4 / across)); // too far off to see the lines
	float chance = hash(which);
	float left = 1.0 - clamp(drained, 0.0, 1.0);
	float lit = mix(0.06, 1.0, smoothstep(chance * 0.8, chance * 0.8 + 0.2, left));
	float facet = 0.55 + 0.9 * (0.5 + 0.5 * sin(chance * TAU + TIME * (0.4 + chance * 0.5)));

	// The swipe: whole triangles light up as its front gets to their middles, and fade behind it. The lines go by where they are, so they run on smoothly.
	float front = mix(span.x - 0.2, span.y + swipe_wide * 3.0, mod(TIME, swipe_every) / swipe_takes); // past the top until the next
	float middle = (floor(p.y) + (upper ? 2.0 : 1.0) / 3.0) * across * ROOT_3; // its height, in blocks
	vec2 behind = vec2(front - middle, front - blocks.y);
	vec2 swept = smoothstep(vec2(0.0), vec2(0.12), behind) * exp(-max(behind, vec2(0.0)) / swipe_wide * 1.6) * swipe;

	float hot = 1.0 - smoothstep(rim_wide * 0.35, rim_wide, in_by);
	float spill = exp(-in_by * 2.6);

	// What drifts is deeper than the lines, so it slides about behind them as you go past
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec2 low = blocks - vec2(dot(VIEW, TANGENT), dot(VIEW, BINORMAL)) / max(facing, 0.35) * DEEP + seed;
	vec2 bent = low + 0.7 * vec2(noise(low * 0.9 + TIME * 0.10), noise(low * 0.9 + 7.3 - TIME * 0.08));
	float cloud = noise(bent * 1.1 + vec2(TIME * 0.06, 0.0)) * 0.65 + noise(bent * 2.7 - vec2(0.0, TIME * 0.11)) * 0.35;
	float wisp = pow(1.0 - abs(cloud * 2.0 - 1.0), 7.0); // thin bright threads through it
	float mist = pow(1.0 - facing, 3.0); // thicker, seen along it

	float strong = 1.0 / (0.65 + 0.6 * dot(hue, vec3(0.21, 0.72, 0.07)));
	vec3 body = hue * sqrt(hue); // deeper
	vec3 light = body * 0.20 * (0.45 + 1.1 * cloud * haze) * facet;
	light += mix(hue, vec3(1.0), 0.06) * 0.55 * line * (0.55 + 0.7 * cloud + 0.8 * spill) * weave;
	light += hue * 0.38 * (wisp * 0.55 + mist * 0.5) * haze;
	light += (body * 0.38 * spill + mix(hue, vec3(1.0), 0.18) * hot) * glow;
	light += hue * 0.42 * swept.x * (0.6 + 0.4 * facet) + mix(hue, vec3(1.0), 0.35) * 0.9 * swept.y * line;
	ALBEDO = body * 0.09 + 0.005;
	EMISSION = light * lit * strong;
	ROUGHNESS = 0.32;
	METALLIC = 0.0;
	SPECULAR = 0.4;
}
