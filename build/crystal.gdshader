shader_type spatial;
// A tower's or reactor's crystals (build/cells.gd): glass in their team's colour, lit from the core, brightest at the edges, going dark and flickering as they're
// shot. INSTANCE_CUSTOM is how whole it is, how lately it was hit, and a number of its own.

#include "res://maps/haze.gdshaderinc"

uniform vec3 tint : source_color = vec3(0.95, 0.5, 0.08);
varying vec3 world;
varying float along; // 0 at its inside end, 1 at its tip
varying flat vec3 state;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	along = clamp((VERTEX.y + 0.55) / 1.5, 0.0, 1.0);
	state = INSTANCE_CUSTOM.xyz;
}

void fragment() {
	float whole = state.x;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	float beat = 0.9 + 0.1 * sin(TIME * 1.7 + state.z * TAU);
	float flicker = whole > 0.5 ? 1.0 : 0.45 + 0.55 * step(0.4, fract(sin(floor(TIME * 14.0) + state.z * 91.7) * 437.5));
	float lit = mix(1.7, 0.42, smoothstep(0.0, 0.8, along)) + 0.7 * rim;
	ALBEDO = tint * mix(0.03, 0.16 + 0.12 * state.z, whole);
	ROUGHNESS = 0.24;
	SPECULAR = 0.45;
	EMISSION = tint * lit * (0.75 + 0.5 * state.z) * beat * mix(0.12, 1.0, whole) * flicker + mix(tint, vec3(1.0), 0.5) * state.y * 1.6;
	FOG = haze(world, CAMERA_POSITION_WORLD, 1.0);
}
