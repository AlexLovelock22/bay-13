shader_type spatial;
// The dust a shot knocks off things (build/effects.gd): a ragged puff in the colour of what was hit. Unlike vapour.gdshader's it's lit
// by the sun, so it doesn't glow in the shade.
render_mode blend_mix, cull_disabled, shadows_disabled, depth_draw_never, specular_disabled, diffuse_lambert_wrap;

uniform sampler2D noise_map : hint_default_white, filter_linear_mipmap, repeat_enable;

varying float age;
varying flat float own;

void vertex() {
	float size = length(MODEL_MATRIX[0].xyz);
	age = clamp((size / max(INSTANCE_CUSTOM.z, 0.0001) - 1.0) / max(INSTANCE_CUSTOM.w - 1.0, 0.001), 0.0, 1.0);
	own = fract(INSTANCE_CUSTOM.x * 91.7 + INSTANCE_CUSTOM.z * 713.0);
	float a = own * 6.283 + age * (own - 0.5);
	vec3 x = INV_VIEW_MATRIX[0].xyz * cos(a) + INV_VIEW_MATRIX[1].xyz * sin(a);
	vec3 y = INV_VIEW_MATRIX[1].xyz * cos(a) - INV_VIEW_MATRIX[0].xyz * sin(a);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(x * size, 0.0), vec4(y * size, 0.0), INV_VIEW_MATRIX[2] * size, MODEL_MATRIX[3]);
}

void fragment() {
	float out_ = length(UV - 0.5) * 2.0;
	float wisp = texture(noise_map, UV * 0.30 + vec2(own, own * 3.7)).r;
	ALBEDO = COLOR.rgb * (0.80 + 0.45 * wisp);
	float ragged = out_ + (0.5 - wisp) * 0.9 + age * 0.25; // eaten away from its edges as it thins
	ALPHA = smoothstep(1.0, 0.30, ragged) * (1.0 - smoothstep(0.98, 1.0, out_)) * (1.0 - age * age) * (1.0 - age * 0.35) * 0.80;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz); // lit from above more than from the camera
	ROUGHNESS = 1.0;
}
