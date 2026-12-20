shader_type spatial;
// A nano healer's beam: a straight ribbon that always faces you. A see-through tube of deep blue plasma with veins racing
// down it, pulses of energy travelling to the patient, a thin hot thread in the middle, and arcs crawling over the outside.
// It covers what's behind it a little instead of only adding light, or it would turn white against anything pale.
// build/nano.gd places it.
render_mode unshaded, blend_mix, cull_disabled, shadows_disabled, depth_draw_never, world_vertex_coords;

uniform sampler2D noise_map : hint_default_white, filter_linear_mipmap, repeat_enable;
instance uniform vec3 start = vec3(0.0);
instance uniform vec3 finish = vec3(0.0, 0.0, 1.0);
instance uniform float power = 0.0;
instance uniform float own = 0.0;
instance uniform float thick = 1.0; // less when it has nothing to do
instance uniform float harm = 0.0; // 1 when it's on an enemy: red
instance uniform float tail = 0.0; // 1 if it ends in mid-air, so it peters out

const float PULSE_GAP = 3.2; // metres
const float PULSE_SPEED = 36.0; // metres a second

varying float metres;
varying flat float whole;

void vertex() {
	vec3 spot = mix(start, finish, UV.y);
	vec3 to_eye = CAMERA_POSITION_WORLD - spot;
	vec3 side = cross(finish - start, to_eye);
	side /= max(length(side), 0.0001);
	float wide = max(0.36, length(to_eye) * 0.009); // or it would be lost far off
	VERTEX = spot + side * (UV.x * 2.0 - 1.0) * wide;
	whole = distance(start, finish);
	metres = UV.y * whole;
}

void fragment() {
	float x = (UV.x * 2.0 - 1.0) / max(thick, 0.05);
	float out_ = abs(x);
	float edge = clamp(1.0 - out_, 0.0, 1.0);
	float tip = smoothstep(0.0, 0.5, metres); // narrow as it leaves the gun
	float land = smoothstep(0.55, 0.0, whole - metres) * (1.0 - tail); // and it splashes over the patient
	float jump = floor(TIME * 22.0) * 0.371 + own * 7.0;

	// Pulses: a sharp front with a long tail, so you can see which way it flows
	float along = fract((metres - TIME * PULSE_SPEED) / PULSE_GAP + own * 3.7);
	float pulse = along * along * along * smoothstep(1.0, 0.90, along);

	// The tube, its edge torn by the plasma in it
	float torn = texture(noise_map, vec2(metres * 0.30 - TIME * 6.4 + own, x * 0.20 + own * 3.0)).r;
	float width = (0.20 + 0.16 * torn + 0.13 * pulse) * mix(0.35, 1.0, tip) + 0.30 * land;
	float across = clamp(out_ / width, 0.0, 1.0);
	float tube = 1.0 - smoothstep(0.55, 1.0, across);
	float rim = tube * smoothstep(0.30, 0.80, across);

	// Veins: thin bright lines where the noise crosses its middle, drawn out long
	float a = texture(noise_map, vec2(metres * 0.13 - TIME * 3.9 + own * 2.0, x * 0.75 + own * 5.0)).r;
	float b = texture(noise_map, vec2(metres * 0.27 - TIME * 6.3 - own, x * 1.10 - own * 4.0)).g;
	float veins = clamp(1.0 - abs(a - 0.5) * 11.0, 0.0, 1.0) + clamp(1.0 - abs(b - 0.5) * 9.0, 0.0, 1.0) * 0.7;
	veins *= tube;

	// The thread down the middle: it thins out between pulses
	float waver = (texture(noise_map, vec2(metres * 0.55 - TIME * 8.6, own)).r - 0.5) * 0.10 * tip;
	float thin = 0.028 + 0.050 * pulse + 0.05 * land;
	float gap = (x - waver) / thin;
	float thread = exp(-gap * gap) * (0.45 + 0.9 * pulse + 0.5 * land);

	// Arcs, in patches, so some of it is bare
	float arcs = 0.0;
	for (int i = 0; i < 2; i++) {
		float n = float(i);
		float far = texture(noise_map, vec2(metres * 0.14 + jump * (1.3 + n), n * 0.31 + own + jump)).r - 0.5;
		float near = texture(noise_map, vec2(metres * 0.80 - jump * 2.1, n * 0.47 + jump)).g - 0.5;
		float off = (x - (far * 2.8 + near * 1.3) * tip) * 26.0;
		float patch_ = smoothstep(0.46, 0.58, texture(noise_map, vec2(metres * 0.11 - TIME * 0.9, n * 0.7 + own)).r);
		arcs += exp(-off * off) * patch_;
	}
	arcs *= smoothstep(1.0, 0.75, out_);

	float glow = exp(-out_ * out_ * 9.0) * edge;
	vec3 color = vec3(0.00, 0.10, 0.55) * glow * (0.35 + 0.5 * pulse)
		+ vec3(0.00, 0.15, 0.80) * tube * (0.55 + 0.5 * pulse)
		+ vec3(0.01, 0.30, 1.10) * rim * 0.45
		+ vec3(0.05, 0.55, 1.30) * veins * (0.45 + 0.75 * pulse)
		+ vec3(0.45, 1.00, 1.60) * thread * 1.25
		+ vec3(0.10, 0.55, 1.50) * arcs * 0.9;
	color = mix(color, vec3(color.b * 1.05, color.g * 0.30, color.b * 0.16 + color.r * 0.4), harm);
	float cover = clamp(tube * (0.50 + 0.2 * pulse) + glow * 0.18 + thread * 0.4 + arcs * 0.35, 0.0, 0.92);
	ALBEDO = color / max(cover, 0.02);
	ALPHA = cover * clamp(power, 0.0, 1.0) * mix(1.0, smoothstep(0.0, 0.45, 1.0 - metres / max(whole, 0.01)), tail);
}
