shader_type canvas_item;
render_mode unshaded;
// Wide sheets of colour that glide across the screen from the left, each over the one before, and off again (build/curtain.gd).
// They're all one long strip: only how far it's come ever changes. Ahead of the first sheet and behind the last there's nothing.

uniform vec2 view = vec2(1600.0, 900.0);
uniform float travel = -1.0; // how far the first edge has come, in screen heights
uniform float drift = 0.0;   // the slow swaying of the edges, in seconds
uniform float dark = 1.0;    // whether there's the dark ahead of it, rather than the game

// The five colours (LOOKS in build/curtain.gd), by what each is for
uniform vec3 colors[5];
const int DARK = 0; // what the lettering's on
const int DEEP = 1;
const int MID = 2;
const int BROAD = 3; // the widest there is while it waits
const int LINE = 4; // the thin bright ones, at the edges

// How strongly the ground's marked on them, if at all: rock on the broad and deep ones, grass on the others. It's to be felt more
// than seen.
uniform float marked = 0.0;
uniform sampler2D ground : repeat_enable, filter_linear_mipmap; // tools/make_curtain_ground.py

const int SHEETS = 12;
// How far behind the first each one's edge is, and what colour it is. The long dark one in the middle is what the lettering's on.
const float BEHIND[SHEETS] = { 0.0, 0.035, 0.36, 0.50, 0.98, 1.36, 1.47, 1.775, 1.80, 3.42, 3.66, 3.92 };
const float LAST = 3.955; // where they end
const int COLOR_OF[SHEETS] = { LINE, BROAD, MID, DARK, DEEP, MID, BROAD, LINE, DARK, DEEP, MID, LINE };

// Straight, with two bends in it that are only just rounded. Each sheet's are a little further along than the last's, so they widen
// and narrow against each other.
float bend(float y) {
	return sqrt(y * y + 0.004);
}

float curve(float y, float which) {
	float slow = drift * 0.32;
	float high = 0.34 + 0.075 * sin(slow + which * 0.60);
	float low = 0.80 + 0.060 * sin(slow * 1.3 + 1.0 + which * 0.50);
	return 0.56 * y - 0.17 * bend(y - high) + 0.11 * bend(y - low);
}

void fragment() {
	float unit = max(view.y, view.x / 1.9); // the screen's height, or on a very wide one, enough for it to reach right across
	vec2 at = UV * view / unit;
	float fine = 1.0 / unit;

	vec3 color = colors[DARK] * 0.45;
	float solid = dark;
	for (int i = 0; i < SHEETS; i++) {
		// How far inside this sheet's edge it is. Steep curves are nearer than they look, so it's measured squarely.
		float inside = travel - BEHIND[i] - at.x - curve(at.y, float(i));
		vec2 on = vec2(inside, at.y);
		inside /= length(vec2(dFdx(inside), dFdy(inside))) * unit;
		float cover = clamp(inside / fine + 0.5, 0.0, 1.0);
		// Its shadow, on what it's sliding over
		float shade = 0.26 * exp(min(inside, 0.0) * 9.0) + 0.16 * exp(min(inside, 0.0) * 60.0);
		color *= 1.0 - shade * (1.0 - cover);
		if (i == 0) {
			solid = max(solid, max(cover, shade * 0.75));
			if (dark < 0.5) color = mix(vec3(0.0), color, cover);
		}
		vec3 sheet = colors[COLOR_OF[i]];
		if (marked > 0.0 && COLOR_OF[i] != LINE) {
			vec2 marks = texture(ground, on * 0.80 + vec2(float(i) * 0.37, float(i) * 0.23)).rg - 0.5;
			bool rock = COLOR_OF[i] == BROAD || COLOR_OF[i] == DEEP;
			sheet *= 1.0 + marked * (rock ? marks.r : marks.g);
		}
		// Light falls off softly across it from the edge, where it curls up a little
		sheet *= 0.90 + 0.10 * exp(-max(inside, 0.0) * 3.0) + 0.03 * sin(at.y * 2.0 + float(i) * 1.3 + drift * 0.2);
		sheet += sheet * 0.14 * exp(-max(inside, 0.0) * 200.0);
		color = mix(color, sheet, cover);
	}
	// And the end of the last one, with what's behind showing after it
	float gone = travel - LAST - at.x - curve(at.y, float(SHEETS));
	gone /= length(vec2(dFdx(gone), dFdy(gone))) * unit;
	solid *= 1.0 - clamp(gone / fine + 0.5, 0.0, 1.0);

	// The least bit of grain, or the wide soft shadows show up as stripes
	color += (fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715)))) - 0.5) / 255.0 * 1.5;
	COLOR = vec4(color, solid);
}
