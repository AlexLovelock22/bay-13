shader_type spatial;
// The line from the rail gun that fires next. At least about two pixels wide however far off it is, or it would shimmer.
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never;

varying float along;

void vertex() {
	along = VERTEX.z + 0.5;
	vec3 middle = (MODELVIEW_MATRIX * vec4(0.0, 0.0, VERTEX.z, 1.0)).xyz;
	float pixel = length(middle) / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y * 0.5);
	VERTEX.xy *= 2.0 * max(pixel * 0.9, 0.005); // the tube is 1 m thick
}

void fragment() {
	ALBEDO = COLOR.rgb * mix(1.0, 0.55, along);
}
