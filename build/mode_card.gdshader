shader_type canvas_item;
// A mode's picture, cut to a leaning card. It fills whatever width the card has, drifts, and goes grey when it isn't the chosen one.

uniform sampler2D one : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D two : source_color, filter_linear_mipmap, repeat_disable;
uniform float blend = 0.0;
uniform vec2 size = vec2(400.0, 700.0);
uniform float lean = 90.0; // how much further right its top is than its bottom
uniform vec2 pan = vec2(0.0);
uniform float zoom = 1.08;
uniform float lit = 1.0; // 1 is full colour
uniform float shut = 0.0; // hazard tape and a bad signal
uniform float sweep = -1.0; // where a glint across it is, 0 to 1
uniform float blur = 0.0;
uniform float soft = 1.0; // pixels to one of the screen's

const vec2 SHAPE = vec2(16.0, 9.0) / 9.0;

float rand(vec2 at) {
	return fract(sin(dot(at, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 at = UV * size;
	float left = lean * (1.0 - UV.y);
	float right = size.x - lean * UV.y;
	float inside = clamp((min(at.x - left, right - at.x)) / soft, 0.0, 1.0);
	float cover = max(size.x / SHAPE.x, size.y);
	vec2 to = (at - size * 0.5) / (SHAPE * cover * zoom) + 0.5 + pan;
	if (shut > 0.0) { // now and then a strip of it slips
		float strip = floor(UV.y * 40.0);
		to.x += shut * 0.03 * step(0.985, rand(vec2(strip, floor(TIME * 9.0)))) * (rand(vec2(strip, 3.0)) - 0.5);
	}
	vec3 color = mix(textureLod(one, to, 0.0).rgb, textureLod(two, to, 0.0).rgb, blend);
	if (blur > 0.0) {
		color = mix(textureLod(one, to, blur).rgb, textureLod(two, to, blur).rgb, blend);
	}
	float grey = dot(color, vec3(0.3, 0.59, 0.11));
	color = mix(vec3(0.50, 0.62, 0.70) * grey * 0.62, color, lit);
	// Dark at the foot, for the lettering.
	color = mix(color, vec3(0.018, 0.024, 0.032), smoothstep(0.52, 0.94, UV.y) * 0.92);
	color *= mix(1.0, 0.80, smoothstep(0.25, 0.0, UV.y));
	if (shut > 0.0) {
		color *= 1.0 - shut * 0.35;
		color += shut * 0.05 * (rand(floor(at / 2.0) + fract(TIME) * 61.0) - 0.5);
		float band = abs(at.y - size.y * 0.40 + (at.x - size.x * 0.5) * 0.16);
		float tape = 1.0 - smoothstep(26.0 - soft, 26.0, band);
		float stripe = smoothstep(0.0, 0.06, abs(fract((at.x + at.y * 0.9 + TIME * 14.0) / 58.0) - 0.5) - 0.25);
		color *= mix(1.0, 0.45, (1.0 - smoothstep(26.0, 40.0, band)) * shut);
		color = mix(color, mix(vec3(0.03, 0.03, 0.035), vec3(0.82, 0.55, 0.07), stripe) * mix(0.55, 1.0, lit), tape * shut);
	}
	float glint = (UV.x + UV.y * 0.25) / 1.25 - sweep;
	color += vec3(0.75, 0.9, 1.0) * 0.30 * smoothstep(0.07, 0.0, abs(glint)) * step(0.0, sweep);
	COLOR = vec4(color, inside * COLOR.a);
}
