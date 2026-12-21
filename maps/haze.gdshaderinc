// The air over the river map: a pale haze, thin close by and thick enough far off that the other side of the map fades, and mist that lies on the river and thins out upwards.
// What's drawn with it writes FOG = haze(...). Everything else, such as robots, only gets the haze: build/drive.gd's fog,
// Godot's depth fog with the same numbers and colour.

const vec3 HAZE_COLOR = vec3(0.448, 0.522, 0.571); // drive.gd's HAZE, as light
const float HAZE_FROM = 40.0; // metres: none nearer
const float HAZE_TO = 1000.0; // and as thick as it gets from here
const float HAZE_MOST = 0.9;
const float MIST_THICK = 0.0016; // the same, down at the water
const float MIST_HEIGHT = 9.0; // metres up to where it's a third of that
const float MIST_FROM = 17.0; // RCRiver.WATER

// Looking from eye to at, both in the world. Patchy is about 1, and more where the mist's thicker.
vec4 haze(vec3 at, vec3 eye, float patchy) {
	float a = max(eye.y - MIST_FROM, 0.0) / MIST_HEIGHT;
	float b = max(at.y - MIST_FROM, 0.0) / MIST_HEIGHT;
	float mist = abs(b - a) < 0.01 ? exp(-a) : (exp(-a) - exp(-b)) / (b - a); // on average, all the way there
	float away = distance(at, eye);
	float hazy = smoothstep(HAZE_FROM, HAZE_TO, away) * HAZE_MOST;
	return vec4(HAZE_COLOR, 1.0 - (1.0 - hazy) * exp(-away * MIST_THICK * mist * patchy));
}

const vec3 SKY_TOP = vec3(0.147, 0.243, 0.380); // RCDrive's sky, as light

// The sky's colour that far up: up is 0 at the horizon and 1 straight up.
vec3 sky(float up) {
	float c = asin(clamp(up, 0.0, 1.0)) / (PI * 0.5);
	return mix(HAZE_COLOR, SKY_TOP, 1.0 - pow(1.0 - c, 6.67));
}

// It drifts by in banks. This is where to look them up in the noise picture's red.
vec2 mist_at(vec3 at, float time) {
	return at.xz * 0.0047 + time * vec2(0.0016, 0.0007);
}

float mist_patchy(float cloud) {
	return 0.35 + 1.3 * cloud;
}
