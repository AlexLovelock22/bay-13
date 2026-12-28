#ifndef YARD_LOOK
#define YARD_LOOK
// What the sliders in the test area change about the yard as it's drawn (build/yard_look.gd). As they are here, nothing's changed.
uniform float grass_height = 1.0;
uniform float grass_green = 0.0; // -1: dry and brown, 1: green
uniform float grass_light = 1.0;
uniform float flowers_lots = 1.0;
uniform float bare_lots = 1.0;
uniform float dirt_warm = 0.0; // -1: grey, 1: red
uniform float dirt_light = 1.0;
uniform float ruts_deep = 1.0;
uniform float puddles_lots = 1.0;
uniform float rock_light = 1.0;
uniform float moss_lots = 1.0;
uniform float stone_size = 1.0;
uniform float bush_size = 1.0;
uniform float bush_share = 1.0; // how many of those there are to show

vec3 grass_tint(vec3 colour) {
	return colour * mix(vec3(1.0), grass_green > 0.0 ? vec3(0.80, 1.12, 0.62) : vec3(1.22, 0.98, 0.78), abs(grass_green)) * grass_light;
}

vec3 dirt_tint(vec3 colour) {
	vec3 to = dirt_warm > 0.0 ? colour * vec3(1.20, 0.90, 0.70) : vec3(dot(colour, vec3(0.33))) * vec3(1.02, 1.0, 0.96);
	return mix(colour, to, abs(dirt_warm)) * dirt_light;
}
#endif
