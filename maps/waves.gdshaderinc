// The river's waves: a few long, gentle ones running different ways. RCRiver.wave() works out the same, so robots bob on
// them and what's drawn matches; keep the two in step.
// Each: which way it runs (x, z), how long it is and how high, in metres. Their speeds follow from their lengths,
// slowed down by CALM: real ones this short hurry along too much for a sheltered river.
const float CALM = 0.55;
const vec4 WAVE_1 = vec4(0.30, 0.95, 17.0, 0.060);
const vec4 WAVE_2 = vec4(-0.62, 0.78, 8.5, 0.042);
const vec4 WAVE_3 = vec4(0.85, 0.52, 5.2, 0.024);
const vec4 WAVE_4 = vec4(-0.20, -0.98, 3.3, 0.013);

vec3 one_wave(vec4 w, vec2 p, float t, float shift) { // how high, and how it slopes along x and z
	float k = 6.2832 / w.z;
	float phase = k * dot(w.xy, p) - sqrt(9.8 * k) * CALM * t + shift;
	return vec3(w.w * sin(phase), w.w * k * cos(phase) * w.xy);
}

vec3 waves_at(vec2 p, float t) {
	return one_wave(WAVE_1, p, t, 0.0) + one_wave(WAVE_2, p, t, 1.7) + one_wave(WAVE_3, p, t, 4.1) + one_wave(WAVE_4, p, t, 2.6);
}
