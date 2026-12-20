shader_type spatial;
render_mode unshaded;
// The fighter far outside the window (tools/make_ship.gd), lit by the asteroids' sun. Vertex alpha: 1 hull, 0.8 glass,
// 0.5 a blinking light, 0.25 a steady one.
uniform vec3 to_sun = vec3(0.78, 0.46, -0.42);
varying vec3 at;
varying vec3 facing;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(0.0, 1.0, fract(p));
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	at = VERTEX;
	facing = NORMAL;
}

void fragment() {
	if (COLOR.a < 0.7) {
		ALBEDO = COLOR.rgb * (COLOR.a > 0.4 ? 0.1 + 1.6 * smoothstep(0.80, 0.97, sin(TIME * 3.0)) : 2.4);
	} else {
		vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		vec3 seen_from = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
		vec3 sun_way = normalize(to_sun);
		float edge = pow(1.0 - clamp(dot(n, seen_from), 0.0, 1.0), 3.0);
		float sun = max(dot(n, sun_way), 0.0);
		vec3 lit;
		if (COLOR.a < 0.9) {
			lit = COLOR.rgb + vec3(0.06, 0.09, 0.18) * (0.5 + 0.5 * n.y) + vec3(0.15, 0.2, 0.35) * edge;
			lit += vec3(0.7, 0.65, 0.55) * pow(max(dot(n, normalize(sun_way + seen_from)), 0.0), 60.0);
		} else {
			vec3 f = abs(facing);
			vec2 p = f.x > max(f.y, f.z) ? at.zy : f.y > f.z ? at.zx : at.xy;
			// Small plates in staggered rows, each a slightly different shade, with a dark seam.
			const vec2 size = vec2(1.15, 0.52);
			float row = floor(p.y / size.y);
			vec2 plate = vec2(p.x / size.x + hash(vec2(row, 3.0)), p.y / size.y);
			vec2 in_plate = abs(fract(plate) - 0.5) * size;
			vec2 wide = fwidth(p) + 0.0005;
			vec2 seam = smoothstep(size * 0.5 - 0.022 - wide, size * 0.5 - 0.005, in_plate) * min(vec2(0.05) / wide, vec2(1.0));
			float grime = noise(p * vec2(0.5, 2.6)) * 0.6 + noise(p * vec2(1.7, 6.0)) * 0.4; // streaked back along the ship
			vec3 color = COLOR.rgb * mix(0.82, 1.12, hash(floor(plate))) * mix(0.62, 1.12, smoothstep(0.2, 0.65, grime)) * (1.0 - 0.45 * max(seam.x, seam.y));
			lit = color * (vec3(2.15, 2.0, 1.8) * sun + vec3(0.10, 0.13, 0.23) + vec3(0.04, 0.03, 0.08) * (0.5 - 0.5 * n.y));
			lit += vec3(0.03, 0.05, 0.11) * edge;
		}
		ALBEDO = mix(lit, vec3(0.03, 0.036, 0.07), 0.08);
	}
}
