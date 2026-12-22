shader_type spatial;
// The bridges' grip-plate deck: diamond tread drawn here rather than baked, so it's sharp however close you get.
// Each panel's wear and dirt come from the hangar's fine grain and a broad blotch, both repeating.

#include "res://maps/bridge/bend.gdshaderinc"
#include "res://maps/haze.gdshaderinc"
#include "res://maps/sun.gdshaderinc"
#include "res://maps/sunlight.gdshaderinc"

uniform sampler2D detail_map : hint_default_white, filter_linear_mipmap, repeat_enable;

varying vec3 place;
varying float up;
varying vec3 world;
varying vec3 along; // the way its x and z go, once it's bent
varying vec3 across;

const float TREAD = 0.11; // metres between treads

void vertex() {
	place = VERTEX;
	up = NORMAL.y;
	vec3 on = VERTEX + vec3(0.1, 0.0, 0.0);
	vec3 aside = VERTEX + vec3(0.0, 0.0, 0.1);
	vec3 spare = NORMAL;
	vec3 spare_too = TANGENT;
	bend(on, spare, spare_too);
	bend(aside, spare, spare_too);
	bend(VERTEX, NORMAL, TANGENT);
	along = normalize(on - VERTEX);
	across = normalize(aside - VERTEX);
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// How high the tread is at a point, 0 to 1: lens-shaped bumps, every other one turned the other way.
float tread(vec2 at) {
	vec2 cell = floor(at);
	vec2 f = fract(at) - 0.5;
	float turn = mod(cell.x + cell.y, 2.0) > 0.5 ? 1.0 : -1.0;
	vec2 r = vec2(f.x + f.y * turn, f.y - f.x * turn) * 0.7071;
	return 1.0 - smoothstep(0.6, 1.0, length(vec2(r.x / 0.36, r.y / 0.085)));
}

void fragment() {
	vec2 at = place.xz / TREAD;
	float blur = max(fwidth(at.x), fwidth(at.y));
	float sharp = (1.0 - smoothstep(0.25, 0.7, blur)) * step(0.6, up);
	float h = tread(at) * sharp;
	float e = 0.08;
	vec2 slope = vec2(tread(at + vec2(e, 0)) - tread(at - vec2(e, 0)), tread(at + vec2(0, e)) - tread(at - vec2(0, e))) * sharp;
	vec3 tilt = (VIEW_MATRIX * MODEL_MATRIX * vec4(-along * slope.x * 2.0 - across * slope.y * 2.0, 0.0)).xyz;
	NORMAL = normalize(NORMAL + tilt);

	vec3 grain = texture(detail_map, place.xz / 1.6).rgb;
	float blotch = texture(detail_map, world.xz / 23.0 + 0.37).b;
	// Dirt: in broad patches, piled up against the side beams, and settled between the treads.
	float dirt = smoothstep(0.48, 0.68, blotch + (grain.b - 0.5) * 0.6);
	dirt = max(dirt, smoothstep(5.0, 7.9, abs(place.z)) * (0.6 + grain.b * 0.5));
	dirt = clamp(dirt + (1.0 - h) * 0.06 * sharp, 0.0, 1.0);
	// Tyre scuffs: long dark streaks along the road.
	float scuff = smoothstep(0.5, 0.62, texture(detail_map, vec2(place.x / 14.0, place.z / 0.7) + 0.61).b);
	vec3 steel = vec3(0.15, 0.155, 0.16) * (0.85 + grain.b * 0.3);
	steel = mix(steel, vec3(0.34, 0.345, 0.35), h * 0.8); // the tops of the treads worn bright
	steel = mix(steel, vec3(0.06, 0.058, 0.055), scuff * 0.7);
	ALBEDO = mix(steel, vec3(0.16, 0.135, 0.10) * (0.8 + grain.g * 0.4), dirt * 0.85 * (1.0 - h * 0.4));
	METALLIC = mix(0.55, 0.1, dirt);
	ROUGHNESS = mix(0.6, 0.38, h) + dirt * 0.3 - scuff * 0.1;
	sunned = under_sun(world) * under_land(world);
	FOG = haze(world, CAMERA_POSITION_WORLD, 1.0);
}
