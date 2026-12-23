shader_type spatial;
// What a plasma shell leaves behind it: a ribbon through where it's been, always turned to face you. White hot close behind the shell, then
// torn up and blown wider as it cools, with lightning running along it. Its mesh only numbers its corners (build/plasma_ball.gd): x is
// which place it's at, and y which side.
render_mode unshaded, blend_premul_alpha, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled; // haze would show as a pale box
#include "res://build/plasma.gdshaderinc"

uniform vec3 color = vec3(0.3, 0.45, 1.0);
uniform vec4 places[32]; // in the world, newest first, and how far it had come by then, in metres
uniform float ages[32]; // 0, just there, to 1, gone
uniform int count = 0;
uniform float own = 0.0;

varying float age;
varying float run;
varying float side;
varying float wide;
varying float swell;
varying float bolts; // and its lightning, which would only be a scribble
varying float thin; // looked along, it piles up on itself: this is how much to take off for that

void vertex() {
	int i = clamp(int(VERTEX.x + 0.5), 0, max(count - 1, 0));
	vec3 at = places[i].xyz;
	vec3 way = places[max(i - 1, 0)].xyz - places[min(i + 1, max(count - 1, 0))].xyz;
	vec3 across = cross(way, CAMERA_POSITION_WORLD - at);
	float broadside = length(across) / max(length(way) * length(CAMERA_POSITION_WORLD - at), 0.0001); // 0 is straight along it
	thin = mix(0.55, 1.0, smoothstep(0.0, 0.25, broadside)) * from_afar(length(CAMERA_POSITION_WORLD - at));
	across = length(across) > 0.0001 ? normalize(across) : vec3(0.0);
	age = ages[i];
	run = places[i].w;
	side = VERTEX.y;
	wide = mix(0.62, 1.25, sqrt(age));
	swell = swollen(length(CAMERA_POSITION_WORLD - at));
	bolts = mix(0.25, 1.0, smoothstep(0.03, 0.40, broadside));
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(at + across * side * wide * swell * step(2.0, float(count)), 1.0);
}

void fragment() {
	float v = side * wide; // metres from the middle
	float left = clamp(1.0 - age, 0.0, 1.0); // smoothed edges can go a little past either end
	float old = 1.0 - left;
	float t = TIME * 1.7 + own * 19.0;
	float torn = texture(noise_map, vec2(run * 0.085 + t * 0.5, v * 0.33 + own * 5.0)).r;
	float fine = texture(noise_map, vec2(run * 0.21 - t * 0.8, v * 0.62 + own * 3.0)).g;
	float wander = (texture(noise_map, vec2(run * 0.05, own + t * 0.12)).r - 0.5) * 0.9 * old;

	float body = exp(-squared((v - wander) / mix(0.20, 0.46, old)));
	float rag = smoothstep(old * 0.55, old * 0.55 + 0.32, torn * 0.6 + fine * 0.65); // eaten away as it goes
	float smoke = body * rag * left;
	float core = exp(-squared((v - wander * 0.6) / mix(0.15, 0.09, old))) * left * sqrt(left);

	float light = 0.0;
	for (int i = 0; i < 3; i++) {
		float beat = floor(TIME * 26.0 + float(i) * 0.37);
		vec2 seed = vec2(mod(beat, 512.0), own * 53.0 + float(i) * 7.3);
		float a = run * 1.7;
		float b = run * 5.3;
		float bend = mix(random(seed + floor(a)), random(seed + floor(a) + 1.0), fract(a)) - 0.5;
		bend += (mix(random(seed + 31.0 + floor(b)), random(seed + 32.0 + floor(b)), fract(b)) - 0.5) * 0.45;
		float off = abs(v - bend * mix(0.55, 1.5, old));
		float on = step(0.42, random(seed + floor(run * 0.30) * 3.3)); // in stretches
		light += (exp(-off * off / 0.0011) + 0.07 * exp(-off * 13.0)) * on;
	}
	light *= bolts;
	vec3 made = heated(color, smoke * 0.5) * smoke * 0.30;
	made += heated(color, 0.30 + core * 0.62) * core * 0.50;
	made += heated(color, 0.72) * light * left * 0.9;
	float fade = smoothstep(1.0, 0.72, abs(side)) * smoothstep(0.0, 0.10, left) * thin;
	ALBEDO = made * fade;
	// It hides a little of what's behind it, as only adding light wouldn't show against a pale sky.
	ALPHA = clamp(smoke * 1.3 + core * 1.1 + light * left * 0.35, 0.0, 0.92) * fade;
}
