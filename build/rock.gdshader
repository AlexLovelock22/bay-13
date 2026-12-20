shader_type spatial;
// The test area's rocks (tools/make_rocks.py). The shape map has which way the stone really faces, in far more detail than the
// mesh, and how open it is. The stone's own surface goes on top from three sides: close up, and again much larger.
uniform sampler2D shape : filter_linear_mipmap_anisotropic;
uniform sampler2D stone : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D bumps : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 at;
varying flat float tone; // each boulder is a little lighter or darker than the next

void vertex() {
	at = VERTEX * length(MODEL_MATRIX[0].xyz) + MODEL_MATRIX[3].xyz * 0.37; // boulders come in all sizes; the grain doesn't
	tone = mix(0.74, 1.18, fract(sin(dot(MODEL_MATRIX[3].xyz, vec3(12.99, 78.23, 37.72))) * 437.58));
}

vec3 bump(vec2 uv) {
	vec2 n = texture(bumps, uv).rg * 2.0 - 1.0;
	return vec3(n, 1.0);
}

void fragment() {
	vec4 baked = texture(shape, UV);
	vec3 n = normalize(baked.rgb * 2.0 - 1.0);
	float open = baked.a;
	vec3 w = pow(abs(n), vec3(5.0));
	w /= w.x + w.y + w.z;
	vec3 p = at * 0.31;
	vec3 q = at * 0.053 + 0.37;
	vec3 near = texture(stone, p.zy).rgb * w.x + texture(stone, p.xz).rgb * w.y + texture(stone, p.xy).rgb * w.z;
	vec3 wide = texture(stone, q.zy).rgb * w.x + texture(stone, q.xz).rgb * w.y + texture(stone, q.xy).rgb * w.z;
	float light = dot(near, vec3(0.33)) * dot(wide, vec3(0.33)) * 5.2;
	float up = (MODEL_MATRIX * vec4(n, 0.0)).y / length(MODEL_MATRIX[0].xyz);
	vec3 color = mix(vec3(0.155, 0.16, 0.168), vec3(0.50, 0.485, 0.455), clamp(light, 0.0, 1.0));
	color = mix(color, color * vec3(1.22, 1.0, 0.72), smoothstep(0.02, 0.09, wide.r - wide.b - 0.03) * 0.55); // rusty patches
	color = mix(color * 0.80, color * 1.28, smoothstep(0.25, 0.9, up)); // paler where the weather gets at it
	ALBEDO = color * tone * mix(0.28, 1.0, smoothstep(0.15, 0.85, open));
	AO = open;
	ROUGHNESS = 0.92;
	SPECULAR = 0.28;

	vec3 bx = bump(p.zy);
	vec3 by = bump(p.xz);
	vec3 bz = bump(p.xy);
	vec3 local = normalize(vec3(0.0, bx.y, bx.x) * w.x + vec3(by.x, 0.0, by.y) * w.y + vec3(bz.x, bz.y, 0.0) * w.z + n * 1.3);
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(local, 0.0)).xyz);
}
