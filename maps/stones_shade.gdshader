shader_type spatial;
render_mode skip_vertex_transform, unshaded, shadows_disabled, depth_draw_never;
// The shade round the foot of each of the yard's loose stones: a soft dark patch on the ground, more of it away from the sun. They're
// too many and too small for real shadows.
#include "res://maps/stones.gdshaderinc"
uniform vec2 sunward = vec2(0.0); // the way the sun is, on the level
varying float out_from; // 0 in the middle, 1 at its edge
varying flat float dark;

void vertex() {
	vec3 place = MODEL_MATRIX[3].xyz;
	vec2 uv;
	vec3 lie;
	vec4 bake;
	mat3 turn;
	float big = stone_at(MODEL_MATRIX, distance(place.xz, CAMERA_POSITION_WORLD.xz), turn, uv, lie, bake);
	vec3 at = place + turn * VERTEX * big * 1.5;
	at.xz -= sunward * big * 0.20;
	at.y = high_up(textureLod(heights, uv, 0.0).r) - dot(lie.xz, at.xz - place.xz) / max(lie.y, 0.5) + 0.01;
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	VERTEX -= normalize(VERTEX) * 0.05; // a little nearer, so it isn't in the ground
	out_from = UV.x;
	dark = bake.a * step(0.001, big);
}

void fragment() {
	ALBEDO = vec3(0.020, 0.015, 0.010);
	ALPHA = (1.0 - smoothstep(0.35, 1.0, out_from)) * 0.62 * dark;
}
