// The baked shade of what stands on a map (build/sun.gd). Goes after haze.gdshaderinc, which has TO_SUN.
#include "res://maps/place.gdshaderinc"
uniform sampler2D sun_tops : repeat_disable, filter_nearest, hint_default_black; // how far up each line of sunlight something's first met
uniform sampler2D sun_near : repeat_disable, filter_linear, hint_default_black; // how close over the ground something is, 1 when it's on it
uniform sampler2D sun_land : repeat_disable, filter_linear, hint_default_black; // the ground's `baked`: its blue is how high its own shade reaches
uniform float sun_land_size = 1024.0;
uniform vec3 sun_middle;
uniform vec3 sun_right = vec3(1.0, 0.0, 0.0);
uniform vec3 sun_up = vec3(0.0, 1.0, 0.0);
uniform vec2 sun_size = vec2(0.0); // metres the picture covers. 0 for none
uniform vec2 sun_half = vec2(1.0);
uniform float sun_deep = 700.0;
uniform float sun_slack = 0.22; // metres into the shade before it counts, so nothing shades itself in stripes

// How much of the sun gets past what stands there to a point in the world, 0 to 1, with a soft edge. Only for fragment().
float under_sun(vec3 at) {
	vec3 s_from = at - sun_middle;
	vec2 s_across = vec2(dot(s_from, sun_right), -dot(s_from, sun_up));
	if (any(greaterThan(abs(s_across), sun_size * 0.498))) {
		return 1.0;
	}
	vec2 s_pixels = vec2(textureSize(sun_tops, 0));
	vec2 s_spot = (s_across / sun_size + 0.5) * s_pixels - 0.5;
	vec2 s_whole = floor(s_spot);
	vec2 s_part = s_spot - s_whole;
	float s_high = (dot(s_from, TO_SUN) + sun_slack) / sun_deep + 0.5;
	// Where it slopes, its own surface is higher up the sunlight a pixel to one side.
	vec3 s_n = cross(dFdx(at), dFdy(at));
	float s_level = dot(s_n, TO_SUN);
	s_level = abs(s_level) < 1e-9 ? 1e-9 : s_level;
	vec2 s_slope = clamp(vec2(-dot(s_n, sun_right), dot(s_n, sun_up)) / s_level, vec2(-2.5), vec2(2.5)) * sun_size / s_pixels / sun_deep;
	float s_lit = 0.0;
	for (int j = 0; j < 2; j++) {
		for (int i = 0; i < 2; i++) { // four pixels each time
			vec2 s_corner = vec2(float(i), float(j)) * 2.0;
			vec4 s_there = textureGather(sun_tops, (s_whole + s_corner) / s_pixels);
			vec2 s_off = s_corner - 1.0 - s_part; // to the first of them
			float s_here = s_high + dot(s_slope, s_off);
			vec4 s_open = step(s_there, vec4(s_here + s_slope.y, s_here + s_slope.x + s_slope.y, s_here + s_slope.x, s_here));
			vec2 s_x = i == 0 ? vec2(1.0 - s_part.x, 1.0) : vec2(1.0, s_part.x);
			vec2 s_y = j == 0 ? vec2(1.0 - s_part.y, 1.0) : vec2(1.0, s_part.y);
			s_lit += dot(s_open, vec4(s_x.x * s_y.y, s_x.y * s_y.y, s_x.y * s_y.x, s_x.x * s_y.x));
		}
	}
	return s_lit / 9.0;
}

// The same for the shade of the ground itself: for what doesn't look that up on its own.
float under_land(vec3 at) {
	if (sun_size.x <= 0.0) {
		return 1.0;
	}
	vec2 s_uv = ((at.xz - sun_middle.xz) / bigger + sun_land_size * 0.5 + 0.5) / sun_land_size;
	return smoothstep(-1.2, 1.2, at.y + 0.4 - high_up(textureLod(sun_land, s_uv, 0.0).b));
}

// How shut in the ground is by what stands on it or just over it, 0 to 1.
float shut_in(vec2 xz) {
	vec2 s_uv = (xz - sun_middle.xz) / sun_half * 0.5 + 0.5;
	vec2 s_edge = step(abs(s_uv - 0.5), vec2(0.498));
	return sun_size.x <= 0.0 ? 0.0 : textureLod(sun_near, s_uv, 0.0).r * s_edge.x * s_edge.y;
}
