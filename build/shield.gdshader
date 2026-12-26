shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// The dome over a base (build/shield.gd): bright where you see it edge on, where it meets the ground, and where it's just been hit.

const int HITS = 8;
uniform vec4 tint : source_color = vec4(0.1, 0.4, 1.0, 1.0);
uniform float strength = 1.0; // less for your own, which you're always looking through
uniform float shown = 1.0; // it goes from the top down
uniform int hit_count = 0;
uniform vec4 hits[HITS]; // where, and how far through it is, 0 to 1
uniform float sizes[HITS];
uniform sampler2D depth : hint_depth_texture, filter_nearest;
varying vec3 at;
varying vec3 on;

void vertex() {
	on = VERTEX;
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// 1 on the lines between hexagons this many metres across, to 0 in the middle of them.
float comb(vec2 p) {
	p /= 3.2;
	const vec2 s = vec2(1.0, 1.7320508);
	vec4 c = floor(vec4(p, p - vec2(0.5, 1.0)) / s.xyxy) + 0.5;
	vec4 h = vec4(p - c.xy * s, p - (c.zw + 0.5) * s);
	vec2 near = abs(dot(h.xy, h.xy) < dot(h.zw, h.zw) ? h.xy : h.zw);
	float edge = max(dot(near, s * 0.5), near.x);
	return smoothstep(0.44, 0.49, edge);
}

void fragment() {
	vec3 out_ = normalize(on);
	vec3 side = pow(abs(out_), vec3(6.0));
	side /= side.x + side.y + side.z;
	float lines = comb(on.zy) * side.x + comb(on.xz) * side.y + comb(on.xy) * side.z;
	float far = length(VERTEX);
	lines *= 1.0 - smoothstep(60.0, 200.0, far);

	float edge = pow(1.0 - abs(dot(normalize(NORMAL), VIEW)), 3.0);
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth, SCREEN_UV).r, 1.0);
	float gap = -behind.z / behind.w + VERTEX.z; // metres to whatever's behind it
	float foot = 1.0 - smoothstep(0.0, 1.6, gap);

	float struck = 0.0;
	for (int i = 0; i < hit_count; i++) {
		float away = distance(at, hits[i].xyz) / max(sizes[i], 0.1);
		float age = hits[i].w;
		float ring = 1.0 - smoothstep(0.0, 0.22, abs(away - pow(age, 0.6)));
		struck += (ring + (1.0 - smoothstep(0.0, 0.8, away)) * (0.25 + lines)) * (1.0 - age);
	}
	float inside = FRONT_FACING ? 1.0 : 0.35; // don't get in the way of whoever lives in it
	float open = mix(0.12, 1.0, smoothstep(4.0, 40.0, far)); // nor of anyone right up against it
	float strong = ((0.07 + 0.42 * edge + 0.16 * lines) * inside * open + 0.55 * foot * max(open, 0.4)) * strength + 0.9 * min(struck, 1.0);
	// Going down, or coming up, there's a bright line at the top of what there is of it.
	float top = mix(-0.15, 1.05, shown);
	float line = shown < 1.0 ? 1.0 - smoothstep(0.0, 0.04, abs(out_.y - top)) : 0.0;
	strong = out_.y > top ? 0.0 : strong + line;
	ALBEDO = mix(tint.rgb, vec3(1.0), clamp(0.45 * struck + 0.25 * foot + 0.5 * line, 0.0, 0.8));
	ALPHA = clamp(strong, 0.0, 0.85);
}
