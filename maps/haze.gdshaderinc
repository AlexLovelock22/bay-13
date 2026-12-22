// The air over the river map: a pale haze that builds up the further you look, so the other side of the map is faded and
// the mountains round it fade back range by range, and mist that lies on the river and thins out upwards.
// What's drawn with it writes FOG = haze(...). Everything else, such as robots, only gets the haze: build/drive.gd's fog,
// Godot's exponential fog with the same thickness and colour.

uniform float veil = 0.0; // how much of the sky there's thin, bright cloud over, on this map: RCArena.DAY
#define HAZE_COLOR mix(vec3(0.392, 0.491, 0.604), vec3(0.640, 0.690, 0.740), veil) // drive.gd's HAZE and VEILED, as light
const float HAZE_THICK = 0.00042; // per metre: 30% of the way to the haze's colour across the map, 72% at 3 km
const float MIST_THICK = 0.0016; // the same, down at the water
const float MIST_HEIGHT = 9.0; // metres up to where it's a third of that
const float MIST_FROM = 17.0; // RCRiver.WATER

uniform float thick = 1.0; // how much of all that there is on this map: RCArena.DAY

// Looking from eye to at, both in the world. Patchy is about 1, and more where the mist's thicker.
vec4 haze(vec3 at, vec3 eye, float patchy) {
	float a = max(eye.y - MIST_FROM, 0.0) / MIST_HEIGHT;
	float b = max(at.y - MIST_FROM, 0.0) / MIST_HEIGHT;
	float mist = abs(b - a) < 0.01 ? exp(-a) : (exp(-a) - exp(-b)) / (b - a); // on average, all the way there
	float away = distance(at, eye) * thick;
	float hazy = 1.0 - exp(-away * HAZE_THICK);
	return vec4(HAZE_COLOR, 1.0 - (1.0 - hazy) * exp(-away * MIST_THICK * mist * patchy));
}

const vec3 SKY_TOP = vec3(0.107, 0.214, 0.393); // the sky straight up (maps/river_sky.gdshader), as light

// The sky's colour that far up: up is 0 at the horizon and 1 straight up.
vec3 sky_colour(float up) {
	float c = asin(clamp(up, 0.0, 1.0)) / (PI * 0.5);
	return mix(HAZE_COLOR, SKY_TOP, 1.0 - pow(1.0 - c, 6.67));
}

const vec3 TO_SUN = vec3(0.3346, 0.7431, -0.5795); // RCArena.SUN, the way to it

// The sky photo (maps/textures/sky.webp, see maps/river_sky.gdshader) that way, turned so its sun is where ours is.
// Blurrier with more lod.
const float PHOTO_SUN = 0.5947; // across the photo, where its sun is (48 degrees up, as ours is)
const float PHOTO_DOWN = 0.52013; // how far down the whole photo the cut-off part goes
const float PHOTO_BRIGHTNESS = 4.0; // it's stored at a quarter of its brightness, so bright cloud edges keep their colour

vec3 photo_sky(sampler2D photo, vec3 way, float lod) {
	float around = atan(way.x, -way.z) - atan(TO_SUN.x, -TO_SUN.z);
	vec2 uv = vec2(fract(around / TAU + PHOTO_SUN), min(acos(clamp(way.y, -1.0, 1.0)) / PI / PHOTO_DOWN, 0.999));
	vec3 colour = textureLod(photo, uv, lod).rgb * PHOTO_BRIGHTNESS;
	if (veil > 0.0) { // all but the thickest cloud goes to a pale glow, the blue only a tint in it
		float blue = clamp((colour.b - colour.r) / max(colour.b, 0.01) * 1.5, 0.0, 1.0);
		float bright = dot(colour, vec3(0.33));
		vec3 cloud = mix(vec3(0.74, 0.77, 0.81), vec3(1.70, 1.66, 1.58), smoothstep(0.25, 1.1, bright));
		vec3 pale = mix(cloud, vec3(0.66, 0.84, 1.06) * mix(1.12, 0.92, clamp(way.y, 0.0, 1.0)), blue);
		pale += vec3(1.0, 0.93, 0.82) * pow(max(dot(way, TO_SUN), 0.0), 10.0) * 0.7;
		colour = mix(colour, pale, veil);
	}
	return mix(HAZE_COLOR, colour, smoothstep(-0.01, mix(0.03, 0.16, veil), way.y));
}

// The clouds that shade the ground (they're not the photo's, which can't be seen to drift over; the ground, rocks and water are shaded by them). They're a layer from
// CLOUD_BASE to CLOUD_TOP metres up, blown along by the wind.
const float CLOUD_BASE = 1400.0;
const float CLOUD_TOP = 1800.0;
const float CLOUD_SIZE = 9000.0; // metres across the noise picture, as clouds
const vec2 WIND = vec2(7.0, 3.0); // m/s
uniform float cloud_dark = 0.7; // how much of the sun the thickest take: RCArena.DAY

// How tall the cloud is there, as a share of the layer: 0 is clear sky. Blurrier further off (lod).
float cloud_height(sampler2D noise, vec2 xz, float time, float lod) {
	vec2 q = (xz + WIND * time) / CLOUD_SIZE;
	float shape = textureLod(noise, q, lod).r * 0.8 + textureLod(noise, q * 3.7 + 0.31, lod).r * 0.3;
	return smoothstep(0.55, 1.0, shape);
}

// How thick the cloud is at a point in the layer, up from 0 at its base to 1 at its top: flat underneath, heaped on top.
float cloud_at(sampler2D noise, vec2 xz, float up, float time, float lod) {
	return clamp((cloud_height(noise, xz, time, lod) * 1.1 - up) * 2.0, 0.0, 1.0);
}

// How much of the sun gets through the clouds to there, 0 to 1.
float under_clouds(sampler2D noise, vec3 at, float time) {
	vec3 up_there = at + TO_SUN * ((CLOUD_BASE - at.y) / TO_SUN.y);
	return 1.0 - smoothstep(0.0, 0.25, cloud_height(noise, up_there.xz, time, 1.0)) * cloud_dark;
}

// It drifts by in banks. This is where to look them up in the noise picture's red.
vec2 mist_at(vec3 at, float time) {
	return at.xz * 0.0047 + time * vec2(0.0016, 0.0007);
}

float mist_patchy(float cloud) {
	return 0.35 + 1.3 * cloud;
}
