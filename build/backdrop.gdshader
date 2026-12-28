shader_type canvas_item;
// Whatever's behind a menu, dark and out of focus, so the menu's hung in the bay rather than on a blank wall.

uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float blur = 4.0; // 0 is sharp
uniform float light = 0.30;

void fragment() {
	vec3 seen = vec3(0.0);
	vec2 step_ = SCREEN_PIXEL_SIZE * exp2(blur) * 0.75; // a few round about, or the blur's made of squares
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			seen += textureLod(screen, SCREEN_UV + vec2(float(x), float(y)) * step_, blur).rgb;
		}
	}
	seen /= 9.0;
	seen = mix(vec3(dot(seen, vec3(0.3, 0.59, 0.11))), seen, 0.75);
	vec2 off = SCREEN_UV - vec2(0.5);
	COLOR = vec4(seen * light * (1.0 - 0.9 * dot(off, off)) + vec3(0.004, 0.007, 0.010), COLOR.a);
}
