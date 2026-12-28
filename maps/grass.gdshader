shader_type spatial;
render_mode skip_vertex_transform, cull_disabled;
// The carpet of grass over the yard (build/grass.gd): real blades, stood on the ground here, by its heights. It only grows where
// maps/canyon.gdshader paints grass, in the same colour and the same light, so the two run into each other. Taller and thicker in
// some places than others, short along the edges of what's bare, with flowers here and there, and gusts run over it.
#include "res://maps/haze.gdshaderinc"
#include "res://maps/sun.gdshaderinc"
#include "res://maps/wash.gdshaderinc"
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D heights : repeat_disable, filter_linear;
uniform sampler2D cover : repeat_disable, filter_linear_mipmap; // these four are the ground's own
uniform sampler2D baked : repeat_disable, filter_linear_mipmap;
uniform sampler2D kinds : repeat_disable, filter_linear_mipmap;
uniform sampler2D patterns : repeat_disable, filter_linear_mipmap;
#include "res://maps/yard_look.gdshaderinc"
uniform vec2 middle;
uniform float size = 1024.0;
uniform vec2 comes = vec2(-2.0, -1.0); // how far off it starts to show, and all of it does
uniform vec2 goes = vec2(50.0, 60.0); // and how far off it starts to go, and it's gone
varying vec3 at;
varying vec3 out_of;
varying float high;
varying float clouded;
varying flat vec3 colour;
varying flat vec3 head;
varying flat vec2 ground; // how high the shade reaches, and how open it is

float number(vec2 of) {
	return fract(sin(dot(of, vec2(12.99, 78.23))) * 437.58);
}

void vertex() {
	vec3 place = MODEL_MATRIX[3].xyz;
	vec2 on_map = (place.xz - middle) / bigger; // from the middle: smaller numbers, so they stay exact
	float own = number(on_map);
	vec2 uv = (on_map + size * 0.5 + 0.5) / size;
	vec4 worn = textureLod(cover, uv, 0.0);
	worn.r = min(worn.r * bare_lots, 1.0);
	vec4 kind = textureLod(kinds, uv, 0.0);
	vec4 pattern = textureLod(patterns, uv, 0.0);
	vec4 bake = textureLod(baked, uv, 0.0);

	// Where the ground has grass, worked out as it does. tools/scatter.gd has the same, to leave out what never shows.
	float tufts = (pattern.b - 0.5) * 0.55 + (pattern.a - 0.5) * 0.25;
	float rock = max(kind.r, 1.0 - smoothstep(0.62, 0.84, kind.a));
	float off = worn.b * 12.0 + tufts * 3.6;
	float track = (1.0 - smoothstep(3.0, 7.5, off)) * worn.a;
	float bare = max(worn.r, track);
	bare = clamp(bare + tufts * (1.6 - track) * bare * (1.5 - bare), 0.0, 1.0);
	float grows = (1.0 - smoothstep(0.30, 1.0, bare)) * (1.0 - smoothstep(0.15, 0.5, rock)) * (1.0 - smoothstep(0.25, 0.6, worn.g)) * (1.0 - smoothstep(0.1, 0.4, kind.g)) * smoothstep(0.3, 0.9, kind.b);

	float away = distance(place.xz, CAMERA_POSITION_WORLD.xz);
	float shown = smoothstep(comes.x, comes.y, away) * (1.0 - smoothstep(goes.x, goes.y, away));
	float whole = clamp(min(grows, shown) * 1.7 - own * 0.7, 0.0, 1.0); // they go one by one, not all at once
	float meadow = smoothstep(0.30, 0.72, pattern.b * 0.65 + pattern.a * 0.35);
	float tall = mix(0.34, 0.66, meadow) * mix(0.65, 1.30, number(on_map + 3.7)) * mix(0.45, 1.0, grows) * whole * grass_height;

	high = UV.y;
	vec3 offset = mat3(MODEL_MATRIX) * VERTEX * vec3(whole, tall, whole);
	float gust = textureLod(noise, place.xz * 0.006 - TIME * vec2(0.022, 0.009), 1.0).r;
	float sway = high * high * tall * (0.06 + 0.30 * smoothstep(0.35, 0.8, gust));
	offset.xz += vec2(0.92, 0.38) * sway + vec2(sin(TIME * 2.1 + on_map.x * 0.7 + UV.x * 6.0), cos(TIME * 1.7 + on_map.y * 0.8 + UV.x * 6.0)) * sway * 0.35;
	vec2 blown = washed(place.xz, TIME);
	float hard = length(blown);
	if (hard > 0.01) { // it bends over from its foot
		float over = min(hard * 1.35, 1.45) * (0.35 + 0.65 * high);
		offset.xz += blown / hard * offset.y * sin(over);
		offset.y *= cos(over);
	}
	vec3 lie = normalize(vec3(bake.r, sqrt(max(1.0 - dot(bake.rg, bake.rg), 0.0025)), bake.g));
	at = vec3(place.x + offset.x, high_up(textureLod(heights, uv, 0.0).r) - 0.06, place.z + offset.z);
	at.y += offset.y - dot(lie.xz, offset.xz) / max(lie.y, 0.5) * (1.0 - high); // its foot follows the slope
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	out_of = normalize(lie + normalize(mat3(MODEL_MATRIX) * NORMAL) * 0.35 + vec3(blown.x, 0.0, blown.y) * 0.4);
	NORMAL = normalize(mat3(VIEW_MATRIX) * out_of);

	float dry = smoothstep(0.10, 1.0, 0.02 + pattern.g * 0.84); // as the ground's, with `lush`
	colour = vec3(0.302, 0.290, 0.189) * mix(vec3(0.250, 0.270, 0.205), vec3(0.355, 0.330, 0.270), dry);
	colour = grass_tint(colour) * (0.87 + pattern.b * 0.14 + pattern.a * 0.12) * mix(0.55, 1.0, bake.a);
	colour *= mix(0.78, 1.24, fract(own * 9.1 + UV.x * 3.3));
	colour *= 1.0 + 0.30 * min(hard, 1.0); // its pale side shows
	colour = mix(colour, colour * vec3(1.50, 1.32, 1.10), step(0.70, fract(own * 5.3 + UV.x * 7.7))); // a dead blade among them
	float flowers = smoothstep(0.64, 0.76, textureLod(noise, on_map * 0.017 + 0.41, 0.0).r) * step(1.0 - 0.12 * flowers_lots, fract(own * 3.1 + UV.x * 5.9));
	head = mix(colour * 1.5, own > 0.4 ? vec3(0.30, 0.285, 0.22) : vec3(0.27, 0.20, 0.075), flowers);
	ground = vec2(high_up(bake.b), bake.a);
}

void fragment() {
	ALBEDO = mix(colour * mix(0.42, 1.25, high), head, smoothstep(0.55, 0.9, high));
	ROUGHNESS = 0.85;
	SPECULAR = 0.15;
	AO = ground.y * mix(0.6, 1.0, high);
	NORMAL = normalize(mat3(VIEW_MATRIX) * out_of); // the same from behind
	clouded = under_clouds(noise, at, TIME) * under_sun(at);
	FOG = haze(at, CAMERA_POSITION_WORLD, mist_patchy(texture(noise, mist_at(at, TIME)).r));
}

void light() { // as the ground's, and some of the sun comes through the blades
	float shade = LIGHT_IS_DIRECTIONAL ? min(ATTENUATION, smoothstep(-1.2, 1.2, at.y + 0.4 - ground.x) * clouded) : ATTENUATION;
	float facing = dot(NORMAL, LIGHT);
	float through = pow(clamp(dot(-LIGHT, VIEW), 0.0, 1.0), 3.0) * high * 0.6; // looking towards it
	DIFFUSE_LIGHT += (clamp(facing, 0.0, 1.0) + through) * shade * LIGHT_COLOR / PI;
	if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += (0.6 - 0.4 * facing) * (1.0 - shade * clamp(facing, 0.0, 1.0)) * 0.16 * LIGHT_COLOR / PI;
	}
}
