shader_type spatial;
// The test area's rocks: one stone surface laid on from three sides, close up and again much larger, darker in the cracks
// and dusty on top. Vertex colour: red is how open it is (dark in cracks), green which block it's part of.
uniform sampler2D stone : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D bumps : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 at;
varying vec3 facing;

void vertex() {
	at = VERTEX;
	facing = NORMAL;
}

vec3 bump(vec2 uv) {
	vec2 n = texture(bumps, uv).rg * 2.0 - 1.0;
	return vec3(n, sqrt(max(1.0 - dot(n, n), 0.0)));
}

void fragment() {
	vec3 n = normalize(facing);
	vec3 w = pow(abs(n), vec3(5.0));
	w /= w.x + w.y + w.z;
	vec3 p = at * 0.23;
	vec3 q = at * 0.047 + 0.37;
	vec3 near = texture(stone, p.zy).rgb * w.x + texture(stone, p.xz).rgb * w.y + texture(stone, p.xy).rgb * w.z;
	vec3 wide = texture(stone, q.zy).rgb * w.x + texture(stone, q.xz).rgb * w.y + texture(stone, q.xy).rgb * w.z;
	vec3 color = near * wide * 3.6;
	color *= mix(0.82, 1.16, COLOR.g) * mix(0.35, 1.0, COLOR.r);
	color = mix(color, color * vec3(1.22, 1.17, 1.08), smoothstep(0.6, 0.95, n.y));
	ALBEDO = color * 0.62;
	AO = COLOR.r;
	ROUGHNESS = 0.93;
	SPECULAR = 0.25;

	// Each side's bumps are added to the surface's own slope.
	vec3 bx = bump(p.zy) ;
	vec3 by = bump(p.xz);
	vec3 bz = bump(p.xy);
	vec3 local = normalize(vec3(0.0, bx.y, bx.x) * w.x + vec3(by.x, 0.0, by.y) * w.y + vec3(bz.x, bz.y, 0.0) * w.z + n);
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(local, 0.0)).xyz);
}
