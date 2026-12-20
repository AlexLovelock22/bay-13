shader_type spatial;
// A soft puff of vapour that swells and fades, for build/effects.gd. It works out its age from how much it has grown.
render_mode unshaded, blend_mix, cull_disabled, shadows_disabled, depth_draw_never;

uniform sampler2D noise_map : hint_default_white, filter_linear_mipmap, repeat_enable;

varying float age;
varying flat float own;

void vertex() {
	float size = length(MODEL_MATRIX[0].xyz);
	age = clamp((size / max(INSTANCE_CUSTOM.z, 0.0001) - 1.0) / max(INSTANCE_CUSTOM.w - 1.0, 0.001), 0.0, 1.0);
	own = fract(INSTANCE_CUSTOM.x * 91.7 + INSTANCE_CUSTOM.z * 713.0);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * size, INV_VIEW_MATRIX[1] * size, INV_VIEW_MATRIX[2] * size, MODEL_MATRIX[3]);
}

void fragment() {
	float out_ = length(UV - 0.5) * 2.0;
	float wisp = texture(noise_map, UV * 0.35 + vec2(own, own * 3.7 - age * 0.12)).r;
	ALBEDO = COLOR.rgb;
	ALPHA = smoothstep(1.0, 0.1, out_) * smoothstep(0.30, 0.70, wisp + 0.18 - age * 0.2) * (1.0 - age) * smoothstep(0.0, 0.08, age + 0.02) * 0.5;
}
