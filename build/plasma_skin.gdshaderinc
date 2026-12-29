// The weapons' baked paint. The colour texture's alpha says where the robot's paint colour shows, and COLOR's how much of its health
// is left: it's darker the less there is.

uniform sampler2D color_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D orm_map : hint_default_white, filter_linear_mipmap_anisotropic; // shade, roughness, metal
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic;
uniform vec4 always = vec4(0.0); // the paint colour it has whatever the robot's is, if its alpha is 1: only electroplates' panes show the accent

instance uniform vec3 tint = vec3(1.0); // for one by itself in a menu, which has no COLOR of its own (RCInventory.tint)

void fragment() {
	vec4 skin = texture(color_map, UV);
	vec3 orm = texture(orm_map, UV).rgb;
	ALBEDO = skin.rgb * mix(vec3(1.0), mix(COLOR.rgb * tint, always.rgb, always.a), skin.a) * mix(0.6, 1.0, orm.r);
	ALBEDO *= 1.0 - 0.8 * pow(1.0 - clamp(COLOR.a, 0.0, 1.0), 0.5);
	AO = orm.r;
	ROUGHNESS = orm.g;
	METALLIC = orm.b;
	NORMAL_MAP = texture(normal_map, UV).rgb;
#ifdef OUTDOORS
	vec3 world = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	sunned = under_sun(world) * under_land(world);
#endif
}
