shader_type spatial;
// The arcs between a tesla blade's arms (the mesh is made in build/models.gd): three thick streams of plasma with a thin hot line
// down each, and threads of lightning twisting round them. INSTANCE_CUSTOM: 1 when it's asleep, in the bay or when it's a spare;
// a number of its own, so no two look alike; and 1 as it bites into something, fading to 0.
render_mode unshaded, blend_mix, cull_back, shadows_disabled, depth_draw_never;

uniform sampler2D noise_map : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float hostile = 0.0; // 1 on an enemy: red

const float HALF = 0.5938; // as RCModels.ARC_HALF
const float THICK[3] = { 0.054, 0.064, 0.080 }; // as RCModels.ARCS

varying flat float asleep;
varying flat float own;
varying flat float flare;
varying flat float thread; // 0 for an arc, 1 for a thread of lightning
varying flat float which;

vec3 reddened(vec3 c) { // as RCStage.reddened()
	return vec3(c.b, c.g * 0.30 + c.r * 0.35, c.r * 0.45);
}

void vertex() {
	asleep = INSTANCE_CUSTOM.x;
	own = INSTANCE_CUSTOM.y;
	flare = INSTANCE_CUSTOM.z;
	float turn = floor(UV2.x / 10.0 + 0.01);
	which = UV2.x - turn * 10.0;
	thread = min(turn, 1.0);
	float along = UV.y;
	float q = (along * 2.0 - 1.0) * HALF;
	vec3 radial = vec3(sin(q), cos(q), 0.0);
	vec3 middle = VERTEX - NORMAL * UV2.y;
	float loose = sin(PI * along); // it's held at both ends
	float mine = own + which * 0.31;
	vec2 sway = vec2(textureLod(noise_map, vec2(along * 0.8 + mine, TIME * 0.33), 1.0).r, textureLod(noise_map, vec2(along * 0.8 + mine + 0.5, TIME * 0.33), 1.0).g) - 0.5;
	middle += (radial * sway.x * 0.18 + vec3(0.0, 0.0, 1.0) * sway.y * 0.09) * loose * (1.0 + flare);
	float thick = THICK[int(which + 0.5)] * mix(1.0, 0.14, asleep);
	if (thread < 0.5) {
		float lump = textureLod(noise_map, vec2(along * 2.4 - TIME * 0.9 + mine, mine), 1.0).r - 0.5;
		thick *= (1.0 + 0.55 * lump) * (1.0 + 0.45 * flare);
	} else {
		float beat = floor(TIME * 15.0 + own * 7.0 + turn * 0.5); // it jumps from one shape to the next
		float jag = textureLod(noise_map, vec2(along * 3.4 + turn * 0.37, beat * 0.173 + mine), 0.0).r - 0.5;
		float angle = along * 18.0 + turn * PI + beat * 1.7 + jag * 3.0;
		middle += (radial * cos(angle) + vec3(0.0, 0.0, 0.7) * sin(angle)) * (thick * 1.15 + abs(jag) * 0.26 * loose * (1.0 + flare));
		thick = 0.007 * (1.0 + flare) * (1.0 - asleep);
	}
	VERTEX = middle + NORMAL * thick;
}

void fragment() {
	float facing = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float along = UV.y;
	float mine = own + which * 0.31;
	float one = texture(noise_map, vec2(along * 2.8 - TIME * 1.3 + mine, UV.x + mine)).r;
	float two = texture(noise_map, vec2(along * 4.7 + TIME * 0.9 - mine, UV.x * 2.0 - TIME * 0.2)).g;
	float streak = smoothstep(0.42, 0.72, one * 0.6 + two * 0.4);
	vec3 skin = vec3(0.0, 0.16, 0.75);
	vec3 body = vec3(0.01, 0.52, 1.05);
	vec3 hot = vec3(0.75, 1.10, 1.20);
	vec3 color = mix(skin, body, facing) * (0.75 + 0.6 * streak) + hot * (pow(facing, 7.0) * (0.45 + 0.9 * streak));
	float solid = mix(0.15, 0.90, smoothstep(0.05, 0.75, facing)) * (0.80 + 0.20 * streak);
	if (thread > 0.5) {
		color = hot * 1.9;
		solid = 0.9;
	}
	color *= mix(1.45, 0.55, asleep) * (1.0 + 1.5 * flare);
	ALBEDO = mix(color, reddened(color), hostile);
	ALPHA = clamp(solid * mix(1.0, 0.7, asleep), 0.0, 1.0);
}
