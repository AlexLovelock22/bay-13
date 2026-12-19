shader_type sky;
float hash(vec3 p) { p = fract(p * 0.3183099 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
void sky() {
	vec3 p = EYEDIR * 90.0;
	vec3 id = floor(p);
	float h = hash(id);
	float r = 0.08 + 0.22 * hash(id + 7.0);
	float s = step(0.88, h) * smoothstep(r, r * 0.3, length(fract(p) - 0.5));
	COLOR = vec3(0.006, 0.008, 0.025) + (AT_CUBEMAP_PASS ? 0.0 : s) * vec3(0.9, 0.95, 1.0);
}
