// Where Bay 13's light falls in the air: in through the window, and down from the ceiling's two rows of lamps.
const vec3 WINDOW_LIGHT = vec3(0.30, 0.56, 1.0);
const vec3 LAMP_LIGHT = vec3(0.45, 0.80, 1.0);
const float WINDOW_Z = 18.7;

float bar(float from_middle, float half_width, float soft) {
	return smoothstep(half_width + soft, half_width - soft, abs(from_middle)) * half_width / (half_width + soft * 0.5);
}

// Follows the light back to the window, to see whether it came through the opening or was stopped by the frame.
float window_light(vec3 p) {
	float back = WINDOW_Z - p.z;
	vec2 q = p.xy + vec2(-0.12, 0.42) * back;
	float soft = 0.10 + 0.016 * back;
	float open = smoothstep(7.3 + soft, 7.3 - soft, abs(q.x)) * smoothstep(5.6 + soft, 5.6 - soft, abs(q.y - 6.83));
	// The frame counts as wider than it is: true to size, the beams between would run together.
	float bars = (1.0 - bar(abs(q.x) - 2.7, 0.75, soft)) * (1.0 - bar(q.y - 6.83, 0.65, soft)) * (1.0 - bar(abs(q.y - 6.83) - 2.8, 0.65, soft));
	return open * bars * exp(-back / 11.0);
}

float lamp_light(vec3 p) {
	float down = 13.6 - p.y;
	float across = (abs(p.x) - 4.0) / (0.30 + 0.17 * down);
	float along = 0.75 + 0.25 * cos((p.z + 17.5) * 2.45); // one lamp after another
	return exp(-across * across) * exp(-down / 3.6) * mix(along, 1.0, min(down / 5.0, 1.0));
}
