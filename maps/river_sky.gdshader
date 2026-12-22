shader_type sky;
// The river map's sky: a photo of a partly cloudy sky (maps/textures/sky.webp, from Poly Haven's
// kloofendal_48d_partly_cloudy_puresky, see asset_licenses.txt), turned so its sun is where ours is, fading into the haze
// at the horizon. It's only the top of the photo, down to a little under the horizon. Nothing in it moves, so reflections
// needn't be worked out again.
#include "res://maps/haze.gdshaderinc"
uniform sampler2D photo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap; // for the wisps in the veil

void sky() {
	COLOR = photo_sky(photo, EYEDIR, 0.0); // full size: its mipmaps would show a seam where the photo's edges meet
	if (veil > 0.0 && EYEDIR.y > 0.0) {
		vec2 up_there = EYEDIR.xz / (EYEDIR.y + 0.12);
		float wisps = textureLod(noise, up_there * vec2(0.052, 0.075), 0.0).r * 0.6 + textureLod(noise, up_there * 0.17 + 0.3, 0.0).r * 0.28 + textureLod(noise, up_there * 0.61 + 0.7, 0.0).r * 0.12;
		COLOR = mix(COLOR, max(COLOR, vec3(1.50, 1.47, 1.42)), smoothstep(0.40, 0.70, wisps) * 0.8 * veil * smoothstep(0.0, 0.2, EYEDIR.y));
	}
}
