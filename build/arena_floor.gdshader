shader_type spatial;
// The test area's ground: plain, with a line every metre and a brighter one every ten, to judge speed and distance by.
uniform vec3 ground : source_color = vec3(0.30, 0.31, 0.33);
uniform vec3 lines : source_color = vec3(0.45, 0.49, 0.55);
varying vec2 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

float grid(vec2 p, float width) {
	vec2 w = fwidth(p);
	vec2 d = abs(fract(p - 0.5) - 0.5);
	vec2 l = (1.0 - smoothstep(vec2(width), vec2(width) + w * 1.5, d)) * clamp(width * 2.0 / max(w, vec2(0.0001)), 0.0, 1.0);
	return max(l.x, l.y);
}

void fragment() {
	ALBEDO = mix(ground, lines, max(grid(at, 0.012) * 0.35, grid(at / 10.0, 0.004)));
	ROUGHNESS = 0.85;
	SPECULAR = 0.3;
}
