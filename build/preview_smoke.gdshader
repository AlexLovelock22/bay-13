shader_type canvas_item;
render_mode blend_premul_alpha;
// Lit smoke swirling round the part that's being looked at (build/turntable.gd). It has real depth: each pixel looks through the room the
// part stands in, a step at a time. It's drawn twice, once for what's behind the part and once, much thinner, for what's in front.

uniform sampler3D noise : repeat_enable, filter_linear;
uniform vec4 hue : source_color = vec4(0.2, 0.6, 1.0, 1.0);
uniform vec4 other : source_color = vec4(0.3, 0.3, 1.0, 1.0); // what it turns to, low down
uniform float thick = 4.2; // how much smoke there is
uniform float bright = 0.85;
uniform float quick = 1.0;
uniform float wide = 1.13; // how wide it is next to its height
uniform float puff = 0.0; // 1 as a new part comes in, to 0
uniform bool front = false;

float smoke_at(vec3 at) {
	// Round and up, like something on a turntable would stir it
	float turn = TIME * 0.55 * quick + at.y * 0.9;
	vec3 p = vec3(at.x * cos(turn) - at.z * sin(turn), at.y - TIME * 0.30 * quick, at.x * sin(turn) + at.z * cos(turn));
	float all = texture(noise, p * 0.30).r + (texture(noise, p * 0.95 + 0.37).r - 0.5) * 0.45;
	float out_ = length(at.xz);
	float room = smoothstep(0.30, 0.75, out_) * smoothstep(1.30, 0.70, out_); // a ring, with the part in the middle
	room *= smoothstep(-0.95, -0.65, at.y) * smoothstep(front ? -0.05 : 0.95, front ? -0.75 : -0.35, at.y);
	return smoothstep(0.50, 0.82, all) * room;
}

void fragment() {
	vec2 p = (UV - 0.5) * vec2(2.0 * wide, -2.0);
	// Looked down on a little, as the part is
	vec3 way = normalize(vec3(p * 0.16, 1.0));
	way.yz = vec2(way.y * 0.93 - way.z * 0.37, way.y * 0.37 + way.z * 0.93);
	vec3 from = vec3(p.x, p.y * 0.93, p.y * 0.37);
	int steps = front ? 9 : 22;
	float long_ = (front ? 1.4 : 1.6) / float(steps);
	float jitter = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715)))); // or it's in layers
	vec3 light = vec3(0.0);
	float through = 1.0;
	for (int i = 0; i < steps; i++) {
		vec3 at = from + way * ((float(i) + jitter) * long_ - (front ? 1.4 : 0.0));
		float much = smoke_at(at);
		if (much > 0.01) {
			float shade = exp(-smoke_at(at + vec3(-0.12, 0.26, -0.10)) * 2.6); // what's between it and the light
			vec3 color = mix(other.rgb, hue.rgb, smoothstep(-0.7, 0.2, at.y));
			float stopped = 1.0 - exp(-much * thick * long_);
			light += through * stopped * color * mix(0.10, 0.95, shade) * bright * (1.0 + puff);
			through *= 1.0 - stopped;
		}
	}
	vec2 edge = smoothstep(vec2(0.0), vec2(0.22, 0.20), UV) * smoothstep(vec2(0.0), vec2(0.22, 0.08), 1.0 - UV); // gone before the frame
	float seen = edge.x * edge.y * (front ? 0.55 : 1.0);
	COLOR = vec4(light, 1.0 - through) * seen;
}
