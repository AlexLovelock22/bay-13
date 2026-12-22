shader_type spatial;
// The earth thrown up along the wreck's sides (RCWreck._bank): the ground's own gravel and dirt, in its light, with a little grass
// getting back in further out. COLOR.r is how far out it is: 0 at the hull, 1 at its edge.
#include "res://maps/haze.gdshaderinc"
#include "res://maps/sun.gdshaderinc"
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D gravel_look : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D gravel_bumps : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grass_look : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 at;
varying float clouded;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = at.xz * 0.30 + at.y * 0.11;
	vec4 patches = texture(noise, at.xz * 0.043);
	vec4 small = texture(noise, at.xz * 0.21);
	vec3 soil = texture(gravel_look, uv).rgb; // both coloured as maps/canyon.gdshader does
	soil = mix(soil, vec3(dot(soil, vec3(0.33))), 0.4) * mix(vec3(0.80, 0.62, 0.45), vec3(0.96, 0.68, 0.45), patches.b) * (0.80 + 0.3 * patches.r);
	vec3 grass = texture(grass_look, at.xz * 0.42).rgb;
	grass = mix(grass, vec3(dot(grass, vec3(0.33))), 0.3) * mix(vec3(0.225, 0.262, 0.23), vec3(0.325, 0.268, 0.25), patches.g);
	float green = smoothstep(0.62, 0.92, COLOR.r + (patches.g - 0.5) * 0.9 + (small.r - 0.5) * 0.5);
	ALBEDO = mix(soil * mix(0.62, 1.0, smoothstep(0.0, 0.35, COLOR.r)), grass, green);
	vec2 bump = texture(gravel_bumps, uv).rg * 2.0 - 1.0;
	vec3 n = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
	NORMAL = normalize(mat3(VIEW_MATRIX) * normalize(n + vec3(bump.x, 0.0, bump.y) * 0.9));
	ROUGHNESS = 0.95;
	SPECULAR = 0.15;
	clouded = under_clouds(noise, at, TIME) * under_sun(at) * under_land(at);
	FOG = haze(at, CAMERA_POSITION_WORLD, 1.0);
}

void light() { // as the canyon's
	float shade = LIGHT_IS_DIRECTIONAL ? min(ATTENUATION, clouded) : ATTENUATION;
	float facing = dot(NORMAL, LIGHT);
	DIFFUSE_LIGHT += clamp(facing, 0.0, 1.0) * shade * LIGHT_COLOR / PI;
	if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += (0.6 - 0.4 * facing) * (1.0 - shade * clamp(facing, 0.0, 1.0)) * 0.16 * LIGHT_COLOR / PI;
	}
}
