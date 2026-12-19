shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
// Just the edges of a box (BoxMesh), a few pixels thick.
uniform vec3 color : source_color = vec3(1.0);
void fragment() {
	vec2 uv = UV * vec2(3.0, 2.0);
	vec2 f = fract(uv);
	vec2 edge = min(f, 1.0 - f) / max(fwidth(uv), vec2(1e-5));
	if (min(edge.x, edge.y) > 2.0) discard;
	ALBEDO = color;
}
