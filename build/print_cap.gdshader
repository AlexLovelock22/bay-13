shader_type spatial;
// The layer being printed: seen through the open top of the part, its far side looks like one flat, glowing slice.
render_mode unshaded, cull_front, shadows_disabled, fog_disabled;

uniform float cut_at = 1000.0;

void fragment() {
	if ((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).y > cut_at) {
		discard;
	}
	ALBEDO = vec3(1.0, 0.42, 0.08);
}
