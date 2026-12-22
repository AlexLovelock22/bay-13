shader_type spatial;
render_mode specular_disabled;
// The dark between and behind the wreck's plates. It doesn't shine, or it'd show the sky and look like a hole right through.

#include "res://maps/haze.gdshaderinc"

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	ALBEDO = vec3(0.016, 0.013, 0.011);
	SPECULAR = 0.0;
	ROUGHNESS = 1.0;
	FOG = haze(world, CAMERA_POSITION_WORLD, 1.0);
}
