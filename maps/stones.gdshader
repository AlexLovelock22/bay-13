shader_type spatial;
render_mode skip_vertex_transform;
// Loose stones over the yard's dirt (build/grass.gd), stood on the ground here as maps/grass.gdshader stands its blades, half sunk
// in it. They're all one or two shapes, but each is turned over its own way and squashed by its own amount, so no two look it.
#include "res://maps/haze.gdshaderinc"
#include "res://maps/sun.gdshaderinc"
#include "res://maps/stones.gdshaderinc"
uniform sampler2D stone : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D bumps : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
const float CLOSE = 46.0; // near enough to see its grain
varying vec3 at;
varying vec3 out_of;
varying vec3 grain; // on the stone, in metres
varying float above; // the ground, as a part of how big it is
varying float clouded;
varying flat vec3 colour;
varying flat vec2 ground; // how high the shade reaches, and how open it is

void vertex() {
	vec3 place = MODEL_MATRIX[3].xyz;
	vec2 on_map = (place.xz - middle) / bigger;
	vec2 uv;
	vec3 lie;
	vec4 bake;
	mat3 turn;
	float big = stone_at(MODEL_MATRIX, distance(place.xz, CAMERA_POSITION_WORLD.xz), turn, uv, lie, bake);
	float a = number(on_map + 1.3) * 6.283;
	float b = number(on_map + 4.9) * 6.283;
	mat3 over = mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, cos(a), sin(a)), vec3(0.0, -sin(a), cos(a))) * mat3(vec3(cos(b), sin(b), 0.0), vec3(-sin(b), cos(b), 0.0), vec3(0.0, 0.0, 1.0));
	vec3 squash = vec3(1.0, mix(0.50, 0.85, number(on_map + 6.1)), mix(0.72, 1.0, number(on_map + 8.3)));
	vec3 offset = turn * (over * VERTEX * squash) * big;
	out_of = normalize(turn * (over * NORMAL / squash));
	offset.y -= dot(lie.xz, offset.xz) / max(lie.y, 0.5); // it lies with the slope
	float sunk = mix(0.02, 0.14, number(on_map + 3.3)) * big;
	at = vec3(place.x, high_up(textureLod(heights, uv, 0.0).r) + sunk, place.z) + offset;
	above = (offset.y + dot(lie.xz, offset.xz) / max(lie.y, 0.5) + sunk) / max(big, 0.01);
	grain = offset + place * 0.37;
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	NORMAL = normalize(mat3(VIEW_MATRIX) * out_of);
	colour = mix(vec3(0.62, 0.55, 0.46), vec3(1.06, 1.0, 0.90), number(on_map + 2.2)) * mix(0.78, 1.12, number(on_map + 7.7));
	ground = vec2(high_up(bake.b), bake.a);
}

void fragment() {
	vec3 n = normalize(out_of);
	vec3 rock;
	if (VERTEX.z > -CLOSE) {
		vec3 w = pow(abs(n), vec3(4.0));
		w /= w.x + w.y + w.z;
		vec3 p = grain * 0.85;
		rock = texture(stone, p.zy).rgb * w.x + texture(stone, p.xz).rgb * w.y + texture(stone, p.xy).rgb * w.z;
		vec2 x = texture(bumps, p.zy).rg * 2.0 - 1.0;
		vec2 y = texture(bumps, p.xz).rg * 2.0 - 1.0;
		vec2 z = texture(bumps, p.xy).rg * 2.0 - 1.0;
		n = normalize(n + (vec3(0.0, x.y, x.x) * w.x + vec3(y.x, 0.0, y.y) * w.y + vec3(z.x, z.y, 0.0) * w.z) * 0.8);
	} else {
		rock = texture(stone, grain.xz * 0.85 + grain.y * 0.6).rgb;
	}
	rock = mix(vec3(dot(rock, vec3(0.33))), rock, 0.7) * colour;
	rock = mix(rock, vec3(0.19, 0.145, 0.10) * (0.5 + rock.g * 2.0), (1.0 - smoothstep(0.02, 0.20, above + (rock.g - 0.2) * 0.3)) * 0.75); // dirt round its foot
	ALBEDO = rock * mix(0.6, 1.0, ground.y) * mix(0.55, 1.0, smoothstep(0.0, 0.16, above));
	ROUGHNESS = 0.94;
	SPECULAR = 0.15;
	AO = ground.y;
	NORMAL = normalize(mat3(VIEW_MATRIX) * n);
	clouded = under_clouds(noise, at, TIME) * under_sun(at);
	FOG = haze(at, CAMERA_POSITION_WORLD, mist_patchy(texture(noise, mist_at(at, TIME)).r));
}

void light() { // as the ground's
	float shade = LIGHT_IS_DIRECTIONAL ? min(ATTENUATION, smoothstep(-1.2, 1.2, at.y + 0.4 - ground.x) * clouded) : ATTENUATION;
	float facing = dot(NORMAL, LIGHT);
	DIFFUSE_LIGHT += clamp(facing, 0.0, 1.0) * shade * LIGHT_COLOR / PI;
	if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += (0.6 - 0.4 * facing) * (1.0 - shade * clamp(facing, 0.0, 1.0)) * 0.16 * LIGHT_COLOR / PI;
	}
}
