shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// Specks of dust wandering about the hangar, brighter where the light falls. Each starts where its instance is placed;
// the custom data is how it drifts, and its size.
#include "res://build/hangar_light.gdshaderinc"
uniform vec3 low = vec3(-10.2, -0.1, -17.0);
uniform vec3 high = vec3(10.2, 13.4, 18.5);
varying vec3 color;

void vertex() {
	vec3 place = MODEL_MATRIX[3].xyz;
	vec4 own = INSTANCE_CUSTOM;
	place += (own.xyz - 0.5) * vec3(0.16, 0.07, 0.16) * TIME;
	place += vec3(sin(TIME * 0.31 + own.x * 40.0), sin(TIME * 0.23 + own.y * 40.0), sin(TIME * 0.27 + own.z * 40.0)) * 0.25;
	place = low + mod(place - low, high - low);
	vec3 view = (VIEW_MATRIX * vec4(place, 1.0)).xyz;
	float size = mix(0.004, 0.011, own.w);
	float pixel = -view.z * 1.4 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y); // under about a pixel it would flicker, so it dims instead
	float drawn = max(size, pixel);
	float twinkle = 0.6 + 0.4 * sin(TIME * (0.7 + own.y * 1.6) + own.x * 60.0);
	float lit = 0.05 + 2.2 * window_light(place) + 1.6 * lamp_light(place);
	color = mix(vec3(1.0, 0.95, 0.88), WINDOW_LIGHT, 0.5) * lit * twinkle * (size * size) / (drawn * drawn) * 3.5;
	color *= smoothstep(0.25, 0.9, -view.z); // none right in your face
	view.xy += VERTEX.xy * 2.0 * drawn;
	POSITION = PROJECTION_MATRIX * vec4(view, 1.0);
}

void fragment() {
	float from_middle = length(UV - 0.5) * 2.0;
	ALBEDO = color * smoothstep(1.0, 0.1, from_middle);
}
