shader_type spatial;
// What drawing_lines.gdshader reads.
render_mode unshaded, shadows_disabled, fog_disabled;

varying float near;

void vertex() {
	near = (MODEL_MATRIX * vec4(VERTEX, 1.0)).z;
}

void fragment() {
	ALBEDO = vec3(NORMAL.xy * 0.5 + 0.5, clamp(near * 0.5 + 0.5, 0.0, 1.0));
}
