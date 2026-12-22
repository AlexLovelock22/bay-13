shader_type spatial;
// The wreck's lamps: the salvagers' own, still lit. A beacon comes and goes; the rest are steady.
#include "res://maps/haze.gdshaderinc"
uniform vec3 color : source_color = vec3(1.0);
uniform float power = 1.0;
uniform float beats = 0.0; // a second
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float beat = beats > 0.0 ? 0.15 + 0.85 * pow(0.5 + 0.5 * sin((TIME * beats + world.x * 0.013) * TAU), 4.0) : 1.0;
	ALBEDO = color * 0.6;
	ROUGHNESS = 0.3;
	EMISSION = color * power * beat;
	FOG = haze(world, CAMERA_POSITION_WORLD, 1.0);
}
