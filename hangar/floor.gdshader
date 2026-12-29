shader_type spatial;
// The Bay 13 floor: worn steel deck with paint on it. It mirrors the room using the picture the build pad already takes (build/pad.gd):
// that one is taken for the pad's height, so each reflection is followed to the wall it lands on and looked up from there.

uniform sampler2D color_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable; // tools/floor_textures.py
uniform sampler2D orm_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D marks_map : hint_default_black, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D mirror : hint_default_black, filter_linear, repeat_disable;
uniform mat4 mirror_from; // where you were looking from when the mirror image was taken, which may be a frame ago

uniform float shine : hint_range(0.0, 1.5) = 1.1; // how strongly it mirrors
uniform float blur : hint_range(0.0, 0.1) = 0.022;
uniform vec3 yellow : source_color = vec3(0.72, 0.52, 0.12);
uniform vec3 white : source_color = vec3(0.60, 0.60, 0.57);

const float TILE = 4.5;
const vec3 ROOM_MIN = vec3(-9.6, -0.27, -17.2);
const vec3 ROOM_MAX = vec3(9.6, 13.2, 18.9);

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 at = world.xz / TILE;
	vec3 tile = texture(color_map, at).rgb;
	vec3 orm = texture(orm_map, at).rgb;
	vec2 bump = texture(normal_map, at).rg * 2.0 - 1.0;
	vec4 marks = texture(marks_map, vec2((world.z + 17.6) / 36.8, (10.7 - world.x) / 21.4));
	float joint = smoothstep(0.75, 0.35, orm.r);
	float paint = max(marks.r, marks.g) * (1.0 - joint);

	vec3 color = tile * mix(1.15, 0.72, marks.b);
	color = mix(color, (marks.r > marks.g ? yellow : white) * mix(0.75, 1.1, clamp(tile.g * 9.0, 0.0, 1.0)), paint * 0.9);
	color *= 1.0 - marks.a * 0.85;
	// Damp, polished patches and dull, scuffed ones.
	float rough = clamp(orm.g + (0.35 - marks.b) * 0.22 + paint * 0.18 + marks.a * 0.4, 0.08, 1.0);

	vec3 normal = normalize(vec3(bump.x, 1.0, -bump.y));
	vec3 view = normalize(CAMERA_POSITION_WORLD - world);
	vec3 ray = reflect(-view, normalize(vec3(bump.x * 0.12, 1.0, -bump.y * 0.12)));
	vec3 reach = (mix(ROOM_MIN, ROOM_MAX, step(0.0, ray)) - world) / (ray + step(abs(ray), vec3(1e-4)) * 1e-4);
	vec3 hit = world + ray * max(min(reach.x, min(reach.y, reach.z)), 0.0);
	vec4 clip = mirror_from * vec4(hit.x, -hit.y, hit.z, 1.0);
	vec2 spot = clip.xy / clip.w * 0.5 + 0.5;
	vec2 inside = smoothstep(vec2(0.0), vec2(0.04), spot) * smoothstep(vec2(1.0), vec2(0.96), spot);

	float turn = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715)))) * 6.2832;
	vec2 a = vec2(cos(turn), sin(turn)) * blur * rough * vec2(VIEWPORT_SIZE.y / VIEWPORT_SIZE.x, 1.6); // smeared towards you, as real floors do
	vec2 b = vec2(-a.y, a.x) * 0.55;
	vec3 image = (texture(mirror, spot + a).rgb + texture(mirror, spot - a).rgb + texture(mirror, spot + b).rgb + texture(mirror, spot - b).rgb) * 0.25;
	image = any(isnan(image)) || any(isinf(image)) ? vec3(0.0) : image; // one of those spreads to everything the room's reflections light
	float edge = pow(1.0 - clamp(view.y, 0.0, 1.0), 3.0);
	float strength = mix(0.10, 0.62, edge) * smoothstep(0.62, 0.14, rough) * (1.0 - joint) * shine * inside.x * inside.y;

	ALBEDO = color;
	METALLIC = 0.0;
	ROUGHNESS = rough;
	SPECULAR = 0.25;
	AO = orm.r;
	NORMAL = normalize((VIEW_MATRIX * vec4(normal, 0.0)).xyz);
	EMISSION = image * strength;
}
