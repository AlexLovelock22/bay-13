shader_type spatial;
render_mode unshaded;
// Asteroids outside the window (build/asteroids.gd). They work out their own light, from one far-off sun and the nebula's
// glow, so the hangar's lights don't touch them and they cost it nothing.
// Vertex colour: red is how open it is (dark in cracks), green which block it's part of.
uniform sampler2D stone : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D bumps : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 to_sun = vec3(0.78, 0.46, -0.42);
uniform vec3 sunlight = vec3(2.5, 2.3, 2.05);
uniform vec3 glow = vec3(0.035, 0.045, 0.085);
uniform vec3 haze = vec3(0.03, 0.036, 0.07);
varying vec3 at;
varying vec3 facing;
varying flat vec4 spin; // axis, and the angle it has turned: for the small ones

vec3 turn(vec3 p, vec4 by) {
	return p * cos(by.w) + cross(by.xyz, p) * sin(by.w) + by.xyz * dot(by.xyz, p) * (1.0 - cos(by.w));
}

void vertex() {
	at = VERTEX * length(MODEL_MATRIX[0].xyz);
	facing = NORMAL;
	spin = vec4(0.0);
	if (dot(INSTANCE_CUSTOM.xyz, INSTANCE_CUSTOM.xyz) > 0.5) {
		spin = vec4(normalize(INSTANCE_CUSTOM.xyz), INSTANCE_CUSTOM.w * TIME);
		VERTEX = turn(VERTEX, spin);
	}
}

vec2 bump(vec2 uv) {
	return texture(bumps, uv).rg * 2.0 - 1.0;
}

void fragment() {
	vec3 n = normalize(facing);
	vec3 w = pow(abs(n), vec3(6.0));
	w /= w.x + w.y + w.z;
	vec3 p = at * 0.11;
	vec3 color = texture(stone, p.zy).rgb * w.x + texture(stone, p.xz).rgb * w.y + texture(stone, p.xy).rgb * w.z;
	color = mix(vec3(dot(color, vec3(0.3, 0.55, 0.15))), color, 0.45) * vec3(0.96, 0.98, 1.03); // greyer than the arena's
	color *= mix(0.7, 1.15, COLOR.g) * mix(0.3, 1.0, COLOR.r);
	vec2 bx = bump(p.zy), by = bump(p.xz), bz = bump(p.xy);
	vec3 local = normalize(n + (vec3(0.0, bx.y, bx.x) * w.x + vec3(by.x, 0.0, by.y) * w.y + vec3(bz.x, bz.y, 0.0) * w.z) * mix(0.45, 1.2, smoothstep(0.02, 0.06, length(MODEL_MATRIX[0].xyz) / -VERTEX.z)));
	vec3 world = normalize(mat3(MODEL_MATRIX) * turn(local, spin));
	float sun = max(dot(world, normalize(to_sun)), 0.0);
	vec3 seen_from = (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz;
	float rim = pow(1.0 - clamp(dot(world, seen_from), 0.0, 1.0), 3.0);
	vec3 lit = color * (sunlight * sun + glow * 3.0 * COLOR.r) + glow * rim * 0.7;
	ALBEDO = mix(lit, haze, clamp(-VERTEX.z / 900.0, 0.0, 0.5));
}
