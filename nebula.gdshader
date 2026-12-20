shader_type sky;
// Port of RC26's UE5 material M_SpaceSky, with the values from MI_SpaceSky. Colours are linear, as in UE.
uniform vec3 space_color = vec3(0.1942, 0.22656, 0.45313);
uniform vec3 nebula_a = vec3(0.08594, 0.12891, 0.40104);
uniform vec3 nebula_b = vec3(0.15663, 0.18824, 0.36);
uniform float nebula = 10.0;
uniform float coverage = 1.0;
uniform float stars = 2.388;
uniform float star_density = 1.0;
uniform float star_size = 0.792;
/// UE uses 0. Turned here so the nebula is in the window rather than behind the open rear wall.
uniform float yaw_degrees = 165.0;
/// Picks a different cloud pattern.
uniform int seed = 1313;
/// Stands in for UE's fixed camera exposure.
uniform float exposure = 0.085;

// Integer hash. UE's fract(sin()) one is rounding-sensitive: it left seams here and differs between graphics cards.
float h1(vec3 c) {
	uvec3 v = uvec3(ivec3(c) + ivec3(seed, 4096, 4096)) * uvec3(1664525u, 1013904223u, 2654435761u);
	uint h = v.x ^ (v.y >> 3u) ^ (v.z << 5u);
	h = (h ^ (h >> 16u)) * 2246822519u;
	h = (h ^ (h >> 13u)) * 3266489917u;
	return float((h ^ (h >> 16u)) & 0xffffffu) / 16777216.0;
}

float noise(vec3 q) {
	vec3 i0 = floor(q), f = fract(q);
	f = f * f * (3.0 - 2.0 * f);
	float h[8];
	for (int k = 0; k < 8; k++) {
		h[k] = h1(i0 + vec3(float(k & 1), float((k >> 1) & 1), float((k >> 2) & 1)));
	}
	return mix(mix(mix(h[0], h[1], f.x), mix(h[2], h[3], f.x), f.y), mix(mix(h[4], h[5], f.x), mix(h[6], h[7], f.x), f.y), f.z);
}

void sky() {
	vec3 d = vec3(EYEDIR.z, -EYEDIR.x, EYEDIR.y); // Godot axes -> UE axes
	float cy = cos(radians(yaw_degrees)), sy = sin(radians(yaw_degrees));
	d = vec3(d.x * cy - d.y * sy, d.x * sy + d.y * cy, d.z);

	float n = 0.0, amp = 0.5;
	vec3 q = d * 1.6 + vec3(3.1, 7.2, 1.3);
	for (int o = 0; o < 6; o++) {
		n += amp * noise(q);
		q *= 2.07;
		amp *= 0.5;
	}
	float bd = dot(d, normalize(vec3(0.35, 0.55, 0.75)));
	float band = exp(-bd * bd / 0.09);
	float neb = clamp((n - (0.62 - 0.2 * coverage)) * 2.4, 0.0, 1.0) * (0.25 + 0.75 * band);
	float hue = clamp((n - 0.5) * 3.0 + 0.5, 0.0, 1.0);
	vec3 col = space_color + neb * neb * mix(nebula_a, nebula_b, hue) * nebula + band * nebula_a * 0.12 * nebula;

	if (!AT_CUBEMAP_PASS) { // stars would only add sparkle noise to the sky's light
		float closer = min(length(dFdy(EYEDIR)) / 0.0006, 1.0); // zoomed in they stay points, or you'd see the cells they're drawn in
		for (int l = 0; l < 3; l++) {
			float sc = l == 0 ? 40.0 : l == 1 ? 120.0 : 300.0;
			float keep = clamp(1.0 - (l == 0 ? 0.15 : l == 1 ? 0.08 : 0.04) * star_density, 0.0, 1.0);
			float peak = l == 0 ? 30.0 : l == 1 ? 6.0 : 1.5;
			vec3 c = floor(d * sc);
			vec3 r = fract(sin(vec3(dot(c, vec3(12.9898, 78.233, 37.719)), dot(c, vec3(39.346, 11.135, 83.155)),
				dot(c, vec3(73.156, 52.235, 9.151)))) * 43758.5453);
			float on = clamp((fract(r.x * 7.13 + r.y * 3.71 + r.z * 1.37) - keep) / max(1.0 - keep, 0.001), 0.0, 1.0);
			float ang = length(d - normalize(c + 0.15 + 0.7 * r));
			float size = 0.0009 * star_size * (1.0 + 1.2 * on * on) * closer;
			col += exp(-ang * ang / (size * size)) * on * on * peak * (1.0 + band * 0.7 * float(l))
				* mix(vec3(1.0, 0.82, 0.65), vec3(0.72, 0.82, 1.0), r.z) * stars;
		}
	}
	COLOR = col * exposure;
}
