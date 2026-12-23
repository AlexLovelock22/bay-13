// What hoverblades and thrusters do to what grows on the ground: pressed flat and outwards under each, and rippling further out.
// RCGrass.blow tells it where they are, robot by robot, so most of what's drawn is only ever compared with the robots.
uniform int washer_count = 0;
uniform vec4 washers[6]; // the robots: x, z, how far off anything of theirs reaches, and the first of its washes * 64 + how many
uniform vec4 washes[32]; // x, z, how hard, how wide

// Which way what's there is pushed, and how hard: 1 is nearly flat.
vec2 washed(vec2 p, float t) {
	vec2 push = vec2(0.0);
	for (int i = 0; i < washer_count; i++) {
		vec2 off = p - washers[i].xy;
		if (dot(off, off) > washers[i].z * washers[i].z) {
			continue;
		}
		int from = int(washers[i].w) / 64;
		int to = from + int(washers[i].w) % 64;
		for (int k = from; k < to; k++) {
			vec2 rel = p - washes[k].xy;
			float wide = washes[k].w;
			float r = length(rel);
			if (r > wide * 4.5) {
				continue;
			}
			float under = exp(-r * r / (wide * wide * 2.0)) * smoothstep(0.0, wide * 0.35, r);
			float gusts = 0.55 + 0.45 * sin(r * 3.2 - t * 17.0 + atan(rel.y, rel.x) * 2.0);
			float skirt = exp(-r / (wide * 1.4)) * gusts * (1.0 - smoothstep(wide * 3.0, wide * 4.5, r));
			push += rel / max(r, 0.05) * washes[k].z * (under * 1.5 + skirt * 1.5);
		}
	}
	float hard = length(push);
	return push / (1.0 + hard * 0.55);
}
