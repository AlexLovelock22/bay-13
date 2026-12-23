shader_type spatial;
// RC26's laser look: brightest where the surface faces you, fading to nothing at the edges, with a whiter core.
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled; // haze would only be added on top, and show

uniform bool long_way = false; // judge it side on, or a streak flying straight away from you would fade out
varying vec3 along;

void vertex() {
	along = normalize((MODELVIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz);
}

void fragment() {
	vec3 view = normalize(VIEW);
	if (long_way) {
		view = normalize(view - normalize(along) * dot(view, normalize(along)) * 0.995);
	}
	float f = clamp(abs(dot(normalize(NORMAL), view)), 0.0, 1.0);
	float peak = max(COLOR.r, max(COLOR.g, COLOR.b));
	ALBEDO = (COLOR.rgb * f * f + peak * 0.6 * pow(max(f, 0.0), 10.0)) * UV.x; // UV.x: how bright along its length
}
