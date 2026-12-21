shader_type spatial;
// The mountains round the river map, so far off they're mostly the colour of the sky behind them.
#include "res://maps/haze.gdshaderinc"
varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	ALBEDO = vec3(0.0509, 0.0550, 0.0362);
	ROUGHNESS = 0.95;
	vec3 way = at - CAMERA_POSITION_WORLD;
	float hazy = smoothstep(500.0, 2200.0, length(way));
	FOG = vec4(sky(normalize(way).y), mix(haze(at, CAMERA_POSITION_WORLD, 1.0).a, 0.97, hazy));
}
