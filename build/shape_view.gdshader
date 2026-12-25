shader_type spatial;
// The room parts take up (build/shape_view.gd): see-through faces, and solid lines along their edges, whose UV.x is 1.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 color : source_color = vec3(1.0);
uniform float fill = 0.15;
uniform float nearer = 0.998;

void vertex() {
	// A hair nearer the camera, so it's over the part it's for.
	POSITION = PROJECTION_MATRIX * vec4((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz * nearer, 1.0);
}

void fragment() {
	ALBEDO = color;
	ALPHA = UV.x > 0.5 ? min(fill * 4.0, 0.85) : fill;
}
