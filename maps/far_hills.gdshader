shader_type spatial;
// The hills and mountains round the river map (RCRiver._far). Grass on the flatter ground, mottled and drying in patches,
// the map's own rock on the cliffs and steep slopes, with cracks running down it, and a little snow on the highest peaks.
// Lit by the sun, and fading into the haze further off.
#include "res://maps/haze.gdshaderinc"
uniform sampler2D noise : repeat_enable, filter_linear_mipmap; // tools/make_ground_noise.py
uniform sampler2D rock_look : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grass_look : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float lush = 0.0; // as maps/canyon.gdshader's
varying vec3 at;
varying vec3 local;
varying vec3 up_way;

void vertex() {
	local = VERTEX;
	up_way = NORMAL;
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 n = normalize(up_way);
	float steep = 1.0 - n.y;
	float away = distance(at, CAMERA_POSITION_WORLD);
	float blotch = texture(noise, local.xz / 900.0).r;
	float patch = texture(noise, local.xz / 160.0 + 0.37).r;
	float fine = texture(noise, local.xz / 35.0 + 0.71).g;

	// Grass, from far off: olive, browner where it's drier, mottled.
	vec3 grass = mix(mix(vec3(0.058, 0.074, 0.028), vec3(0.068, 0.076, 0.035), lush), mix(vec3(0.090, 0.080, 0.040), vec3(0.098, 0.092, 0.050), lush), smoothstep(0.35, 0.75, blotch * 0.6 + patch * 0.4));
	vec3 mottle = texture(grass_look, local.xz * 0.05).rgb / max(textureLod(grass_look, vec2(0.5), 12.0).rgb, vec3(0.01));
	grass *= mix(mottle, vec3(1.0), smoothstep(300.0, 1500.0, away)) * (0.85 + fine * 0.3);

	// Rock, from the side it faces, as the map's cliffs are.
	vec2 side = abs(n.x) > abs(n.z) ? local.zy : local.xy;
	vec3 rock = texture(rock_look, side * 0.05).rgb;
	float crack = texture(noise, side * vec2(0.011, 0.0052)).b;
	rock *= mix(0.4, 0.78, smoothstep(0.0, 0.3, crack));
	rock = mix(rock, vec3(0.120, 0.115, 0.102), smoothstep(800.0, 2500.0, away)); // its colour, far off

	float rocky = smoothstep(0.22, 0.40, steep + (patch - 0.5) * 0.18 + (fine - 0.5) * 0.10);
	vec3 colour = mix(grass, rock, rocky);
	float snow = smoothstep(720.0, 900.0, local.y + (blotch - 0.5) * 260.0) * (1.0 - smoothstep(0.30, 0.55, steep + (fine - 0.5) * 0.2));
	colour = mix(colour, vec3(0.70, 0.73, 0.76), snow);
	ALBEDO = colour;
	ROUGHNESS = mix(0.95, 0.7, snow);
	vec4 air = haze(at, CAMERA_POSITION_WORLD, 1.0);
	FOG = vec4(air.rgb, air.a * 0.8); // a little clearer than it should be, so their shapes show
}
