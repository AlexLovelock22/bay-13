shader_type spatial;
// The build pad: dark glass with LED lines on the build cells (0.5 m), ported from RC26's M_BuildGrid.
// The lines stay dim and light up around the spot being looked at. build/pad.gd sets look_* and the mirror image.

group_uniforms glass;
uniform vec3 glass_color = vec3(0.006, 0.016, 0.045); // linear
uniform float glass_roughness : hint_range(0, 1) = 0.28;
uniform float reflection_min : hint_range(0, 1) = 0.13; // how much it mirrors looking straight down
uniform float reflection_max : hint_range(0, 1) = 0.42; // and at a shallow angle
uniform float wobble : hint_range(0, 0.05) = 0.004;

group_uniforms lines;
uniform vec3 line_color = vec3(0.08, 0.45, 1.0); // linear
uniform float line_intensity = 3.0;
uniform float line_width = 0.006; // half width, metres
uniform float halo_width = 0.03;
uniform float halo_amount = 0.08;
uniform float depth = 0.04; // a blurred copy of the lines this far under the glass
uniform float depth_glow = 0.05;

group_uniforms focus;
uniform float dim_level : hint_range(0, 1) = 0.024; // brightness where nobody is looking
uniform float hot_radius = 2.0; // metres

group_uniforms set_by_script;
uniform vec3 look_at;
uniform float look_amount = 0.0;
uniform sampler2D mirror : hint_default_black, filter_linear, repeat_disable;
uniform mat4 mirror_from; // where you were looking from when the mirror image was taken, which may be a frame ago

const float CELL = 0.5;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec4 r = fract(sin(vec4(dot(i, vec2(127.1, 311.7)), dot(i + vec2(1, 0), vec2(127.1, 311.7)), dot(i + vec2(0, 1), vec2(127.1, 311.7)), dot(i + 1.0, vec2(127.1, 311.7)))) * 43758.5453);
	return mix(mix(r.x, r.y, f.x), mix(r.z, r.w, f.x), f.y);
}

void fragment() {
	vec2 p = world.xz / CELL + 0.5; // cell edges on whole numbers
	vec2 d = (0.5 - abs(fract(p) - 0.5)) * CELL; // metres to the nearest line
	// Lines thinner than a pixel stay a pixel wide but get fainter, so they don't shimmer far away.
	vec2 pixel = max(fwidth(world.xz), 1e-5);
	vec2 width = max(vec2(line_width), pixel * 0.5);
	vec2 l = (1.0 - clamp((d - width) / pixel + 0.5, 0.0, 1.0)) * line_width / width;
	float halo = max(exp(-d.x / halo_width), exp(-d.y / halo_width));

	vec3 view = normalize(CAMERA_POSITION_WORLD - world);
	vec2 q = (world.xz - view.xz / max(view.y, 0.15) * depth) / CELL + 0.5;
	vec2 e = (0.5 - abs(fract(q) - 0.5)) * CELL;
	float deep = max(exp(-e.x / (halo_width * 1.5)), exp(-e.y / (halo_width * 1.5)));

	vec2 away = world.xz - look_at.xz;
	float lit = mix(dim_level, 1.0, look_amount * exp(-dot(away, away) / (hot_radius * hot_radius)));
	vec3 glow = line_color * line_intensity * lit * (max(l.x, l.y) + halo * halo_amount + deep * depth_glow);

	vec2 w = world.xz / 1.5;
	vec2 slope = (vec2(noise(w + vec2(0.05, 0)), noise(w + vec2(0, 0.05))) - noise(w)) / 0.05;
	vec4 clip = mirror_from * vec4(world, 1.0);
	vec3 image = texture(mirror, clip.xy / clip.w * 0.5 + 0.5 + slope * wobble).rgb;
	image = any(isnan(image)) || any(isinf(image)) ? vec3(0.0) : image; // one of those spreads to everything the room's reflections light
	float fresnel = mix(reflection_min, reflection_max, pow(1.0 - clamp(view.y, 0.0, 1.0), 4.0));

	ALBEDO = glass_color;
	ROUGHNESS = glass_roughness;
	SPECULAR = 0.0; // the mirror image already has the lights in it
	EMISSION = glow + image * fresnel;
}
