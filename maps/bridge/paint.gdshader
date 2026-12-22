shader_type spatial;
// The bridges' pieces: hangar/wall.gdshader's baked paint and fine grain, bent along the road, and weathered by where it stands:
// earth settled on what faces up, a green and brown stain where the river reaches, and the river's own mist round its feet.

#include "res://maps/bridge/bend.gdshaderinc"
#include "res://maps/haze.gdshaderinc"
#include "res://maps/sun.gdshaderinc"
#include "res://maps/sunlight.gdshaderinc"

uniform sampler2D color_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D orm_map : hint_default_white, filter_linear_mipmap;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D detail_map : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float grain : hint_range(0.0, 1.0) = 0.6;
uniform float dusty : hint_range(0.0, 1.0) = 0.45;
uniform float stained : hint_range(0.0, 1.0) = 0.8;
uniform vec3 daylight : source_color = vec3(0.95, 0.935, 0.90); // takes the edge off its white, out in the sun

varying vec3 place;
varying vec3 facing;
varying vec3 world;
varying float up;

void vertex() {
	place = VERTEX / 1.6; // the grain repeats every 1.6 m
	facing = abs(NORMAL);
	bend(VERTEX, NORMAL, TANGENT);
	BINORMAL = normalize(cross(NORMAL, TANGENT)) * sign(dot(cross(NORMAL, TANGENT), BINORMAL) + 1e-6);
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	up = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz).y;
}

void fragment() {
	vec2 at = facing.z > 0.6 ? place.xy : facing.x > facing.y ? place.zy : place.xz;
	vec3 detail = texture(detail_map, vec2(at.x, -at.y)).rgb;
	vec3 orm = texture(orm_map, UV).rgb;
	vec3 color = texture(color_map, UV).rgb * daylight * (1.0 + (detail.b - 0.5) * 2.0 * grain);
	float patchy = texture(detail_map, world.xz / 11.0 + world.y / 17.0).b;

	float dust = smoothstep(0.55, 0.95, up) * smoothstep(0.35, 0.62, patchy + (detail.b - 0.5) * 0.5) * dusty;
	color = mix(color, vec3(0.235, 0.20, 0.15) * (0.8 + detail.b * 0.4), dust);
	float wet = 1.0 - smoothstep(-0.2, 2.6, world.y - MIST_FROM + (patchy - 0.5) * 3.0);
	color = mix(color, color * vec3(0.42, 0.46, 0.33), wet * stained);

	ALBEDO = color;
	AO = orm.r;
	ROUGHNESS = mix(orm.g + (0.5 - detail.b) * 0.3 * grain, 0.85, dust);
	METALLIC = orm.b * (1.0 - dust);
	NORMAL_MAP = vec3(texture(normal_map, UV).rg + (detail.rg - 0.5) * grain, 1.0);
	sunned = under_sun(world) * under_land(world);
	FOG = haze(world, CAMERA_POSITION_WORLD, 1.0);
}
