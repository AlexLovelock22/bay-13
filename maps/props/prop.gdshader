shader_type spatial;
// The yard's small things (build/props.gd): their baked paint, made whatever colour it's wanted in where there's still paint left, with
// fine grain, and dirtied by where they stand, so no two look the same.

#include "res://maps/haze.gdshaderinc"
#include "res://maps/sun.gdshaderinc"
#include "res://maps/sunlight.gdshaderinc"

uniform sampler2D color_map : source_color, filter_linear_mipmap_anisotropic; // its alpha is how much paint's left
uniform sampler2D orm_map : hint_default_white, filter_linear_mipmap;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D detail_map : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec3 paint : source_color = vec3(0.798, 0.788, 0.761); // as it's baked: off-white
uniform float grain : hint_range(0.0, 1.0) = 0.5;
uniform float dusty : hint_range(0.0, 1.0) = 0.45;
uniform float stained : hint_range(0.0, 1.0) = 0.5;

const vec3 BAKED = vec3(0.60, 0.585, 0.54);

varying vec3 place;
varying vec3 facing;
varying vec3 world;
varying vec3 way;

void vertex() {
	place = VERTEX / 0.9; // the grain repeats every 90 cm
	facing = abs(NORMAL);
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	way = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 at = facing.z > 0.6 ? place.xy : facing.x > facing.y ? place.zy : place.xz;
	vec3 detail = texture(detail_map, vec2(at.x, -at.y)).rgb;
	vec3 orm = texture(orm_map, UV).rgb;
	vec4 baked = texture(color_map, UV);
	vec3 wanted = paint / BAKED * COLOR.rgb / 0.75; // COLOR is for things in several colours, like a pallet of drums
	vec3 color = baked.rgb * mix(vec3(1.0), wanted, baked.a) * (1.0 + (detail.b - 0.5) * 1.6 * grain);
	float patchy = texture(detail_map, world.xz / 7.0 + world.y / 11.0).b;
	float runs = texture(detail_map, vec2((world.x + world.z) / 2.3, world.y / 31.0)).b; // down its sides
	float upright = 1.0 - smoothstep(0.5, 0.9, abs(way.y));
	color = mix(color, color * vec3(0.62, 0.47, 0.35), smoothstep(0.50, 0.68, runs) * upright * stained);
	color *= 0.86 + 0.28 * patchy;
	float dust = smoothstep(0.55, 0.95, way.y) * smoothstep(0.38, 0.62, patchy + (detail.b - 0.5) * 0.5) * dusty;
	color = mix(color, vec3(0.235, 0.20, 0.15) * (0.8 + detail.b * 0.4), dust);

	ALBEDO = color;
	AO = orm.r;
	AO_LIGHT_AFFECT = 0.25;
	ROUGHNESS = mix(orm.g + (0.5 - detail.b) * 0.3 * grain, 0.88, dust);
	METALLIC = orm.b * (1.0 - dust);
	NORMAL_MAP = vec3(texture(normal_map, UV).rg + (detail.rg - 0.5) * grain * 0.7, 1.0);
	sunned = under_sun(world) * under_land(world);
	FOG = haze(world, CAMERA_POSITION_WORLD, 1.0);
}
