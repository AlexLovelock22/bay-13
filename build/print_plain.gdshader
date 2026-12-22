shader_type spatial;
// Stands in for the plain materials while a part's printed (build/machine.gd adds the cut).

uniform vec3 albedo : source_color = vec3(0.5);
uniform vec3 glow : source_color = vec3(0.0);
uniform float metal = 0.0;
uniform float rough = 0.5;

void fragment() {
	ALBEDO = albedo;
	METALLIC = metal;
	ROUGHNESS = rough;
	EMISSION = glow;
}
