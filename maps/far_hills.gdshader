shader_type spatial;
// The hills and mountains round the river map (RCRiver._far). Grass on the flatter ground, mottled and drying in patches,
// the map's own rock on the cliffs and steep slopes, and snow lying on the peaks where it can. Lit by the sun, in each other's
// shade, and fading into the haze further off.
#include "res://maps/haze.gdshaderinc"
uniform sampler2D noise : repeat_enable, filter_linear_mipmap; // tools/make_ground_noise.py
uniform sampler2D rock_look : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grass_look : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D shaped : repeat_disable, filter_linear_mipmap_anisotropic; // tools/make_mountains.py: which way they face, x and z, how much sun they get, and snow
uniform float lush = 0.0; // as maps/canyon.gdshader's
varying vec3 at;
varying vec3 local;
varying vec3 up_way;
varying float sunny;

void vertex() {
	local = VERTEX;
	up_way = NORMAL;
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Their shape's finer in the picture than in the mesh, but the hills by the map aren't in it.
	vec4 shape = texture(shaped, local.xz / 12000.0 + 0.5);
	vec2 lie = shape.rg * 2.0 - 1.0;
	float mountain = smoothstep(420.0, 1100.0, length(max(abs(local.xz) - 510.0, 0.0)));
	vec3 n = normalize(mix(normalize(up_way), vec3(lie.x, sqrt(max(1.0 - dot(lie, lie), 0.01)), lie.y), mountain));
	sunny = mix(1.0, shape.b, mountain);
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
	float beds = texture(noise, vec2(local.y * 0.0042 + blotch * 0.25, 0.37 + (local.x + local.z) * 0.00006)).r; // it lies in layers
	vec3 distant = mix(vec3(0.125, 0.122, 0.116), vec3(0.215, 0.205, 0.188), beds * 0.6 + patch * 0.4) * (0.8 + fine * 0.4);
	rock = mix(rock, distant, smoothstep(700.0, 1500.0, away)); // its colour, far off

	float rocky = smoothstep(0.17, 0.32, steep + (patch - 0.5) * 0.16 + (fine - 0.5) * 0.08 + smoothstep(220.0, 480.0, local.y) * 0.16);
	vec3 colour = mix(grass, rock, rocky);
	float snow = smoothstep(0.30, 0.62, shape.a + (fine - 0.5) * 0.45 + (patch - 0.5) * 0.25) * mountain;
	colour = mix(colour, vec3(0.72, 0.75, 0.79), snow);
	ALBEDO = colour;
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
	NORMAL = normalize(mat3(VIEW_MATRIX) * n);
	vec4 air = haze(at, CAMERA_POSITION_WORLD, 1.0);
	FOG = vec4(air.rgb, air.a * 0.8); // a little clearer than it should be, so their shapes show
}

void light() { // as the canyon's
	float shade = LIGHT_IS_DIRECTIONAL ? sunny : ATTENUATION;
	float facing = dot(NORMAL, LIGHT);
	DIFFUSE_LIGHT += clamp(facing, 0.0, 1.0) * shade * LIGHT_COLOR / PI;
	if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += (0.6 - 0.4 * facing) * (1.0 - shade * clamp(facing, 0.0, 1.0)) * 0.16 * LIGHT_COLOR / PI;
	}
}
