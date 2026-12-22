// What's painted on the wreck, and how it's weathered: for maps/wreck/hull.gdshader, in the yard, and adrift.gdshader, in space.

uniform sampler2D color_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D orm_map : hint_default_white, filter_linear_mipmap;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D detail_map : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float grain : hint_range(0.0, 1.0) = 0.6;
uniform float stained : hint_range(0.0, 1.0) = 0.5;
uniform float rusty : hint_range(0.0, 1.0) = 0.6; // how much of it there is, on top of what's baked

uniform sampler2D wear_map : repeat_enable, filter_linear_mipmap_anisotropic; // tools/make_wear.py
uniform sampler2D name_map : hint_default_black, filter_linear_mipmap_anisotropic, repeat_disable;
instance uniform vec2 along = vec2(0.0, 1.0); // where the piece's x 0 is along the ship, and which way its x goes
instance uniform vec2 named = vec2(-1.0, 0.0); // which of the picture's lines, if any, and where along the ship that starts
instance uniform vec4 lettered = vec4(0.0); // or both lines, one over the other, smaller: where they start along the piece and up it, how long they are, and how far out the plating they're on is
const vec2 NAME = vec2(44.0, 8.25); // a line's size, as in tools/letter_wreck.py
const float NAME_LOW = 7.6; // its lower edge, up from the hold's floor
const float SIDE = 25.0; // how far out the plating is

// Weathers the baked colour. on: where it is on its face, in metres, for the pattern to go by, with y up walls. aboard: where that is on
// the ship, as x along, y up, z across. facing: the mesh's own, all positive. upright: 1 on walls. shade: its baked shade. prone: how
// likely rust is there, 0 to 1 (tools/bake_wreck.py).
// Gives how much of it is bare rust.
float weather(inout vec3 color, inout float stain, vec2 on, vec3 aboard, vec3 facing, float upright, float shade, float prone, vec3 detail) {
	vec4 wide = texture(wear_map, on / 53.0 + 0.13);
	vec4 mid = texture(wear_map, on.yx / 17.0 + 0.41);
	vec4 near = texture(wear_map, on / 4.7);
	vec4 close = texture(wear_map, on.yx / 1.9 + 0.77); // under a millimetre
	float runs = texture(wear_map, on * vec2(1.0 / 11.0, 1.0 / 190.0) + 0.29).r * 0.6 + texture(wear_map, on * vec2(1.0 / 3.1, 1.0 / 70.0)).r * 0.4; // down the walls
	float ragged = near.g * 0.55 + close.g * 0.45;

	color *= 0.72 + 0.30 * wide.r;
	// Now and then rust has run down, in a few places only.
	stain = smoothstep(0.55, 0.80, runs) * smoothstep(0.70, 0.90, texture(wear_map, on / 71.0 + 0.57).r) * upright;
	color = mix(color, color * vec3(0.55, 0.34, 0.22), stain * stained);
	// Soot and grime in smudges, ragged at their edges.
	float smudge = smoothstep(0.62, 0.95, mid.r * 0.8 + near.r * 0.2 + (ragged - 0.5) * 0.12);
	color *= mix(vec3(1.0), vec3(0.62, 0.59, 0.56), smudge);
	if (named.x >= 0.0 && facing.z > 0.9 && (abs(abs(aboard.z) - SIDE + 0.13) < 0.145 || abs(abs(aboard.z) - SIDE - 0.15) < 0.012)) {
		vec2 at = vec2((aboard.x - named.y) / NAME.x, 1.0 - (aboard.y - NAME_LOW) / NAME.y);
		at.x = aboard.z > 0.0 ? at.x : 1.0 - at.x;
		if (all(greaterThan(at, vec2(0.0))) && all(lessThan(at, vec2(1.0)))) {
			float worn = mid.g * 0.30 + near.g * 0.40 + close.g * 0.30;
			float ink = texture(name_map, vec2(at.x, (at.y + named.x) * 0.5)).r * (1.0 - smoothstep(0.645, 0.675, worn));
			color = mix(color, vec3(0.045, 0.036, 0.030) * (0.8 + detail.b * 0.5), ink * 0.93);
		}
	}
	if (lettered.z > 0.0 && facing.z > 0.9 && abs(abs(aboard.z) - lettered.w) < 0.12) {
		vec2 at = vec2((aboard.x + 1000.0 - lettered.x) / lettered.z, 1.0 - (aboard.y - lettered.y) / (lettered.z * 0.375));
		at.x = aboard.z > 0.0 ? at.x : 1.0 - at.x;
		if (all(greaterThan(at, vec2(0.0))) && all(lessThan(at, vec2(1.0)))) {
			float worn = mid.g * 0.30 + near.g * 0.40 + close.g * 0.30;
			float ink = texture(name_map, at).r * (1.0 - smoothstep(0.645, 0.675, worn));
			color = mix(color, vec3(0.045, 0.036, 0.030) * (0.8 + detail.b * 0.5), ink * 0.93);
		}
	}
	// Small scratches and chips, down to the undercoat.
	float nick = max(smoothstep(0.45, 0.75, near.a) * 0.55, smoothstep(0.955, 0.97, close.g * 0.7 + mid.g * 0.3));
	color = mix(color, color * 0.55 + vec3(0.045, 0.036, 0.028), nick * 0.6);

	// Blooms of rust: more by the seams, where it's shaded, and spreading down from there.
	float bloom = mid.r * 0.52 + wide.g * 0.12 + near.r * 0.22 + ragged * 0.20;
	bloom += (1.0 - shade) * 0.16 + (runs - 0.5) * 0.12 * upright;
	bloom += (prone - 0.62) * 0.36;
	float edge = 1.09 - rusty * 0.46;
	float thin = smoothstep(edge - 0.09, edge, bloom); // the paint's gone brown,
	float lip = smoothstep(edge - 0.018, edge - 0.006, bloom) * (1.0 - smoothstep(edge - 0.004, edge + 0.004, bloom)); // it's lifting where it ends,
	float bare = smoothstep(edge - 0.002, edge + 0.008, bloom); // and then it's bare
	color = mix(color, color * vec3(0.76, 0.50, 0.34), thin);
	color = mix(color, color * 1.35, lip * 0.5);
	vec3 rust = mix(vec3(0.046, 0.022, 0.013), vec3(0.185, 0.070, 0.024), smoothstep(0.15, 0.85, ragged * 0.6 + close.b * 0.25 + near.r * 0.15));
	rust = mix(rust, vec3(0.30, 0.135, 0.045), smoothstep(0.80, 0.95, close.b * 0.5 + near.g * 0.5) * 0.6);
	rust *= 0.70 + 0.5 * runs;
	color = mix(color, rust, bare * 0.9);
	return bare;
}
