shader_type spatial;
// The part over the build gun's projector, and the light that carries it.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 color : source_color = vec3(0.30, 0.80, 1.0);
uniform bool beam = false; // fades out along it, instead of showing a surface
uniform float strength = 1.0;
varying float up;

void vertex() {
	Z_CLIP_SCALE = 0.25;
	up = (MODEL_MATRIX * vec4(VERTEX, 0.0)).y;
}

void fragment() {
	ALBEDO = color * strength;
	if (beam) {
		ALPHA = 0.16 * UV.y * UV.y;
	} else {
		float rim = pow(1.0 - min(abs(dot(normalize(NORMAL), normalize(VIEW))), 1.0), 2.0);
		float lines = 0.75 + 0.25 * sin(FRAGCOORD.y * 1.6);
		float sweep = smoothstep(0.9, 1.0, sin(up * 60.0 - TIME * 2.5));
		ALPHA = (0.20 + 0.70 * rim + 0.15 * sweep) * lines * (FRONT_FACING ? 1.0 : 0.6);
	}
}
