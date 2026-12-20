shader_type spatial;
// plasma_skin.gdshader for what's held in front of the camera: drawn nearer than it is, so it never sinks into a block.

uniform sampler2D color_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D orm_map : hint_default_white, filter_linear_mipmap_anisotropic; // shade, roughness, metal
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic;

void vertex() {
	Z_CLIP_SCALE = 0.25;
}

void fragment() {
	vec3 orm = texture(orm_map, UV).rgb;
	ALBEDO = texture(color_map, UV).rgb * mix(0.6, 1.0, orm.r);
	AO = orm.r;
	ROUGHNESS = orm.g;
	METALLIC = orm.b;
	NORMAL_MAP = texture(normal_map, UV).rgb;
}
