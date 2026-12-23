// What the forcefield's light (build/field_glow.gdshader) and the shimmer behind it (build/field_haze.gdshader) have in common.
// UV is how far round and how far up, in hexagons.

const int HITS = 16;
uniform sampler2D noise_map : hint_default_white, filter_linear_mipmap, repeat_enable; // two kinds of cloud: red and green
uniform float round_ = 1000.0; // hexagons all the way round
uniform vec4 you; // where your robot is, and how big
uniform int hit_count = 0;
uniform vec4 hits[HITS]; // where, and how far through it is, 0 to 1
uniform vec4 powers[HITS]; // how far it spreads in metres, how bright, and a random number

// 1 where your robot's right up against it, to 0 this many metres off.
float closeness(vec3 at, float far) {
	return 1.0 - clamp((distance(at, you.xyz) - you.w) / far, 0.0, 1.0);
}

// Looks up the noise so that it meets itself on the way round.
vec2 noise_at(vec2 uv, float size, vec2 drift) {
	return vec2(uv.x * max(round(round_ * size), 1.0) / round_, uv.y * size) + drift;
}

// How far out a hit's front has got, as a share of how far it spreads: fast, then slower.
float front(float age) {
	return 1.0 - pow(1.0 - age, 2.5);
}
