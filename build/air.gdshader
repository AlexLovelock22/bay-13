shader_type spatial;
render_mode unshaded, blend_add, cull_front, depth_test_disabled, depth_draw_never, shadows_disabled;
// The hangar's air: light shafts and low mist, added up along each line of sight through the room in a few steps.
#include "res://build/hangar_light.gdshaderinc"
uniform sampler2D depth : hint_depth_texture, filter_nearest;
uniform sampler2D clouds : repeat_enable, filter_linear;
uniform vec3 low = vec3(-10.4, -0.27, -17.3);
uniform vec3 high = vec3(10.4, 13.9, 18.7);
uniform float shafts = 1.0;
uniform float mist = 1.0;
const int STEPS = 5;
const int MIST_STEPS = 3;
const float MIST_TOP = 1.3;

void fragment() {
	vec4 seen = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth, SCREEN_UV).r, 1.0);
	vec3 from = INV_VIEW_MATRIX[3].xyz;
	vec3 way = (INV_VIEW_MATRIX * vec4(seen.xyz / seen.w, 1.0)).xyz - from;
	float reach = length(way);
	way /= reach;
	vec3 slope = 1.0 / (way + vec3(lessThan(abs(way), vec3(1e-5))) * 1e-5);
	vec3 a = (low - from) * slope;
	vec3 b = (high - from) * slope;
	vec3 near = min(a, b);
	vec3 far = max(a, b);
	float start = max(max(near.x, near.y), max(near.z, 0.0));
	float end = min(min(far.x, far.y), min(far.z, reach));
	if (end <= start) {
		discard;
	}
	float jitter = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));

	float pace = (end - start) / float(STEPS);
	float from_window = 0.0;
	float from_lamps = 0.0;
	for (int i = 0; i < STEPS && shafts > 0.0; i++) {
		vec3 p = from + way * (start + (float(i) + jitter) * pace);
		float thick = 1.0 + 0.35 * sin(p.x * 0.55 + TIME * 0.11) * sin(p.z * 0.43 - TIME * 0.09 + p.y * 0.3);
		from_window += window_light(p) * thick;
		from_lamps += lamp_light(p) * thick;
	}
	float facing = max(dot(way, vec3(-0.11, 0.39, 0.92)), 0.0); // haze is brightest looking towards the light
	vec3 light = (WINDOW_LIGHT * from_window * mix(0.8, 1.1, facing * facing) * 0.0085 + LAMP_LIGHT * from_lamps * 0.0060) * pace * shafts;

	// The mist only needs the part of the line near the floor.
	float m0 = (low.y - from.y) * slope.y;
	float m1 = (MIST_TOP - from.y) * slope.y;
	float mist_start = max(start, min(m0, m1));
	float mist_end = min(end, max(m0, m1));
	if (mist_end > mist_start && mist > 0.0) {
		float mist_pace = (mist_end - mist_start) / float(MIST_STEPS);
		float sum = 0.0;
		for (int i = 0; i < MIST_STEPS; i++) {
			vec3 p = from + way * (mist_start + (float(i) + jitter) * mist_pace);
			float up = (p.y - low.y) / (MIST_TOP - low.y);
			float where = max(smoothstep(7.0, 17.0, p.z), smoothstep(-9.0, -16.5, p.z)); // by the window and the blast door
			where = max(where, 0.35 * smoothstep(7.0, 10.0, abs(p.x))); // and a little along the walls
			float curl = textureLod(clouds, p.xz * 0.055 + vec2(TIME * 0.006, -TIME * 0.004), 0.0).r;
			curl *= textureLod(clouds, p.xz * 0.13 + vec2(-TIME * 0.009, TIME * 0.005) + p.y * 0.12, 0.0).g * 1.6;
			sum += where * smoothstep(0.12, 0.55, curl) * pow(1.0 - clamp(up, 0.0, 1.0), 1.6);
		}
		light += vec3(0.36, 0.50, 0.72) * (1.0 - exp(-sum * mist_pace * 0.22)) * 0.26 * mist;
	}
	ALBEDO = light;
}
