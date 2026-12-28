shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// The light that goes up out of a reactor for as long as it's running. It fades out towards the top.
uniform vec3 tint : source_color = vec3(1.0);
uniform float power = 1.0;

void fragment() {
	float middle = pow(abs(dot(normalize(NORMAL), VIEW)), 2.5);
	float up = 1.0 - UV.y * 2.0; // a cylinder's side is the top half of its picture
	ALBEDO = mix(tint, vec3(1.0), 0.35 * middle) * power * middle * pow(1.0 - clamp(up, 0.0, 1.0), 1.4) * (0.92 + 0.08 * sin(TIME * 9.0 - up * 40.0));
	FOG = vec4(0.0);
}
