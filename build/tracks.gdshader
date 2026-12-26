shader_type spatial;
// Tyre tracks (build/tracks.gd). They darken and lighten the ground that's there, so its colour, light and shadows show through.
// Each strip's MODEL_MATRIX isn't one: it's half its width where it starts and where it ends, the way from one to the other, and
// where it starts. INSTANCE_CUSTOM: when it was laid, how far through the tread it starts, how many treads long it is, and how hard
// it was pressed (whole sixteenths) with how much it skidded (the rest).
render_mode unshaded, blend_mul, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled, skip_vertex_transform;

#include "res://maps/place.gdshaderinc"
uniform sampler2D noise_map : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D heights : repeat_disable, filter_linear;
uniform sampler2D kinds : repeat_disable, filter_linear_mipmap;
uniform sampler2D cover : repeat_disable, filter_linear_mipmap;
uniform vec2 middle;
uniform float size = 1024.0;
uniform vec2 sunward;
uniform float now;
uniform float life = 40.0;
uniform int oldest;
uniform int room = 6000;
uniform float full; // how much of the room's taken: only when it nearly is do the oldest have to go early

const float EDGE = 1.35; // how much wider than the tyre it's drawn, for what's squeezed out at its sides

varying vec2 on; // across, 1 at the tyre's edge, and along, in treads
varying vec3 at;
varying float fits; // 0 where the ground isn't where the wheel was: over the edge of a cliff
varying flat float strong;
varying flat float skid;
varying flat vec2 lit; // the sun, across and along it

void vertex() {
	float t = UV.y;
	float hand = UV.x * 2.0 - 1.0;
	vec3 side = mix(MODEL_MATRIX[0].xyz, MODEL_MATRIX[1].xyz, t);
	at = MODEL_MATRIX[3].xyz + MODEL_MATRIX[2].xyz * t + side * hand * EDGE;
	float was = at.y;
	at.y = high_up(textureLod(heights, ((at.xz - middle) / bigger + size * 0.5 + 0.5) / size, 0.0).r) + 0.02;
	fits = 1.0 - smoothstep(0.35, 0.6, abs(at.y - was));
	on = vec2(hand * EDGE, INSTANCE_CUSTOM.y + INSTANCE_CUSTOM.z * t);
	float age = mod(now - INSTANCE_CUSTOM.x + 64.0, 64.0);
	float early = mix(1.0, smoothstep(0.0, 0.15, float((INSTANCE_ID - oldest + room) % room) / float(room)), smoothstep(0.8, 1.0, full));
	strong = floor(INSTANCE_CUSTOM.w) / 16.0 * (1.0 - smoothstep(life * 0.5, life, age)) * early;
	skid = fract(INSTANCE_CUSTOM.w) / 0.9;
	vec2 along = normalize(MODEL_MATRIX[2].xz + 1e-5);
	lit = vec2(dot(sunward, normalize(MODEL_MATRIX[0].xz + 1e-5)), dot(sunward, along));
	vec4 seen = VIEW_MATRIX * vec4(at, 1.0);
	VERTEX = seen.xyz;
	POSITION = PROJECTION_MATRIX * seen;
	vec4 near = PROJECTION_MATRIX * vec4(seen.xyz * max(1.0 - 0.14 / length(seen.xyz), 0.5), 1.0); // over bumps in the ground
	POSITION.z = near.z / near.w * POSITION.w;
}

// How deep it's pressed there: chunky lugs, slanting back to each side, staggered.
float lugs(vec2 p, float soft) {
	float across = abs(p.x);
	float slant = fract(p.y * 2.0 + across * 0.45 + (p.x > 0.0 ? 0.5 : 0.0));
	float bar = smoothstep(0.08 - soft, 0.16 + soft, slant) * (1.0 - smoothstep(0.52 - soft, 0.62 + soft, slant));
	return bar * smoothstep(0.03, 0.12, across) * (1.0 - smoothstep(0.90, 1.0, across));
}

void fragment() {
	vec2 on_map = ((at.xz - middle) / bigger + size * 0.5 + 0.5) / size;
	float rock = max(texture(kinds, on_map).r, 1.0 - smoothstep(0.62, 0.84, texture(kinds, on_map).a));
	float bare = max(texture(cover, on_map).r, (1.0 - smoothstep(3.0, 7.5, texture(cover, on_map).b * 12.0)) * texture(cover, on_map).a);
	float rough = texture(noise_map, at.xz * 0.9).g;
	float patchy = texture(noise_map, at.xz * 0.13).r;
	float away = length(VERTEX);
	float amount = strong * fits * (1.0 - smoothstep(0.3, 0.7, rock)) * mix(0.75, 1.0, bare) * smoothstep(0.10, 0.40, patchy + 0.15) * (1.0 - smoothstep(60.0, 125.0, away));

	float across = abs(on.x) + (rough - 0.5) * 0.16;
	float inside = 1.0 - smoothstep(0.92, 1.04, across);
	float soft = clamp(fwidth(on.y) * 1.2, 0.0, 0.5);
	float detail = (1.0 - smoothstep(0.15, 0.5, fwidth(on.y))) * (1.0 - skid * 0.85);
	float deep = lugs(on, soft);
	float slope = deep - lugs(on + vec2(lit.x * 0.10, lit.y * 0.05), soft); // which way its sides face: towards the sun or not
	float pressed = mix(0.55, deep, detail) * (0.75 + 0.5 * rough);
	float tone = 1.0 - inside * (0.20 + 0.44 * pressed + 0.12 * skid);
	tone -= slope * detail * inside * 0.32;
	float ridge = exp(-pow((across - 1.13) / 0.09, 2.0)); // the dirt squeezed up along its sides, one lit and one not
	tone += ridge * (0.10 + 0.22 * -lit.x * sign(on.x)) * (0.5 + rough);
	ALBEDO = mix(vec3(1.0), vec3(tone) * mix(vec3(1.0), vec3(0.98, 0.95, 0.91), inside), clamp(amount, 0.0, 1.0));
}
