shader_type spatial;
// Lightning running over a robot from where a tesla blade bit it (the mesh is made in build/surge.gd). Each thread's a ribbon
// that faces the camera. NORMAL: which way it goes; UV: which edge, and how far along its thread; UV2: how many parts out from
// the bite, and a number of its own; COLOR: which way is out from the robot.
render_mode unshaded, blend_mix, cull_disabled, shadows_disabled, depth_draw_never;

uniform sampler2D noise_map : hint_default_white, filter_linear, repeat_enable;
uniform vec3 tint : source_color = vec3(0.10, 0.55, 1.0);
instance uniform float age = 0.0; // 0 to 1

varying float bright;

void vertex() {
	float out_ = UV2.x / 6.0;
	float since = age * 1.7 - out_ * 0.7; // the further out, the later
	bright = step(0.0, since) * pow(clamp(1.0 - since, 0.0, 1.0), 1.5) * (1.0 - 0.3 * out_);
	float beat = floor(TIME * 24.0);
	vec3 jag = textureLod(noise_map, vec2(UV2.y + UV.y * 0.37, beat * 0.137 + UV2.y), 0.0).rgb - 0.5;
	vec3 off = normalize(COLOR.rgb * 2.0 - 1.0);
	jag -= off * dot(jag, off); // it hugs what it runs over, and never goes in
	VERTEX += (jag * 0.55 + off * (0.02 + 0.25 * length(jag))) * sin(PI * UV.y);
	vec3 there = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 along = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz + vec3(0.0, 0.0, 1e-4));
	vec3 side = normalize(cross(along, normalize(-there)) + vec3(1e-5, 0.0, 0.0));
	there += side * UV.x * 0.10 * (0.4 + 0.6 * bright);
	there *= 1.0 - min(0.18 / length(there), 0.5); // nearer, so that it isn't half sunk into what it's on
	POSITION = PROJECTION_MATRIX * vec4(there, 1.0);
}

void fragment() {
	float across = clamp(abs(UV.x), 0.0, 1.0);
	float core = smoothstep(0.30, 0.12, across);
	ALBEDO = mix(tint * 1.5, mix(tint, vec3(1.0), 0.75) * 2.4, core); // mixed, not added: it has to show on white paint too
	ALPHA = clamp(max(pow(1.0 - across, 1.6) * 0.8, core) * min(bright * 2.0, 1.0), 0.0, 1.0);
}
