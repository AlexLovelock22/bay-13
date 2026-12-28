shader_type spatial;
// The boulders on the river map: tools/make_rocks.py's, in the canyon's colours and shade (maps/canyon.gdshader), with moss on
// top and soil round the foot.
#include "res://maps/haze.gdshaderinc"
#include "res://maps/sun.gdshaderinc"
uniform sampler2D shape : filter_linear_mipmap_anisotropic; // which way the stone really faces, and how open it is
uniform sampler2D stone : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D bumps : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D baked : repeat_disable, filter_linear_mipmap;
#include "res://maps/yard_look.gdshaderinc"
uniform vec2 middle;
uniform float size = 1024.0;
uniform bool hewn = false; // a ledge (tools/make_ledges.py): modelled as it is, without a `shape`
varying vec3 at; // in the world
varying vec3 grain; // on the stone, in metres
varying flat mat3 turned;
varying flat float tone;
varying flat vec2 ground; // how high the shade reaches, and how open it is there
varying flat float foot;
varying vec3 faces;
varying float opened;
varying float clouded; // how much sun gets through the clouds

void vertex() {
	float big = length(MODEL_MATRIX[0].xyz);
	turned = mat3(MODEL_MATRIX) / big;
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 place = MODEL_MATRIX[3].xyz;
	grain = VERTEX * big + place * 0.37;
	tone = mix(0.80, 1.14, fract(sin(dot(place, vec3(12.99, 78.23, 37.72))) * 437.58));
	ground = textureLod(baked, ((place.xz - middle) / bigger + size * 0.5 + 0.5) / size, 0.0).ba;
	ground.x = high_up(ground.x);
	foot = place.y - (hewn ? 0.1 : big * 0.15);
	faces = NORMAL;
	opened = COLOR.r;
}

vec3 bump(vec2 uv) {
	return vec3(texture(bumps, uv).rg * 2.0 - 1.0, 1.0);
}

void fragment() {
	vec4 carved = hewn ? vec4(0.0) : texture(shape, UV);
	vec3 n = normalize(hewn ? faces : carved.rgb * 2.0 - 1.0);
	float open = hewn ? 0.25 + 0.75 * opened : carved.a;
	vec3 w = pow(abs(n), vec3(5.0));
	w /= w.x + w.y + w.z;
	vec3 p = grain * (hewn ? 0.17 : 0.31);
	float near = dot(texture(stone, p.zy).rgb * w.x + texture(stone, p.xz).rgb * w.y + texture(stone, p.xy).rgb * w.z, vec3(0.33));
	vec4 stains = texture(noise, at.xz * 0.047 + at.y * vec2(0.031, 0.023));
	float up = (turned * n).y;
	if (hewn) { // seen close to, so its stains and moss have ragged edges
		vec4 fine = texture(noise, at.xz * 0.37 + at.y * 0.21);
		stains += (fine.a - 0.5) * 0.55 + (near - 0.2) * 1.1;
	}
	vec3 color = mix(vec3(0.11, 0.11, 0.108), vec3(0.42, 0.40, 0.365), clamp(near * 1.9 + stains.a * 0.25 - 0.1, 0.0, 1.0));
	color = mix(color, color * vec3(1.3, 0.85, 0.6), smoothstep(0.75, 0.95, stains.r) * (hewn ? 0.22 : 0.5)); // rust
	color = mix(color * 0.85, color * 1.18, smoothstep(0.25, 0.9, up)); // paler where the weather gets at it
	color = mix(color, vec3(0.085, 0.082, 0.032) * (0.6 + near), min(smoothstep(0.62, 0.95, up + (stains.g - 0.5) * 0.7) * 0.55 * moss_lots, 1.0)); // moss
	color = mix(color, vec3(0.19, 0.14, 0.095) * (0.5 + near), (1.0 - smoothstep(0.0, 0.7, at.y - foot + (stains.a - 0.5) * 0.8)) * 0.6); // soil
	if (hewn) { // it lies in fine layers
		float level = grain.y * 1.7 + (stains.r - 0.5) * 0.35 + (near - 0.2) * 1.6;
		float layer = fract(level);
		color *= mix(1.0, mix(0.74, 1.0, smoothstep(0.0, 0.12, min(layer, 1.0 - layer))) * mix(0.86, 1.08, fract(sin(floor(level) * 12.99) * 437.58)), 1.0 - smoothstep(0.45, 0.8, up));
		color *= vec3(1.02, 0.99, 0.94);
	}
	ALBEDO = color * tone * rock_light * mix(0.35, 1.0, smoothstep(0.15, 0.85, open)) * mix(0.6, 1.0, ground.y);
	AO = open * ground.y;
	ROUGHNESS = 0.94;
	SPECULAR = 0.15;
	vec3 bx = bump(p.zy);
	vec3 by = bump(p.xz);
	vec3 bz = bump(p.xy);
	vec3 local = normalize(vec3(0.0, bx.y, bx.x) * w.x + vec3(by.x, 0.0, by.y) * w.y + vec3(bz.x, bz.y, 0.0) * w.z + n * (hewn ? 1.8 : 1.3));
	NORMAL = normalize(mat3(VIEW_MATRIX) * (turned * local));
	clouded = under_clouds(noise, at, TIME) * under_sun(at);
	FOG = haze(at, CAMERA_POSITION_WORLD, mist_patchy(texture(noise, mist_at(at, TIME)).r));
}

void light() { // as the canyon's
	float shade = LIGHT_IS_DIRECTIONAL ? min(ATTENUATION, smoothstep(-1.2, 1.2, at.y + 0.4 - ground.x) * clouded) : ATTENUATION;
	float facing = dot(NORMAL, LIGHT);
	DIFFUSE_LIGHT += clamp(facing, 0.0, 1.0) * shade * LIGHT_COLOR / PI;
	if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += (0.6 - 0.4 * facing) * (1.0 - shade * clamp(facing, 0.0, 1.0)) * 0.16 * LIGHT_COLOR / PI;
	}
}
