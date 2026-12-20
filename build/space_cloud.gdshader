shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// A wisp of nebula hanging among the asteroids outside the window.
uniform sampler2D clouds : repeat_enable, filter_linear_mipmap;
uniform sampler2D depth : hint_depth_texture, filter_nearest;
uniform vec3 color = vec3(0.05, 0.08, 0.18);
uniform vec2 piece = vec2(0.0);
uniform float flow = 0.002;

void fragment() {
	vec2 p = UV - 0.5;
	vec2 uv = p * vec2(0.55, 0.40) + piece;
	vec2 bend = (texture(clouds, uv * 0.6 + TIME * flow * 0.5).rg - 0.5) * 0.16;
	float billow = texture(clouds, uv + bend + vec2(TIME * flow, 0.0)).r;
	float wisp = texture(clouds, uv * 2.1 + bend * 1.5 - vec2(TIME * flow * 0.7, 0.0)).g;
	float shape = smoothstep(1.0, 0.15, length(p) * 2.0);
	float thick = smoothstep(0.62 - 0.30 * shape, 1.0, billow * 0.85 + wisp * 0.25) * shape;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth, SCREEN_UV).r, 1.0);
	float room = clamp((VERTEX.z - behind.z / behind.w) / 25.0, 0.0, 1.0); // fades where an asteroid pokes through
	ALBEDO = color * thick * (0.7 + 0.8 * wisp) * room;
}
