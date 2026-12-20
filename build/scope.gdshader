shader_type canvas_item;
// Looking through a gun's sights, for build/crosshair.gd. A rail gun has a scope: coated glass with a compass dial on it, in a
// machined ring, with a dim view round that. The others just darken towards the edges.
render_mode unshaded;

uniform float shown = 0.0; // 0 to 1
uniform float round_one = 0.0; // 1 for the rail gun's scope
uniform vec2 screen = vec2(1920.0, 1080.0);
uniform float bearing = 0.0; // degrees
uniform vec2 sway = vec2(0.0); // how the view is swinging: the shadow in the tube lags behind it

const float GLASS = 0.84; // where the glass ends, with 1 at the top and bottom of the screen
const float RING = 0.95; // and the ring round it
const vec3 LIT = vec3(0.30, 0.80, 1.0);

float band(float at, float from, float to, float soft) {
	return smoothstep(from - soft, from + soft, at) * (1.0 - smoothstep(to - soft, to + soft, at));
}

// Marks every so many degrees, this wide.
float marks(float degrees_, float every, float wide, float soft) {
	float off = abs(fract(degrees_ / every + 0.5) - 0.5) * every;
	return 1.0 - smoothstep(wide - soft, wide + soft, off);
}

void over(inout vec4 under, vec3 color, float cover) {
	float all = cover + under.a * (1.0 - cover);
	under.rgb = mix(under.rgb * under.a, color, cover) / max(all, 0.0001);
	under.a = all;
}

vec4 scope(vec2 p, float pixel) {
	float far = length(p);
	vec2 out_ = p / max(far, 0.0001);
	float angle = degrees(atan(p.x, -p.y)); // clockwise from the top
	float soft = pixel * 0.75;
	float turn = degrees(pixel / max(far, 0.1)) * 0.75; // a pixel, as an angle
	vec4 c = vec4(0.0);

	// The view outside it, and the shadow the ring throws on that
	over(c, vec3(0.0), smoothstep(GLASS, RING, far) * (0.52 + 0.30 * exp(-max(far - RING, 0.0) * 9.0)));

	if (far < GLASS + soft) {
		// The glass: the tube's shadow creeping in from the side, a blue coating at the rim, and light caught on it
		float deep = length(p - sway);
		over(c, vec3(0.0, 0.004, 0.010), smoothstep(GLASS - 0.20, GLASS + 0.02, deep) * 0.80);
		over(c, vec3(0.05, 0.25, 0.55), smoothstep(0.45, GLASS, far) * 0.10);
		float caught = band(length(p - vec2(0.16, 0.20) + sway * 0.6), 0.86, 0.94, 0.035) * smoothstep(0.35, 0.95, dot(out_, normalize(vec2(-0.75, -0.65))));
		over(c, vec3(0.55, 0.80, 1.0), caught * 0.10);
		// The compass, turning with you, and the mark it's read against
		float at = angle + bearing;
		float fade = 0.35 + 0.65 * smoothstep(0.2, 1.0, abs(out_.y));
		float dial = marks(at, 5.0, 0.10, turn) * band(far, 0.790, 0.805, soft) * 0.55
			+ marks(at, 15.0, 0.16, turn) * band(far, 0.780, 0.805, soft) * 0.8
			+ marks(at, 45.0, 0.45, turn) * band(far, 0.768, 0.805, soft);
		over(c, LIT, clamp(dial, 0.0, 1.0) * fade * 0.75);
		over(c, LIT, band(far, 0.8085, 0.8105, soft) * 0.35 * fade);
		float wedge = step(p.y, 0.0) * (1.0 - smoothstep(-soft, soft, abs(p.x) - (0.764 - far) * 0.55)) * band(far, 0.735, 0.764, soft);
		over(c, vec3(1.0, 0.62, 0.22), wedge);
	}

	// The ring: turned metal, bevelled both sides, lit from the upper left
	float t = (far - GLASS) / (RING - GLASS);
	float ring = band(far, GLASS, RING, soft);
	if (ring > 0.0) {
		float light = dot(out_, normalize(vec2(-0.55, -0.85)));
		float slope = smoothstep(0.78, 0.84, t) - (1.0 - smoothstep(0.14, 0.20, t));
		float grain = fract(sin(floor(t * 46.0) * 12.99) * 43758.5);
		vec3 metal = vec3(0.034, 0.038, 0.045) * (0.85 + 0.3 * grain);
		metal *= 1.0 + 0.45 * pow(abs(light), 6.0); // the sheen turned metal has
		metal += vec3(0.14, 0.16, 0.19) * max(light * slope, 0.0) + vec3(0.02) * abs(slope);
		// Grips cut in the outside, in four runs
		float run = band(abs(mod(angle + 45.0, 90.0) - 45.0), -1.0, 22.0, turn);
		float cut = marks(angle, 4.0, 1.0, turn) * run * smoothstep(0.64, 0.66, t);
		metal *= 1.0 - 0.75 * cut;
		// A seam, and screws with a hex in each
		metal *= 1.0 - 0.6 * band(t, 0.56, 0.585, soft / (RING - GLASS));
		float near = (mod(angle + 22.5 + 22.5, 45.0) - 22.5);
		vec2 screw = vec2(radians(near) * far, far - (GLASS + 0.37 * (RING - GLASS))) / 0.0135;
		float head = length(screw);
		float hex = max(abs(screw.x), abs(screw.x) * 0.5 + abs(screw.y) * 0.866);
		float rough = soft / 0.0135;
		metal = mix(metal, vec3(0.085, 0.09, 0.10) * (1.0 - 0.35 * screw.y * out_.y), 1.0 - smoothstep(1.0 - rough, 1.0 + rough, head));
		metal *= 1.0 - 0.6 * band(head, 1.0, 1.25, rough);
		metal *= 1.0 - 0.9 * (1.0 - smoothstep(0.5 - rough, 0.5 + rough, hex));
		// Slits of light either side, as on the gun
		float side = abs(abs(angle) - 90.0);
		float slit = band(t, 0.31, 0.43, soft / (RING - GLASS)) * (1.0 - smoothstep(12.0 - turn, 12.0 + turn, side)) * (1.0 - marks(side + 2.0, 4.0, 0.35, turn));
		metal = mix(metal, LIT * 1.1, slit);
		metal += LIT * 0.10 * exp(-abs(t - 0.37) * 9.0) * (1.0 - smoothstep(11.0, 17.0, side));
		over(c, metal, ring);
	}
	over(c, LIT, band(far, GLASS - 0.0035, GLASS - 0.0010, soft) * 0.55);
	return c;
}

void fragment() {
	vec2 p = (UV - 0.5) * screen / screen.y * 2.0; // 1 at the top and bottom edges
	float grow = mix(1.7, 1.0, shown); // it closes in as you zoom
	vec4 tube = round_one > 0.5 ? scope(p / grow, 2.0 / screen.y / grow) : vec4(0.0);
	vec2 q = abs(UV - 0.5) * 2.0;
	float edges = smoothstep(0.55, 1.45, length(pow(q, vec2(2.2)))) * 0.85;
	COLOR = round_one > 0.5 ? vec4(tube.rgb, tube.a * shown) : vec4(vec3(0.0), edges * shown);
}
