shader_type sky;
// The river map's sky: a photo of a partly cloudy sky (maps/textures/sky.webp, from Poly Haven's
// kloofendal_48d_partly_cloudy_puresky, see asset_licenses.txt), turned so its sun is where ours is, fading into the haze
// at the horizon. It's only the top of the photo, down to a little under the horizon. Nothing in it moves, so reflections
// needn't be worked out again.
#include "res://maps/haze.gdshaderinc"
uniform sampler2D photo : source_color, filter_linear_mipmap, repeat_enable;

void sky() {
	COLOR = photo_sky(photo, EYEDIR, 0.0); // full size: its mipmaps would show a seam where the photo's edges meet
}
