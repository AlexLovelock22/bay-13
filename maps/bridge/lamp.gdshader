shader_type spatial;
// The bridges' lights, bent along the road like the rest (bend.gdshaderinc).

#include "res://maps/bridge/bend.gdshaderinc"
#include "res://maps/haze.gdshaderinc"

uniform vec3 color : source_color = vec3(1.0);
uniform float power = 1.0;

varying vec3 world;

void vertex() {
	bend(VERTEX, NORMAL, TANGENT);
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	ALBEDO = color;
	ROUGHNESS = 0.4;
	EMISSION = color * power;
	FOG = haze(world, CAMERA_POSITION_WORLD, 1.0);
}
