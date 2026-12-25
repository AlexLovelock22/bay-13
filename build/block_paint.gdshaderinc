// The building blocks' paint: the weapons' enamel, but clean: no chips or scuffs. Its slight mottling goes by where a block is on its
// robot (INSTANCE_CUSTOM, its cell), so it differs from block to block and stays put as it drives. COLOR's alpha is how much of its
// health is left: it's scorched darker the less there is, in blotches.

uniform sampler2D mask_map : hint_default_black, filter_linear_mipmap_anisotropic; // tools/block_textures.py
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D noise_map : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;

instance uniform vec3 tint = vec3(1.0); // for one by itself in a menu, which has no COLOR of its own (RCInventory.tint)

uniform float grime : hint_range(0.0, 1.0) = 0.35;
uniform float mottling : hint_range(0.0, 1.0) = 0.4; // how uneven the paint is
uniform float bolted : hint_range(0.0, 1.0) = 0.3; // how many blocks have bolts

const float NOISE_SCALE = 2.1; // the noise repeats every 78 cm

varying flat vec3 place;  // where on the noise this face is, and how light the block's paint is
varying flat float bolts;

vec3 hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

void vertex() {
	vec3 cell = INSTANCE_CUSTOM.xyz + 40.0;
	place = hash(cell + round(NORMAL * 1.4) * 7.31);
	place.z = hash(cell).x;
	bolts = step(hash(cell).y, bolted);
}

void fragment() {
	vec3 mask = texture(mask_map, UV).rgb;
	vec3 noise = texture(noise_map, UV * NOISE_SCALE + place.xy).rgb;
	float bolt = mask.b * bolts;
	float dirt = (mask.r * 0.2 + mask.g * mix(0.9, 1.4, noise.g) + smoothstep(0.62, 1.0, noise.r) * mottling * 0.4) * grime * 1.5;
	dirt = clamp(dirt, 0.0, 0.85);

	vec3 paint = vec3(0.91, 0.895, 0.85) * (1.0 + (0.5 - noise.r) * mottling * 0.25) * mix(0.975, 1.02, place.z);
	paint = mix(paint * COLOR.rgb * tint, vec3(0.085, 0.072, 0.058), dirt);
	vec3 metal = mix(vec3(0.13, 0.127, 0.122), vec3(0.24, 0.235, 0.225), noise.g);
	float worn = pow(1.0 - clamp(COLOR.a, 0.0, 1.0), 0.5);
	float burnt = clamp(worn * mix(0.75, 1.3, noise.r) + (noise.g - 0.5) * 0.35 * worn, 0.0, 1.0);
	ALBEDO = mix(mix(paint, metal, bolt * 0.9), vec3(0.028, 0.024, 0.021), burnt * 0.9);
	ROUGHNESS = mix(mix(0.50 + noise.g * 0.08 + dirt * 0.3, 0.45, bolt), 0.92, burnt);
	METALLIC = bolt * 0.8 * (1.0 - burnt);
	vec3 bump = texture(normal_map, UV).rgb;
	NORMAL_MAP = mix(bump, vec3(0.5, 0.5, 1.0), step(0.01, mask.b) * (1.0 - bolts));
#ifdef OUTDOORS
	vec3 world = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	sunned = under_sun(world) * under_land(world);
#endif
}
