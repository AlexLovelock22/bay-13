shader_type spatial;
// Pollen and dust in the air (build/pollen.gd). Each speck has a place in a box that repeats for ever, and the one that's drawn is
// whichever's in front of the camera, so none are wasted behind it and they stay put as you turn. MODEL_MATRIX's middle is where
// in the box, 0 to 1. INSTANCE_CUSTOM: how it wanders, which kind it is, and how big.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, skip_vertex_transform;
#include "res://maps/haze.gdshaderinc"
#include "res://maps/sun.gdshaderinc"
#include "res://maps/wash.gdshaderinc"
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D heights : repeat_disable, filter_linear;
uniform sampler2D cover : repeat_disable, filter_linear_mipmap;
uniform vec2 middle;
uniform float size = 1024.0;
uniform vec4 pushes[4]; // explosions: where, and how far they reach
uniform float ages[4]; // seconds since

const vec3 BREEZE = vec3(1.55, -0.05, 0.64); // m/s, the way the grass leans
const float SETTLES = 5.0;
const vec3 POLLEN = vec3(1.00, 0.66, 0.20);
const vec3 FLUFF = vec3(1.00, 0.90, 0.72);
const vec3 DUST = vec3(0.88, 0.62, 0.38);

varying flat vec4 colour;
varying flat float fluffy;

// How much of the sun gets to there past what stands on the map: one look, as a speck's too small to have an edge of shade on it.
float sun_on(vec3 at) {
	vec3 from = at - sun_middle;
	vec2 across = vec2(dot(from, sun_right), -dot(from, sun_up));
	if (any(greaterThan(abs(across), sun_size * 0.498))) {
		return 1.0;
	}
	return step(textureLod(sun_tops, across / sun_size + 0.5, 0.0).r, dot(from, TO_SUN) / sun_deep + 0.5);
}

void vertex() {
	vec4 own = INSTANCE_CUSTOM;
	vec3 seed = MODEL_MATRIX[3].xyz;
	vec3 eye = CAMERA_POSITION_WORLD;
	float zoom = max(abs(PROJECTION_MATRIX[1][1]) / 1.8, 1.0); // through a gun's sights
	// Boxes inside each other, so they're thicker close by, where they're big enough to see.
	float wide = own.w < 0.35 ? 11.0 : own.w < 0.72 ? 22.0 : 44.0;
	vec3 box = vec3(wide, wide * 0.6, wide);
	vec3 ahead = -INV_VIEW_MATRIX[2].xyz * box * 0.42;
	vec3 at = seed * box + BREEZE * mix(0.6, 1.4, own.x) * TIME;
	at = eye + ahead + mod(at - eye - ahead, box) - box * 0.5;
	vec3 in_box = abs((at - eye - ahead) / box) * 2.0;
	float shown = 1.0 - smoothstep(0.75, 1.0, max(in_box.x, max(in_box.y, in_box.z)));

	// It wanders, and slow gusts carry it along: never faster than the breeze, or it would go backwards after each. (The grass's own
	// gusts, from a picture, are too sudden for this: it shook.)
	vec3 turn = TIME * mix(vec3(0.25), vec3(0.75), own.zxy) + own.xyz * 40.0;
	at += vec3(sin(turn.x), sin(turn.y) * 0.6, cos(turn.z)) * 0.35;
	vec2 on_map = at.xz - middle;
	at += vec3(0.92, 0.12, 0.38) * (0.80 * sin(dot(on_map, vec2(0.11, 0.045)) - TIME * 0.55) + 0.45 * sin(dot(on_map, vec2(-0.05, 0.13)) - TIME * 0.83));

	vec2 uv = ((at.xz - middle) / bigger + size * 0.5 + 0.5) / size;
	float up = at.y - high_up(textureLod(heights, uv, 0.0).r);
	vec2 blown = washed(at.xz, 0.0) * // held still, as its ripples would shake it
			 (1.0 - smoothstep(1.0, 3.5, up));
	at += vec3(blown.x, length(blown) * 0.7, blown.y) * 0.9;
	float stirred = min(length(blown), 1.0);
	for (int i = 0; i < 4; i++) {
		if (ages[i] < SETTLES) {
			vec3 off = at - pushes[i].xyz;
			float far = length(off) / pushes[i].w;
			float now = (1.0 - exp(-ages[i] * 9.0)) * (1.0 - smoothstep(0.4, SETTLES, ages[i])) * exp(-far * far * 0.35);
			at += normalize(off + vec3(0.0, 0.01, 0.0)) * now * pushes[i].w * 0.8;
			stirred = max(stirred, now);
		}
	}

	vec4 worn = textureLod(cover, uv, 1.0);
	float bare = max(worn.r, (1.0 - smoothstep(3.0, 7.5, worn.b * 12.0)) * worn.a);
	bool dusty = own.z > 0.58;
	fluffy = own.z < 0.06 ? 1.0 : 0.0; // a few are fluff, with a seed in the middle
	shown *= dusty ? mix(0.35, 1.0, bare) : mix(1.0, 0.25, bare);
	shown *= (1.0 - smoothstep(5.0, 13.0, up)) * smoothstep(0.0, 0.25, up);
	shown *= 1.0 + stirred * 0.8;

	// Most of its light comes through it: brightest looking towards the sun.
	vec3 to = at - eye;
	float away = length(to);
	float facing = dot(to / max(away, 0.01), TO_SUN) * 0.5 + 0.5;
	float sunny = under_land(at) * sun_on(at) * under_clouds(noise, at, TIME);
	float tumble = 0.7 + 0.3 * sin(TIME * mix(0.8, 2.6, own.y) + own.x * 60.0); // as it turns over
	float glow = sunny * tumble * (1.05 + 2.2 * pow(facing, 4.0));

	float big = fluffy > 0.5 ? 0.026 : dusty ? mix(0.0065, 0.0115, own.y) : mix(0.0085, 0.0180, own.y * own.y);
	vec4 seen = VIEW_MATRIX * vec4(at, 1.0);
	float pixel = 0.75 * -seen.z / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y * 0.5); // smaller than that it would flicker, so it dims instead
	float drawn = max(big, pixel);
	shown *= min(big * big / (drawn * drawn) * 1.8, 1.0) * smoothstep(1.0 * zoom, 3.0 * zoom, -seen.z); // none right in your face
	colour.rgb = (fluffy > 0.5 ? FLUFF : dusty ? DUST : POLLEN) * (0.25 + 0.62 * min(glow, 1.8));
	colour.a = clamp(shown * (0.18 + 0.60 * min(glow, 1.0)), 0.0, 1.0);
	if (colour.a < 0.01) {
		drawn = 0.0;
	}
	VERTEX = seen.xyz + vec3(VERTEX.xy * 2.0 * drawn, 0.0);
}

void fragment() {
	float out_there = length(UV - 0.5) * 2.0;
	float soft = smoothstep(1.0, 0.25, out_there);
	ALBEDO = colour.rgb;
	ALPHA = colour.a * mix(soft, soft * 0.45 + smoothstep(0.30, 0.15, out_there) * 0.55, fluffy);
}
