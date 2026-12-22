// Light as Godot does it, for what's drawn with its own light() only so that it can be in the baked shade (maps/sun.gdshaderinc). Set `sunned`
// in fragment().
varying float sunned;

void light() {
	float shade = LIGHT_IS_DIRECTIONAL ? min(ATTENUATION, sunned) : ATTENUATION;
	vec3 h = normalize(LIGHT + VIEW);
	float nl = max(dot(NORMAL, LIGHT), 0.0);
	float nv = max(dot(NORMAL, VIEW), 1e-4);
	float nh = clamp(dot(NORMAL, h), 0.0, 1.0);
	float lh = clamp(dot(LIGHT, h), 0.0, 1.0);
	float bent = 2.0 * lh * lh * ROUGHNESS - 0.5;
	DIFFUSE_LIGHT += LIGHT_COLOR * shade * nl / PI * (1.0 + bent * pow(1.0 - nl, 5.0)) * (1.0 + bent * pow(1.0 - nv, 5.0));
	float a = max(ROUGHNESS * ROUGHNESS, 0.002);
	float d = (nh * a * a - nh) * nh + 1.0;
	float v = 0.5 / max(mix(2.0 * nl * nv, nl + nv, a), 1e-4);
	vec3 f = mix(vec3(0.04), ALBEDO, METALLIC);
	f += (clamp(50.0 * f.g, 0.0, 1.0) - f) * pow(1.0 - lh, 5.0);
	SPECULAR_LIGHT += LIGHT_COLOR * shade * nl * f * (a * a / (PI * d * d)) * v * SPECULAR_AMOUNT;
}
