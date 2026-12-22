shader_type canvas_item;
// Turns a picture of which way each surface faces, and how near it is, into an engineer's drawing: a line wherever that changes.
// The picture's twice the size it's shown at, and each pixel looks in four places, so the lines come out smooth.

uniform float thick = 1.7; // of the picture's pixels
varying vec4 ink;

void vertex() {
	ink = COLOR;
}

float line(sampler2D picture, vec2 at, vec2 pixel) {
	vec4 a = texture(picture, at + vec2(-0.5, -0.5) * thick * pixel);
	vec4 b = texture(picture, at + vec2(0.5, 0.5) * thick * pixel);
	vec4 c = texture(picture, at + vec2(0.5, -0.5) * thick * pixel);
	vec4 d = texture(picture, at + vec2(-0.5, 0.5) * thick * pixel);
	vec4 by = max(abs(a - b), abs(c - d));
	return smoothstep(0.07, 0.24, max(max(by.r, by.g), max(by.b * 1.6, by.a)));
}

void fragment() {
	vec2 pixel = TEXTURE_PIXEL_SIZE;
	float found = line(TEXTURE, UV + vec2(-0.75, -0.25) * pixel, pixel) + line(TEXTURE, UV + vec2(0.25, -0.75) * pixel, pixel)
		+ line(TEXTURE, UV + vec2(0.75, 0.25) * pixel, pixel) + line(TEXTURE, UV + vec2(-0.25, 0.75) * pixel, pixel);
	COLOR = vec4(ink.rgb, ink.a * clamp(found * 0.25 + texture(TEXTURE, UV).a * 0.10, 0.0, 1.0));
}
