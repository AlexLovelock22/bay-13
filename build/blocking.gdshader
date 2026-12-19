shader_type spatial;
// Laid over a part that's in the way of the one being placed: tints it red, with its own detail still showing.
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;

instance uniform float fade = 0.0;

void vertex() {
	// A hair nearer the camera than the part itself, in the same place on screen.
	POSITION = PROJECTION_MATRIX * vec4((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz * 0.998, 1.0);
}

void fragment() {
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	ALBEDO = mix(vec3(1.0, 0.10, 0.06), vec3(0.75, 0.02, 0.015), facing);
	ALPHA = fade * mix(0.9, 0.62, facing);
}
