shader_type spatial;
render_mode unshaded;
// A piece of the wreck adrift among the asteroids outside the hangar's window. It works out its own light, as build/asteroid.gdshader
// does and from the same sun, so the hangar's lights don't touch it. There are no shadows out there, but the hold's a plain box: the
// sun only gets to what's in it through its open ends.

#include "res://maps/wreck/hull.gdshaderinc"

uniform vec3 to_sun = vec3(0.78, 0.46, -0.42); // these four as in build/asteroid.gdshader
uniform vec3 sunlight = vec3(2.5, 2.3, 2.05);
uniform vec3 glow = vec3(0.035, 0.045, 0.085);
uniform vec3 haze = vec3(0.03, 0.036, 0.07);
uniform float dark = 0.0; // 1 for what's between the plates
uniform float long = 38.0; // the hold's length

const vec3 HOLD_LOW = vec3(0.0, -0.4, -23.6);
const vec3 HOLD_HIGH = vec3(1.0, 19.5, 23.6); // x is times `long`

varying vec3 aboard;
varying vec3 place;
varying vec3 facing;
varying flat vec3 sun_aboard;

void vertex() {
	place = VERTEX / 1.6;
	facing = abs(NORMAL);
	aboard = vec3(along.x + along.y * VERTEX.x, VERTEX.y, along.y * VERTEX.z);
	vec3 s = normalize(to_sun) * mat3(MODEL_MATRIX); // on the piece,
	sun_aboard = normalize(vec3(s.x * along.y, s.y, s.z * along.y)); // and on the ship
}

// Whether the sun gets there: 1 outside the hold, and in it if the way to the sun leaves by an end.
float sunny() {
	vec3 low = HOLD_LOW;
	vec3 high = HOLD_HIGH * vec3(long, 1.0, 1.0);
	if (aboard.y < low.y || aboard.y > high.y || abs(aboard.z) > high.z) {
		return 1.0;
	}
	vec3 s = sun_aboard + vec3(equal(sun_aboard, vec3(0.0))) * 1e-5;
	vec3 out_by = (mix(low, high, step(vec3(0.0), s)) - aboard) / s;
	float side = min(out_by.y, out_by.z);
	float at_end = aboard.x + s.x * side; // how far along it'd be when it meets a wall
	return max(smoothstep(0.35, -0.35, at_end), smoothstep(long - 0.35, long + 0.35, at_end));
}

void fragment() {
	vec2 at = facing.z > 0.6 ? place.xy : facing.x > facing.y ? place.zy : place.xz;
	vec3 detail = texture(detail_map, vec2(at.x, -at.y)).rgb;
	vec3 orm = texture(orm_map, UV).rgb;
	vec4 baked = texture(color_map, UV); // its alpha is how likely rust is
	vec3 color = baked.rgb * (1.0 + (detail.b - 0.5) * 2.0 * grain);
	float stain;
	vec2 on = facing.z > 0.6 ? aboard.xy : facing.x > facing.y ? aboard.zy : aboard.xz;
	float bare = weather(color, stain, on, aboard, facing, 1.0 - smoothstep(0.5, 0.9, facing.y), orm.r, clamp((baked.a - 0.1) / 0.9, 0.0, 1.0), detail);

	vec2 bump = (texture(normal_map, UV).rg + (detail.rg - 0.5) * grain) * 2.0 - 1.0;
	vec3 n = normalize(TANGENT * bump.x + BINORMAL * bump.y + NORMAL * sqrt(max(1.0 - dot(bump, bump), 0.05)));
	n = normalize(mix(n, NORMAL, dark));
	n = normalize(mat3(INV_VIEW_MATRIX) * n);
	vec3 flat_n = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
	vec3 seen_from = normalize(mat3(INV_VIEW_MATRIX) * VIEW);
	vec3 sun = normalize(to_sun);
	float rough = clamp(mix(orm.g, 0.9, bare), 0.25, 1.0);
	float metal = orm.b * (1.0 - bare);
	float lit = max(dot(n, sun), 0.0) * smoothstep(-0.05, 0.10, dot(flat_n, sun)) * sunny();

	// The sun's glint, on bare metal above all.
	vec3 half_way = normalize(sun + seen_from);
	float a = rough * rough;
	float d = pow(max(dot(n, half_way), 0.0), 2.0) * (a * a - 1.0) + 1.0;
	vec3 shine = mix(vec3(0.04), color, metal) * min(a * a / (3.14 * d * d), 6.0) * 0.8;
	float rim = pow(1.0 - clamp(dot(n, seen_from), 0.0, 1.0), 3.0);
	float shade = orm.r;
	vec3 seen = color * (1.0 - metal * 0.6) * (sunlight * lit * mix(1.0, shade, 0.5) + glow * 3.0 * shade) + shine * sunlight * lit + glow * rim * 0.6 * shade;
	seen = mix(seen, vec3(0.003), dark);
	ALBEDO = mix(seen, haze, clamp(-VERTEX.z / 900.0, 0.0, 0.5));
}
