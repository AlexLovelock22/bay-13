shader_type spatial;
render_mode cull_disabled;
// The scrub, grass and pines (tools/make_plants.py), in the canyon's shade (maps/canyon.gdshader). Each plant's its own colour, from
// green to dried out, goes darker towards its foot, and moves in the wind.
#include "res://maps/haze.gdshaderinc"
#include "res://maps/sun.gdshaderinc"
#include "res://maps/wash.gdshaderinc"
uniform sampler2D look : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D baked : repeat_disable, filter_linear_mipmap;
#include "res://maps/yard_look.gdshaderinc"
uniform vec2 middle;
uniform float size = 1024.0;
uniform float bends = 0.06; // how far its top moves, for each metre it's high
uniform float dries = 0.55; // how much of it goes brown
uniform float shut = 0.45; // how dark it is at its foot
uniform bool low = false; // a bush or a tuft, which the sliders change
varying vec3 at;
varying vec3 out_of;
varying flat vec3 tint;
varying flat vec2 ground;
varying float high;
varying float clouded;

void vertex() {
	vec3 place = MODEL_MATRIX[3].xyz;
	high = clamp(VERTEX.y, 0.0, 1.0);
	if (low) {
		VERTEX *= fract(sin(dot(place.xz, vec2(39.35, 11.14))) * 251.7) < bush_share ? bush_size : 0.0;
	}
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float gust = textureLod(noise, place.xz * 0.006 - TIME * vec2(0.022, 0.009), 2.0).r;
	float tall = length(MODEL_MATRIX[1].xyz);
	float sway = high * high * tall * bends * (0.35 + gust * 1.3);
	at.xz += vec2(sin(TIME * 1.7 + place.x * 0.6 + VERTEX.z * 2.0), cos(TIME * 1.3 + place.z * 0.7 + VERTEX.x * 2.0)) * sway * 0.5 + vec2(0.8, 0.3) * sway * gust;
	vec2 blown = washed(at.xz, TIME) * high * tall; // scrub's stiffer than grass
	at += vec3(blown.x, -length(blown) * 0.45, blown.y) * 0.32;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(at, 1.0)).xyz;
	out_of = normalize(mat3(MODEL_MATRIX) * NORMAL);
	float own = fract(sin(dot(place.xz, vec2(12.99, 78.23))) * 437.58);
	float dry = clamp(textureLod(noise, place.xz * 0.0113, 0.0).r * 1.3 - 0.35 + own * 0.35, 0.0, 1.0) * dries;
	tint = mix(vec3(1.30, 1.18, 0.96), vec3(1.62, 1.28, 0.92), dry) * mix(0.72, 1.08, fract(own * 7.3));
	if (low) {
		tint = grass_tint(tint);
	}
	ground = textureLod(baked, ((place.xz - middle) / bigger + size * 0.5 + 0.5) / size, 0.0).ba;
	ground.x = high_up(ground.x);
}

void fragment() {
	vec4 leaf = texture(look, UV);
	float grey = dot(leaf.rgb, vec3(0.33));
	leaf.rgb *= mix(0.62, 1.35, smoothstep(0.02, 0.16, grey)); // more between one leaf and the next
	ALBEDO = mix(leaf.rgb, vec3(grey), 0.48) * tint * mix(shut, 1.0, smoothstep(0.0, 0.7, high)) * mix(0.6, 1.0, ground.y);
	ALPHA = leaf.a;
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	ROUGHNESS = 0.9;
	SPECULAR = 0.12;
	AO = ground.y;
	NORMAL = normalize(mat3(VIEW_MATRIX) * out_of);
	clouded = under_clouds(noise, at, TIME) * under_sun(at);
	FOG = haze(at, CAMERA_POSITION_WORLD, mist_patchy(texture(noise, mist_at(at, TIME)).r));
}

void light() { // as the canyon's, but some of it comes through the leaves
	float shade = LIGHT_IS_DIRECTIONAL ? min(ATTENUATION, smoothstep(-1.2, 1.2, at.y + 0.4 - ground.x) * clouded) : ATTENUATION;
	float facing = dot(NORMAL, LIGHT);
	DIFFUSE_LIGHT += (clamp(facing * 0.75 + 0.25, 0.0, 1.0) + 0.25 * clamp(-facing, 0.0, 1.0)) * shade * LIGHT_COLOR / PI;
	if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += (0.6 - 0.4 * facing) * (1.0 - shade * clamp(facing, 0.0, 1.0)) * 0.16 * LIGHT_COLOR / PI;
	}
}
