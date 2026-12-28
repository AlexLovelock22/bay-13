// Where each of the yard's loose stones is and how big, for the stones (maps/stones.gdshader) and the shade under them
// (maps/stones_shade.gdshader). tools/scatter.gd worked out where they lie, and their size is in how they're scaled.
#include "res://maps/place.gdshaderinc"
#include "res://maps/yard_look.gdshaderinc"
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D heights : repeat_disable, filter_linear;
uniform sampler2D baked : repeat_disable, filter_linear_mipmap; // the ground's own
uniform vec2 middle;
uniform float size = 1024.0;
uniform vec2 comes = vec2(-2.0, -1.0); // how far off it starts to show, and all of it does
uniform vec2 goes = vec2(70.0, 100.0); // and how far off it starts to go, and it's gone

float number(vec2 of) {
	return fract(sin(dot(of, vec2(12.99, 78.23))) * 437.58);
}

// How big the stone is, 0 from too far off or near. `turn` is how it's turned, `lie` which way the ground faces there, `bake` its shade.
float stone_at(mat4 where, float from, out mat3 turn, out vec2 uv, out vec3 lie, out vec4 bake) {
	vec2 on_map = (where[3].xz - middle) / bigger; // from the middle: smaller numbers, so they stay exact
	uv = (on_map + size * 0.5 + 0.5) / size;
	bake = textureLod(baked, uv, 0.0);
	lie = normalize(vec3(bake.r, sqrt(max(1.0 - dot(bake.rg, bake.rg), 0.0025)), bake.g));
	float across = length(where[0].xyz);
	turn = mat3(where) / across;
	float away = from + number(on_map + 5.1) * 12.0;
	return smoothstep(comes.x, comes.y, away) * (1.0 - smoothstep(goes.x, goes.y, away)) * across * stone_size;
}
