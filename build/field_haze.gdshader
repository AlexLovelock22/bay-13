shader_type spatial;
// The shimmer of the forcefield round a map, for build/field.gd: what's behind it wavers as if through hot air when you're
// close, and jolts where it's hit. There's a thin line of light where it meets the ground. Drawn before anything else see-through.
render_mode unshaded, blend_mix, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;

#include "res://build/field.gdshaderinc"

uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D depth : hint_depth_texture, filter_nearest, repeat_disable;

const float SEEN = 80.0; // metres off that it starts
const float WAVER = 0.011; // of the screen's height

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float near = smoothstep(0.0, 0.9, closeness(world, SEEN));
	if (near <= 0.0) {
		discard;
	}
	// Hot air: two layers of wobble, rising at different speeds.
	vec2 slow = textureLod(noise_map, noise_at(UV, 0.10, vec2(0.0, TIME * 0.05)), 0.0).rg;
	vec2 fast = textureLod(noise_map, noise_at(UV, 0.31, vec2(0.37, TIME * 0.17)), 0.0).rg;
	vec2 off = (vec2(slow.r, fast.r) - 0.5) * 1.5 + (vec2(fast.g, slow.g) - 0.39) * 0.6;
	off *= WAVER * near;
	for (int i = 0; i < hit_count; i++) { // pushed out by the ring
		vec3 from = world - hits[i].xyz;
		float far = length(from) / powers[i].x;
		float ring = exp(-pow((far - front(hits[i].w)) * 7.0, 2.0)) * (1.0 - hits[i].w);
		vec2 way = (VIEW_MATRIX * vec4(from, 0.0)).xy / max(length(from), 0.01);
		off += way * vec2(1.0, -1.0) * ring * 0.018 * min(powers[i].y, 1.0) * near;
	}
	vec2 to = SCREEN_UV + off * vec2(VIEWPORT_SIZE.y / VIEWPORT_SIZE.x, 1.0);
	if (textureLod(depth, to, 0.0).r > FRAGCOORD.z) { // something in front of it, which doesn't waver
		to = SCREEN_UV;
	}
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, textureLod(depth, SCREEN_UV, 0.0).r, 1.0);
	float past = VERTEX.z - behind.z / behind.w; // metres from it to what's behind
	float meets = exp(-max(past, 0.0) * 5.0) * pow(closeness(world, SEEN * 0.65), 2.0);
	ALBEDO = textureLod(screen, to, 0.0).rgb * mix(vec3(1.0), vec3(0.93, 1.0, 1.03), near) + vec3(0.25, 0.75, 1.0) * meets * 0.3;
	ALPHA = smoothstep(0.0, 0.12, near);
}
