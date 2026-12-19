shader_type spatial;
// Static crackling round the muzzle of a rail gun that has its shot: short crooked arcs that jump about. Always faces you.
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never;

const int ARCS = 4;

varying flat float gun;

float random(vec2 at) {
	return fract(sin(dot(at, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	gun = float(INSTANCE_ID) * 7.0;
	vec4 middle = VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0);
	vec4 here = middle + vec4(VERTEX.xy * length(MODEL_MATRIX[0].xyz), 0.0, 0.0);
	// Drawn as if a barrel's length nearer, so the gun's own barrel doesn't hide it from behind.
	vec4 near = PROJECTION_MATRIX * vec4(here.xyz * max(1.0 - 2.2 / length(middle.xyz), 0.1), 1.0);
	POSITION = PROJECTION_MATRIX * here;
	POSITION.z = near.z / near.w * POSITION.w;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float pixel = fwidth(p.x);
	float light = 0.0;
	for (int i = 0; i < ARCS; i++) {
		float clock = TIME * 17.0 + float(i) * 0.37 + gun * 0.13;
		vec2 seed = vec2(mod(floor(clock), 512.0), gun + float(i) * 3.1);
		if (random(seed) > 0.55) {
			continue; // quiet for a moment
		}
		// From one side of the muzzle to somewhere further round and further out.
		float angle = random(seed + 1.3) * TAU;
		float turn = angle + mix(0.5, 2.2, random(seed + 2.9));
		vec2 from = vec2(cos(angle), sin(angle)) * 0.16;
		vec2 to = vec2(cos(turn), sin(turn)) * mix(0.3, 0.8, random(seed + 4.1));
		vec2 way = to - from;
		float size = length(way);
		way /= size;
		float along = dot(p - from, way) / size;
		float aside = dot(p - from, vec2(-way.y, way.x));
		float kink = clamp(along, 0.0, 1.0) * 6.0;
		float bend = mix(random(seed + floor(kink) * 5.7), random(seed + (floor(kink) + 1.0) * 5.7), fract(kink)) - 0.5;
		aside -= bend * 0.26 * sin(clamp(along, 0.0, 1.0) * PI);
		float past = max(max(-along, along - 1.0), 0.0) * size;
		float off = length(vec2(aside, past));
		float wide = max(0.011, pixel * 0.8); // or it would shimmer from afar
		float arc = exp(-off * off / (wide * wide)) + exp(-off * 22.0) * 0.12;
		light += arc * (1.0 - 0.6 * clamp(along, 0.0, 1.0)) * (1.0 - fract(clock) * 0.7);
	}
	light += exp(-dot(p, p) * 60.0) * 0.12;
	ALBEDO = (COLOR.rgb + light * 0.4) * light * smoothstep(1.0, 0.85, length(p));
}
