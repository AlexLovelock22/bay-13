shader_type spatial;
// The Bay 13 hangar's pieces: each one's own baked paint (tools/bake_hangar.py), with a fine grain over it that stays sharp up close.

uniform sampler2D color_map : source_color, filter_linear_mipmap;
uniform sampler2D orm_map : hint_default_white, filter_linear_mipmap;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap;
uniform sampler2D detail_map : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float grain : hint_range(0.0, 1.0) = 0.6;

varying vec3 place;
varying vec3 facing;

void vertex() {
	place = VERTEX / 1.6; // the grain repeats every 1.6 m
	facing = abs(NORMAL);
}

void fragment() {
	vec2 at = facing.z > 0.6 ? place.xy : facing.x > facing.y ? place.zy : place.xz;
	vec3 detail = texture(detail_map, vec2(at.x, -at.y)).rgb;
	vec3 orm = texture(orm_map, UV).rgb;
	ALBEDO = texture(color_map, UV).rgb * (1.0 + (detail.b - 0.5) * 2.0 * grain);
	AO = orm.r;
	ROUGHNESS = orm.g + (0.5 - detail.b) * 0.3 * grain;
	METALLIC = orm.b;
	NORMAL_MAP = vec3(texture(normal_map, UV).rg + (detail.rg - 0.5) * grain, 1.0);
}
