// Where each of the yard's loose stones lies and how big it is, for the stones (maps/stones.gdshader) and the shade under them
// (maps/stones_shade.gdshader): thick along the roads' edges and at the foot of cliffs, thin where it's only bare, and none
// where wheels go.
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D heights : repeat_disable, filter_linear;
uniform sampler2D cover : repeat_disable, filter_linear_mipmap; // these four are the ground's own
uniform sampler2D baked : repeat_disable, filter_linear_mipmap;
uniform sampler2D kinds : repeat_disable, filter_linear_mipmap;
uniform sampler2D patterns : repeat_disable, filter_linear_mipmap;
uniform vec2 middle;
uniform float size = 1024.0;
uniform vec2 comes = vec2(-2.0, -1.0); // how far off it starts to show, and all of it does
uniform vec2 goes = vec2(70.0, 100.0); // and how far off it starts to go, and it's gone
uniform vec2 sizes = vec2(0.17, 0.85); // metres across, the smallest and the biggest

float number(vec2 of) {
	return fract(sin(dot(of, vec2(12.99, 78.23))) * 437.58);
}

// How big the stone at `place` is, 0 if there's none. `lie` is which way the ground faces there, `bake` its shade.
float stone_at(vec3 place, float from, out vec2 uv, out vec3 lie, out vec4 bake) {
	vec2 on_map = place.xz - middle; // from the middle: smaller numbers, so they stay exact
	uv = (on_map + size * 0.5 + 0.5) / size;
	vec4 worn = textureLod(cover, uv, 0.0);
	vec4 kind = textureLod(kinds, uv, 0.0);
	vec4 pattern = textureLod(patterns, uv, 0.0);
	bake = textureLod(baked, uv, 0.0);
	lie = normalize(vec3(bake.r, sqrt(max(1.0 - dot(bake.rg, bake.rg), 0.0025)), bake.g));
	float off = worn.b * 12.0 + (pattern.a - 0.5) * 4.0;
	float verge = smoothstep(4.6, 7.0, off) * (1.0 - smoothstep(8.5, 11.8, off));
	float lots = max(max(verge * 0.80, worn.g * 0.95), worn.r * 0.34) * smoothstep(3.6, 6.0, worn.b * 12.0);
	lots *= smoothstep(0.30, 0.70, pattern.a * 0.55 + pattern.b * 0.45) * 1.45 + 0.04 * worn.r; // in drifts
	lots *= smoothstep(0.3, 0.9, kind.b) * (1.0 - smoothstep(0.75, 0.95, kind.r));
	float away = from + number(on_map + 5.1) * 12.0;
	float shown = smoothstep(comes.x, comes.y, away) * (1.0 - smoothstep(goes.x, goes.y, away));
	return step(number(on_map), lots) * shown * mix(sizes.x, sizes.y, pow(number(on_map + 9.3), 5.0) * (0.5 + 0.5 * max(verge, worn.g)));
}
