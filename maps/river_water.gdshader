shader_type spatial;
render_mode ambient_light_disabled, depth_draw_never, shadows_disabled;
// The river (tools/build_canyon.gd makes what it goes by). It's clear at the edge and dark where it's deep, runs the way the
// river goes, foams along the banks, round rocks and where it's fast, and mirrors the sky and the cliffs. The cliffs are
// looked up in a small map of how high the land is, so nothing is drawn twice. Robots don't show in it, but they leave wakes
// and their hoverblades and thrusters ruffle it: RCArena tells it where they are.
#include "res://maps/haze.gdshaderinc"
#include "res://maps/sun.gdshaderinc"
#include "res://maps/waves.gdshaderinc"
uniform sampler2D noise : repeat_enable, filter_linear_mipmap_anisotropic; // tools/make_ground_noise.py
uniform sampler2D waves : repeat_enable, filter_linear_mipmap_anisotropic; // tools/make_waves.py
uniform sampler2D river : repeat_disable, filter_linear_mipmap; // how deep, how near a rock, and which way it runs, x and z
uniform sampler2D tops : repeat_disable, filter_linear_mipmap; // how high the land is, and how much of it's in the sun
uniform sampler2D photo : source_color, filter_linear_mipmap, repeat_enable; // the sky (maps/river_sky.gdshader)
uniform sampler2D baked : repeat_disable, filter_linear_mipmap; // the ground's: how high the shade reaches is in its blue
uniform sampler2D standing : repeat_disable, filter_linear, hint_default_white; // how far it is to anything built in it (build/foam.gd)
uniform vec2 middle;
uniform float size = 1024.0;
uniform float wave_time; // RCRiver.clock()
uniform int boat_count = 0;
uniform int blast_count = 0;
uniform vec4 blasts[32]; // where hoverblades and thrusters blow down on it: x, z, how hard, how wide (RCRiver.BLASTS)
uniform vec4 boats[16]; // each robot in the water: where it is, x and z, and how it's moving, x and z (RCRiver.BOATS)
uniform vec4 boat_sizes[16]; // and half how wide it is, how hard it's blowing on the water, and how much of it is under
uniform int ripple_count = 0;
uniform vec4 ripples[32]; // where shots went into it: x, z, how many seconds ago, and how big (RCRiver.ripple)

const float SPEED = 0.95; // metres a second, where it's fastest
const float ROUND = 3.6; // seconds the ripples are carried along before they start again
uniform vec3 ambient = vec3(0.332, 0.389, 0.456); // and its ambient light: RCArena.DAY

varying vec3 at;
varying float sunlit;

// What hoverblades and thrusters do to it: a dent under each, a lip round it, and rings racing outward. How high, and how
// it slopes along x and z.
vec3 blown(vec2 p, float t) {
	vec3 sum = vec3(0.0);
	for (int i = 0; i < blast_count; i++) {
		vec2 rel = p - blasts[i].xy;
		float r = length(rel);
		float wide = blasts[i].w;
		if (r > wide * 9.0) {
			continue;
		}
		float hard = blasts[i].z;
		float dent = exp(-r * r / (wide * wide));
		float lip_at = r - wide * 1.7;
		float lip = exp(-lip_at * lip_at / (wide * wide * 0.5));
		float fading = exp(-r / (wide * 3.0));
		float ring = sin(r * 2.4 - t * 12.0);
		float height = hard * (-0.45 * dent + 0.18 * lip + 0.16 * ring * fading);
		float rising = hard * (0.9 * r / (wide * wide) * dent - 0.72 * lip_at / (wide * wide) * lip
			+ 0.16 * fading * (2.4 * cos(r * 2.4 - t * 12.0) - ring / (wide * 3.0)));
		sum += vec3(height, rising * rel / max(r, 0.05));
	}
	return sum;
}

// The ripples spreading from where shots went in: how high, how it slopes along x and z, and how much foam there is.
vec4 rippled(vec2 p) {
	vec4 sum = vec4(0.0);
	for (int i = 0; i < ripple_count; i++) {
		vec2 rel = p - ripples[i].xy;
		float age = ripples[i].z;
		float big = sqrt(ripples[i].w);
		float front = (2.6 + 1.3 * big) * age + 0.3 * big; // how far the first has got
		float far_off = dot(rel, rel);
		if (far_off > (front + 1.5) * (front + 1.5)) {
			continue;
		}
		float r = sqrt(far_off);
		float k = TAU / (0.75 + 0.45 * big);
		float left = 1.0 - age / (1.6 + 1.1 * big); // as RCRiver.ripple_life
		float strong = max(left, 0.0) * min(big, 1.8) / (1.0 + front * 0.09);
		float band = smoothstep(front + 0.8, front - 0.6, r) * mix(1.0, smoothstep(0.0, front, r), min(age, 1.0)); // it calms from the middle
		float turn = k * (r - front);
		sum.x += 0.075 * strong * band * sin(turn);
		sum.yz += 0.42 * strong * band * cos(turn) * rel / max(r, 0.1);
		float white = exp(-far_off / (big * big * (0.5 + age * 1.5))) * max(1.0 - age * 0.9, 0.0) * 1.2; // churned up where it went in
		sum.w = max(sum.w, max(white, band * strong * smoothstep(0.55, 1.0, sin(turn)) * 0.42));
	}
	return sum;
}

// How far off anything standing in it is, in metres: less than 0 is inside.
float off_solid(vec2 p) {
	return texture(standing, (p - middle) / bigger / size + 0.5).r * 5.0 - 1.0;
}

void vertex() { // the waves lift and lower it, near enough to see them
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float lift = (waves_at(at.xz, wave_time).x + blown(at.xz, wave_time).x + rippled(at.xz).x) * (1.0 - smoothstep(150.0, 400.0, distance(at.xz, CAMERA_POSITION_WORLD.xz)));
	VERTEX.y += lift;
	at.y += lift;
}

void fragment() {
	vec2 on_map = ((at.xz - middle) / bigger + size * 0.5 + 0.5) / size;
	vec4 here = texture(river, on_map);
	vec2 past_edge = max(abs(on_map - 0.5) - 0.497, 0.0); // past the map's edge it's deep, and runs south: its banks hide the rest
	here = mix(here, vec4(0.62, 0.0, 0.5, 0.75), smoothstep(0.0, 0.003, max(past_edge.x, past_edge.y)));
	float deep = (here.r * 8.0 - 1.0) * bigger + (at.y - MIST_FROM); // metres (tools/build_canyon.gd's RIVER_DEPTHS), with the wave here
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
	vec4 swell = texture(waves, at.xz * 0.021 + TIME * vec2(0.002, 0.0035)) * 2.0 - 1.0; // and what the wind does
	float rough = 0.35 + 0.65 * length(run);
	vec2 slope = (lean.rg * 0.19 + lean.ba * 0.14) * rough + swell.ba * 0.07 + swell.rg * 0.04;

	// Robots' wakes: a V spreading behind each at about 20 degrees, white water down its middle, and rings where it's
	// blown on or bobbing.
	float churn = 0.0;
	for (int i = 0; i < boat_count; i++) {
		vec2 rel = at.xz - boats[i].xy;
		float far_off = dot(rel, rel);
		if (far_off > 4900.0) {
			continue;
		}
		vec4 more = boat_sizes[i];
		float wide = more.x;
		vec2 moving = boats[i].zw;
		float speed = length(moving);
		float r = sqrt(far_off);
		if (speed > 0.4 && more.z > 0.0) {
			vec2 ahead = moving / speed;
			vec2 across = vec2(-ahead.y, ahead.x);
			float along = dot(rel, ahead);
			float aside = dot(rel, across);
			float behind = max(-along, 0.0);
			float strong = min(speed / 5.0, 1.0) * exp(-behind / (5.0 + speed * 2.5)) * smoothstep(wide, -wide * 0.5, along);
			float arm = abs(aside) - wide - behind * 0.36;
			float spread = 0.5 + behind * 0.06;
			float ridge = exp(-arm * arm / spread);
			vec2 outward = across * sign(aside) + ahead * 0.36;
			slope += outward * (-2.0 * arm / spread) * ridge * (1.0 + 0.6 * sin(behind * 2.2 - TIME * 2.0)) * 0.22 * strong;
			float trail = exp(-aside * aside / (wide * wide + 0.5)) * strong;
			churn = max(churn, max(trail * 0.85, ridge * strong * 0.45));
			slope += (lean.rg - lean.ba) * trail * 0.5;
			churn = max(churn, exp(-max(r - wide, 0.0) * 1.5) * min(speed / 3.0, 1.0) * 0.8); // round its bow
		}
		float rings = more.y + (more.z > 0.0 ? 0.25 : 0.0);
		if (rings > 0.0) {
			float wave = sin(r * 2.6 - TIME * (more.y > 0.0 ? 9.0 : 3.0)) * exp(-max(r - wide, 0.0) / (1.5 + wide * 0.5));
			slope += rel / max(r, 0.1) * wave * 0.55 * rings;
			churn = max(churn, exp(-r * r / (wide * wide * 2.0 + 4.0)) * min(more.y * 1.3, 1.0));
		}
	}

	slope *= smoothstep(-0.1, 0.5, deep) * 0.7 + 0.3;
	vec3 blowing = blown(at.xz, wave_time);
	slope += (waves_at(at.xz, wave_time).yz + blowing.yz) * (1.0 - smoothstep(150.0, 400.0, away));
	churn = max(churn, min(length(blowing.yz) * 1.2, 1.0));
	vec4 spreading = rippled(at.xz);
	slope += spreading.yz;
	churn = max(churn, spreading.w);
	slope /= 1.0 + away * 0.014; // or it glitters from far off
	vec3 n = normalize(vec3(-slope.x, 1.0, -slope.y));

	// What it mirrors: the sky, unless there's land in the way.
	float facing = max(dot(n, way), 0.0);
	float mirror = 0.02 + 0.62 * pow(1.0 - facing, 5.0);
	vec3 to = reflect(-way, n);
	to.y = abs(to.y) + 0.01;
	vec3 seen = vec3(0.0);
	float open = 1.0;
	float far = 5.0;
	for (int i = 0; i < 6; i++) {
		vec3 spot = at + to * far;
		vec2 land = textureLod(tops, ((spot.xz - middle) / bigger + size * 0.5 + 0.5) / size, float(i) * 0.4).rg;
		float hit = smoothstep(-1.0, 2.0 + far * 0.05, high_up(land.r) - spot.y) * open;
		seen += hit * mix(mix(vec3(0.045, 0.050, 0.052), vec3(0.150, 0.138, 0.115), land.g), HAZE_COLOR, 1.0 - exp(-far * 0.0012));
		open -= hit;
		far *= 1.9;
	}
	seen += photo_sky(photo, to, 3.0) * open;

	// The water itself. The further you look through it, the less of the bed shows.
	float through = max(deep, 0.0) / sqrt(1.0 - (1.0 - way.y * way.y) * 0.565); // light bends down as it goes in, so even a low look goes in steeply
	float murky = 1.0 - exp(-through * 0.15) * 0.96; // clear enough to see what's under, and the bed where it's shallow
	vec3 body = mix(vec3(0.060, 0.078, 0.052), vec3(0.012, 0.036, 0.036), smoothstep(0.3, 4.0, deep));

	// Foam, in a net that's carried along too.
	vec4 net = mix(texture(noise, first_at * 0.060), texture(noise, second_at * 0.060), second);
	float lace = (1.0 - smoothstep(0.0, 0.55, net.b)) * 0.6 + net.r * 0.4;
	float ragged = net.r - 0.5;
	float slow = texture(noise, at.xz * 0.013).g * 6.2832;
	float foamy = here.g * (0.45 + 0.5 * length(run));
	// The shore: white right at the edge, thinning out over the shallows, with lines of it that roll in.
	foamy = max(foamy, (1.0 - smoothstep(0.05, 0.42, deep + ragged * 0.25)) * 1.3);
	foamy = max(foamy, (1.0 - smoothstep(0.2, 1.5, deep + ragged * 0.6)) * 0.98);
	float rolling = smoothstep(0.55, 1.0, sin(deep * 7.5 + wave_time * 0.6 + slow * 2.0));
	foamy = max(foamy, rolling * (1.0 - smoothstep(0.7, 2.2, deep)) * 0.95);
	// Round whatever stands in it, slapping up and down, and trailing off down the river from it.
	float slap = sin(wave_time * 1.1 + slow * 3.0) * 0.12 + ragged * 0.6;
	float off = off_solid(at.xz);
	foamy = max(foamy, (1.0 - smoothstep(0.15, 0.95, off + slap * 0.6)) * 1.3);
	foamy = max(foamy, (1.0 - smoothstep(0.6, 2.9, off + slap)) * 1.0);
	if (length(run) > 0.05) {
		vec2 down = normalize(run);
		float trail = max(1.0 - smoothstep(-0.3, 0.9, off_solid(at.xz - down * 2.5) + slap), (1.0 - smoothstep(-0.6, 0.6, off_solid(at.xz - down * 5.0) + slap)) * 0.75);
		foamy = max(foamy, trail * (0.72 + 0.25 * length(run)));
	}
	foamy = max(foamy, smoothstep(0.60, 1.0, length(run)) * 0.55);
	foamy = max(foamy, churn);
	float foam = smoothstep(1.0 - foamy, 1.35 - foamy, lace) * smoothstep(-0.12, 0.02, deep) * (1.0 - smoothstep(150.0, 400.0, away) * 0.6);

	// All of it over the bed: what isn't mirrored or murky is see-through.
	float solid = 1.0 - (1.0 - murky) * (1.0 - mirror);
	vec3 lit = body * murky * (1.0 - mirror) / solid;
	vec3 glow = seen * mirror / solid;
	float all_of_it = mix(solid, 1.0, foam);
	lit = mix(lit * solid, vec3(0.50, 0.52, 0.50), foam) / all_of_it;
	glow *= solid * (1.0 - foam) / all_of_it;
	ALBEDO = lit;
	EMISSION = glow + lit * ambient;
	ALPHA = all_of_it * smoothstep(-0.10, 0.06, deep);
	ROUGHNESS = 0.1 + foam * 0.8;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	FOG = haze(at, CAMERA_POSITION_WORLD, mist_patchy(texture(noise, mist_at(at, TIME)).r));
	sunlit = smoothstep(-1.2, 1.2, at.y + 0.4 - high_up(texture(baked, on_map).b)) * under_clouds(noise, at, TIME) * under_sun(at);
}

void light() {
	float shade = LIGHT_IS_DIRECTIONAL ? min(ATTENUATION, sunlit) : ATTENUATION;
	DIFFUSE_LIGHT += max(dot(NORMAL, LIGHT), 0.0) * shade * LIGHT_COLOR / PI;
	float glint = pow(max(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0), 1200.0) * step(ROUGHNESS, 0.5);
	SPECULAR_LIGHT += glint * shade * LIGHT_COLOR * 0.2; // the sun's behind thin cloud
}
