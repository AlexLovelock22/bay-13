shader_type spatial;
// The breaker's yard's wreck: its baked paint, with fine grain, and weathered by where it stands. The rust stains, faded patches and
// dirt go by the place in the world, so they run on from one slice to the next and no two slices look the same. Its name is painted
// along the sides, over whatever lies flush with the plating: what stands out or is sunk in came later, or lost its paint.

#include "res://maps/haze.gdshaderinc"
#include "res://maps/sun.gdshaderinc"
#include "res://maps/wreck/hull.gdshaderinc"

uniform float dusty : hint_range(0.0, 1.0) = 0.5;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap; // tools/make_ground_noise.py: the clouds

uniform sampler2D tops : repeat_disable, filter_linear_mipmap; // how high the land is, as for the river
uniform vec2 middle;
uniform float size = 1024.0;

// How shut in it is by what stands in the ship, which isn't in what's baked piece by piece: tools/shade_wreck.py. Red is for the
// hull, from the parts alone, alpha for the parts, from everything. The same in both halves.
uniform sampler3D nooks : repeat_disable, filter_linear;
uniform float part = 0.0;
const vec3 NOOKS_FROM = vec3(0.0, 28.5, -25.5); // the corner of it, in the yard, with x out from the middle
const vec3 NOOKS_SIZE = vec3(108.0, 22.0, 51.0);

varying float clouded; // how much sun gets through them
varying float open;
varying vec3 aboard;
varying vec3 place;
varying vec3 facing;
varying vec3 world;
varying vec3 way;

void vertex() {
	place = VERTEX / 1.6; // the grain repeats every 1.6 m
	facing = abs(NORMAL);
	aboard = vec3(along.x + along.y * VERTEX.x, VERTEX.y, along.y * VERTEX.z);
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	way = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 at = facing.z > 0.6 ? place.xy : facing.x > facing.y ? place.zy : place.xz;
	vec3 detail = texture(detail_map, vec2(at.x, -at.y)).rgb;
	vec3 orm = texture(orm_map, UV).rgb;
	vec4 baked = texture(color_map, UV); // its alpha is how likely rust is
	vec3 color = baked.rgb * (1.0 + (detail.b - 0.5) * 2.0 * grain);
	float patchy = texture(detail_map, world.xz / 13.0 + world.y / 17.0).b;
	float stain;
	vec3 turned = abs(way);
	vec2 on = turned.z > 0.6 ? world.xy : turned.x > turned.y ? world.zy : world.xz;
	float bare = weather(color, stain, on, aboard, facing, 1.0 - smoothstep(0.5, 0.9, abs(way.y)), orm.r, clamp((baked.a - 0.1) / 0.9, 0.0, 1.0), detail);
	float dust = smoothstep(0.55, 0.95, way.y) * smoothstep(0.35, 0.62, patchy + (detail.b - 0.5) * 0.5) * dusty;
	dust *= step(0.11, baked.a); // not on glass: nothing else never rusts
	color = mix(color, vec3(0.235, 0.20, 0.15) * (0.8 + detail.b * 0.4), dust);
	float wet = 1.0 - smoothstep(-0.2, 3.5, world.y - MIST_FROM + (patchy - 0.5) * 3.0);
	color = mix(color, color * vec3(0.42, 0.46, 0.33), wet);

	// Mud up its sides from the ground, splashed and soaked in.
	float up = world.y - high_up(textureLod(tops, ((world.xz - middle) / bigger + size * 0.5 + 0.5) / size, 0.0).r);
	float splash = texture(wear_map, on / 6.3).r * 0.6 + texture(wear_map, on / 1.7).g * 0.4;
	float outside = max(step(23.8, abs(aboard.z)), step(aboard.x, -500.0)); // the end frame's put far off, to say so,
	outside *= 1.0 - 0.7 * step(aboard.x, -1500.0); // and scrap further: it's not lain there as long
	float mud = (1.0 - smoothstep(-0.2, 1.0, up / 4.2 + (splash - 0.5) * 1.1)) * outside;
	color = mix(color, vec3(0.135, 0.100, 0.066) * (0.65 + detail.b * 0.7), mud * 0.88);
	color *= 1.0 - 0.28 * (1.0 - smoothstep(0.0, 6.5, up)) * outside;

	vec3 there = vec3((world.x - middle.x) / bigger, as_drawn(world.y), (world.z - middle.y) / bigger) + normalize(way) * 0.30;
	there = (vec3(abs(there.x), there.yz) - NOOKS_FROM) / NOOKS_SIZE;
	vec4 near_it = texture(nooks, there.xzy);
	vec3 rim = min(there, 1.0 - there) * NOOKS_SIZE;
	float nook = mix(near_it.r, near_it.a, part);
	nook = mix(1.0, nook, smoothstep(0.0, 0.8, min(rim.x + step(there.x, 0.5) * 9.0, min(rim.y, rim.z))));
	float grime = smoothstep(0.80, 0.35, nook + (splash - 0.5) * 0.5) * (1.0 - bare);
	color = mix(color, color * vec3(0.52, 0.47, 0.42), grime * 0.6);
	color *= mix(1.0, nook, 0.6);

	// Earth lies on what's flat and at the ground, like the feet of the engine's stands, which were baked sunk in it and came out black.
	float earth = (1.0 - smoothstep(1.6, 3.0, up)) * smoothstep(0.6, 0.9, way.y) * step(aboard.x, -500.0) * smoothstep(0.15, 0.55, splash + patchy * 0.4);
	color = mix(color, vec3(0.215, 0.165, 0.112) * (0.65 + detail.b * 0.7), earth * 0.8);
	orm.r = mix(orm.r, max(orm.r, 0.8), earth);
	nook = mix(nook, max(nook, 0.8), earth);

	ALBEDO = color;
	AO = orm.r * nook;
	AO_LIGHT_AFFECT = 0.25;
	ROUGHNESS = mix(orm.g + (0.5 - detail.b) * 0.3 * grain, 0.88, max(max(dust, mud), max(bare, stain * 0.5)));
	METALLIC = orm.b * (1.0 - max(dust, mud)) * (1.0 - bare);
	NORMAL_MAP = vec3(texture(normal_map, UV).rg + (detail.rg - 0.5) * grain, 1.0);
	FOG = haze(world, CAMERA_POSITION_WORLD, 1.0);
	clouded = under_clouds(noise, world, TIME) * under_sun(world) * under_land(world);
	open = orm.r * nook;
}

void light() { // as the canyon's, so it sits in the same light, and with a glint
	float shade = LIGHT_IS_DIRECTIONAL ? min(ATTENUATION, clouded) : ATTENUATION;
	float facing_it = dot(NORMAL, LIGHT);
	float lit = clamp(facing_it, 0.0, 1.0) * shade * mix(1.0, open, 0.35);
	DIFFUSE_LIGHT += lit * LIGHT_COLOR / PI;
	if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += (0.6 - 0.4 * facing_it) * (1.0 - shade * clamp(facing_it, 0.0, 1.0)) * 0.16 * open * LIGHT_COLOR / PI;
	}
	float a = ROUGHNESS * ROUGHNESS;
	float d = pow(max(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0), 2.0) * (a * a - 1.0) + 1.0;
	SPECULAR_LIGHT += mix(vec3(0.04), ALBEDO, METALLIC) * min(a * a / (PI * d * d), 8.0) * 0.25 * lit * LIGHT_COLOR;
}
