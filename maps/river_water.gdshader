shader_type spatial;
render_mode ambient_light_disabled, depth_draw_never, shadows_disabled;
// The river (tools/build_canyon.gd makes what it goes by). It's clear at the edge and dark where it's deep, runs the way the
// river goes, foams along the banks, round rocks and where it's fast, and mirrors the sky and the cliffs. The cliffs are
// looked up in a small map of how high the land is, so nothing is drawn twice. Robots don't show in it.
#include "res://maps/haze.gdshaderinc"
uniform sampler2D noise : repeat_enable, filter_linear_mipmap_anisotropic; // tools/make_ground_noise.py
uniform sampler2D waves : repeat_enable, filter_linear_mipmap_anisotropic; // tools/make_waves.py
uniform sampler2D river : repeat_disable, filter_linear_mipmap; // how deep, how near a rock, and which way it runs, x and z
uniform sampler2D tops : repeat_disable, filter_linear_mipmap; // how high the land is, and how much of it's in the sun
uniform sampler2D baked : repeat_disable, filter_linear_mipmap; // the ground's: how high the shade reaches is in its blue
uniform vec2 middle;
uniform float size = 1024.0;

const float SPEED = 1.6; // metres a second, where it's fastest
const float ROUND = 2.4; // seconds the ripples are carried along before they start again
const vec3 AMBIENT = vec3(0.332, 0.389, 0.456); // and its ambient light

varying vec3 at;
varying float sunlit;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 on_map = (at.xz - middle + size * 0.5 + 0.5) / size;
	vec4 here = texture(river, on_map);
	float deep = here.r * 4.0 - 1.0; // metres
	vec2 run = here.ba * 2.0 - 1.0;
	run *= smoothstep(0.02, 0.06, length(run)); // 0.5 isn't quite nothing
	vec3 way = CAMERA_POSITION_WORLD - at;
	float away = length(way);
	way /= away;

	// The ripples are carried along twice over, half a turn apart, and each is faded out when it starts again.
	float turns = TIME / ROUND + texture(noise, at.xz * 0.004).g * 2.0; // not everywhere at once
	vec2 turn = fract(vec2(turns, turns + 0.5));
	float second = abs(turn.x * 2.0 - 1.0);
	vec2 first_at = at.xz - run * SPEED * ROUND * (turn.x - 0.5);
	vec2 second_at = at.xz - run * SPEED * ROUND * (turn.y - 0.5) + 37.0;
	vec4 lean = mix(texture(waves, first_at * 0.085), texture(waves, second_at * 0.085), second) * 2.0 - 1.0;
	vec4 swell = texture(waves, at.xz * 0.021 + TIME * vec2(0.004, 0.007)) * 2.0 - 1.0; // and what the wind does
	float rough = 0.35 + 0.65 * length(run);
	vec2 slope = (lean.rg * 0.30 + lean.ba * 0.22) * rough + swell.ba * 0.10 + swell.rg * 0.06;
	slope *= smoothstep(-0.1, 0.5, deep) * 0.7 + 0.3;
	slope /= 1.0 + away * 0.014; // or it glitters from far off
	vec3 n = normalize(vec3(-slope.x, 1.0, -slope.y));

	// What it mirrors: the sky, unless there's land in the way.
	float facing = max(dot(n, way), 0.0);
	float mirror = 0.02 + 0.98 * pow(1.0 - facing, 5.0);
	vec3 to = reflect(-way, n);
	to.y = abs(to.y) + 0.01;
	vec3 seen = vec3(0.0);
	float open = 1.0;
	float far = 5.0;
	for (int i = 0; i < 6; i++) {
		vec3 spot = at + to * far;
		vec2 land = textureLod(tops, (spot.xz - middle + size * 0.5 + 0.5) / size, float(i) * 0.4).rg;
		float hit = smoothstep(-1.0, 2.0 + far * 0.05, land.r - spot.y) * open;
		seen += hit * mix(mix(vec3(0.045, 0.050, 0.052), vec3(0.150, 0.138, 0.115), land.g), HAZE_COLOR, 1.0 - exp(-far * 0.0012));
		open -= hit;
		far *= 1.9;
	}
	seen += sky(to.y) * open;

	// The water itself. The further you look through it, the less of the bed shows.
	float through = max(deep, 0.0) / max(way.y, 0.25);
	float murky = 1.0 - exp(-through * 1.0);
	vec3 body = mix(vec3(0.060, 0.078, 0.052), vec3(0.012, 0.036, 0.036), smoothstep(0.2, 1.9, deep));

	// Foam, in a net that's carried along too.
	vec4 net = mix(texture(noise, first_at * 0.060), texture(noise, second_at * 0.060), second);
	float lace = (1.0 - smoothstep(0.0, 0.55, net.b)) * 0.6 + net.r * 0.4;
	float lapping = 0.05 * sin(TIME * 1.3 + net.g * 9.0);
	float foamy = max((1.0 - smoothstep(0.0, 0.40, deep + lapping)) * 0.75, here.g * (0.35 + 0.5 * length(run)));
	foamy = max(foamy, smoothstep(0.60, 1.0, length(run)) * 0.55);
	float foam = smoothstep(1.0 - foamy, 1.35 - foamy, lace) * smoothstep(-0.12, 0.02, deep) * (1.0 - smoothstep(150.0, 400.0, away) * 0.6);

	// All of it over the bed: what isn't mirrored or murky is see-through.
	float solid = 1.0 - (1.0 - murky) * (1.0 - mirror);
	vec3 lit = body * murky * (1.0 - mirror) / solid;
	vec3 glow = seen * mirror / solid;
	float all_of_it = mix(solid, 1.0, foam);
	lit = mix(lit * solid, vec3(0.50, 0.52, 0.50), foam) / all_of_it;
	glow *= solid * (1.0 - foam) / all_of_it;
	ALBEDO = lit;
	EMISSION = glow + lit * AMBIENT;
	ALPHA = all_of_it * smoothstep(-0.10, 0.06, deep);
	ROUGHNESS = 0.1 + foam * 0.8;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	FOG = haze(at, CAMERA_POSITION_WORLD, mist_patchy(texture(noise, mist_at(at, TIME)).r));
	sunlit = smoothstep(-1.2, 1.2, at.y + 0.4 - texture(baked, on_map).b);
}

void light() {
	float shade = LIGHT_IS_DIRECTIONAL ? min(ATTENUATION, sunlit) : ATTENUATION;
	DIFFUSE_LIGHT += max(dot(NORMAL, LIGHT), 0.0) * shade * LIGHT_COLOR / PI;
	float glint = pow(max(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0), 1200.0) * step(ROUGHNESS, 0.5);
	SPECULAR_LIGHT += glint * shade * LIGHT_COLOR * 0.2; // the sun's behind thin cloud
}
