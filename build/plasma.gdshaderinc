// What a plasma shell (build/plasma_ball.gdshader), its trail (build/plasma_trail.gdshader) and it going off (build/plasma_burst.gdshader,
// build/plasma_ring.gdshader) have in common.

uniform sampler2D noise_map : hint_default_white, filter_linear_mipmap, repeat_enable; // two kinds of cloud: red and green

// Unlike pow(), fine with numbers below 0, whose answer can be a black dot that glow smears into a white blob.
float squared(float x) {
	return x * x;
}

// A volley closes up with distance until it's all in one place, so each is dimmer from afar or they'd add up to plain white.
float from_afar(float metres) {
	return mix(1.0, 0.60, smoothstep(40.0, 200.0, metres));
}

// And bigger than it is, or it'd be a dot.
float swollen(float metres) {
	return 1.0 + 1.2 * smoothstep(30.0, 220.0, metres);
}

float random(vec2 at) {
	return fract(sin(dot(at, vec2(127.1, 311.7))) * 43758.5453);
}

// What it shades to where it's cooler: violet from blue, and amber from an enemy's red.
vec3 cooler(vec3 color) {
	return color.b > color.r ? vec3(color.b * 0.55, color.g * 0.25, color.b) : vec3(color.r, color.r * 0.34, color.r * 0.03);
}

// From white hot, through its own colour, to the cooler one. Heat goes from 0 to 1, and past it.
vec3 heated(vec3 color, float heat) {
	float peak = max(color.r, max(color.g, color.b));
	color = max(color - min(color.r, min(color.g, color.b)) * 0.75, 0.0); // deeper, as glow and haze both wash it out
	color *= peak / max(max(color.r, max(color.g, color.b)), 0.001);
	vec3 c = mix(cooler(color) * 0.8, color, smoothstep(0.05, 0.45, heat));
	return mix(c, vec3(peak) * vec3(1.0, 0.98, 1.0), smoothstep(0.62, 1.05, heat));
}

// One crooked arc of electricity between two places, and a glow round it.
float arc(vec2 p, vec2 from, vec2 to, vec2 seed, float wide, float crooked) {
	vec2 way = to - from;
	float size = max(length(way), 0.001);
	way /= size;
	float along = clamp(dot(p - from, way) / size, 0.0, 1.0);
	float past = abs(dot(p - from, way) / size - along) * size;
	float aside = dot(p - from, vec2(-way.y, way.x));
	float bend = 0.0;
	float much = 1.0;
	for (float kinks = 4.0; kinks < 20.0; kinks *= 2.7) { // big bends, and small ones on them
		float k = along * kinks;
		bend += (mix(random(seed + floor(k) * 5.7 + kinks), random(seed + (floor(k) + 1.0) * 5.7 + kinks), fract(k)) - 0.5) * much;
		much *= 0.45;
	}
	aside -= bend * crooked * size * smoothstep(0.0, 0.15, along);
	float off = length(vec2(aside, past));
	float thin = wide * (1.0 - 0.7 * along);
	return (exp(-off * off / (thin * thin)) + 0.22 * exp(-off / (wide * 5.0))) * (1.0 - 0.55 * along);
}
