shader_type spatial;
render_mode skip_vertex_transform;
// The canyon's ground (tools/build_canyon.gd). Grass lies on what's flat, worn to dirt in patches and along the tracks, with
// rubble at the foot of cliffs, rock on what's steep and sand by the water. Whatever you could recognise, clumps, dry patches,
// layers and cracks in the rock, stains, is worked out from where it is, with noise, so no two places are alike. The pictures
// only give it its grain, and pieces of them are shuffled about so they don't show as tiles. Which way the ground faces
// overall, and where the sun gets to, were worked out when the map was built, so they're the same from any distance. So was the
// widest of the noise (patterns), and from FAR on all of the ground is one picture (whole), and only the rock's worked out.
#include "res://maps/haze.gdshaderinc"
#include "res://maps/sun.gdshaderinc"

uniform sampler2D noise : repeat_enable, filter_linear_mipmap_anisotropic; // tools/make_ground_noise.py: clouds, blobs, cracks, speckle
uniform sampler2D grass_look : source_color, repeat_enable, filter_linear_mipmap_anisotropic; // its alpha is how high it is
uniform sampler2D grass_bumps : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rock_look : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rock_bumps : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D gravel_look : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D gravel_bumps : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rubble_look : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rubble_bumps : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D cover : repeat_disable, filter_linear_mipmap; // bare dirt, rubble, how far it is to a track, up to 12 m, and how worn that is
uniform sampler2D baked : repeat_disable, filter_linear_mipmap; // which way it faces, x and z; how high the shade reaches; how open it is
uniform sampler2D kinds : repeat_disable, filter_linear_mipmap; // rock, sand, nothing, and how level it is
uniform sampler2D patterns : repeat_disable, filter_linear_mipmap; // blobs 100 m apart, how dry, clouds of about 30 m, and of 6 m
uniform sampler2D whole : source_color, repeat_disable, filter_linear_mipmap; // the ground from far off, and how much of it is rock
#include "res://maps/yard_look.gdshaderinc"
uniform vec2 middle; // of the map, in the world
uniform float size = 1024.0;
uniform float pale = 0.0; // more: the dust's paler, and the roads palest
uniform sampler2D roads : repeat_disable, filter_linear_mipmap_anisotropic; // the yard's wheel marks: tools/make_yard_roads.py
uniform float lush = 0.0; // more: the grass is thicker and olive, and moss hangs down the cliffs
uniform float water = 17.0; // how high its surface is

const float FAR = 170.0; // metres
varying vec3 at;
varying float sunlit;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	NORMAL = VIEW_MATRIX[1].xyz;
}

// Two places to take a picture from, and how much of the second. Each patch of the ground has its own.
struct Pick {
	vec2 first;
	vec2 second;
	float mixed;
};

Pick pick(float blob) {
	float patches = blob * 5.0;
	float number = floor(patches);
	Pick p;
	p.first = fract(sin(number * vec2(12.99, 78.23)) * 437.58);
	p.second = fract(sin((number + 1.0) * vec2(12.99, 78.23)) * 437.58);
	p.mixed = smoothstep(0.38, 0.62, patches - number);
	return p;
}

// A picture, and its bumps if you're near enough to tell, shuffled that way.
void lay(sampler2D look, sampler2D bumps, vec2 uv, vec2 dx, vec2 dy, Pick p, bool bumpy, out vec4 colour, out vec2 bump) {
	colour = vec4(0.0);
	bump = vec2(0.0);
	if (p.mixed < 0.99) {
		colour = textureGrad(look, uv + p.first, dx, dy) * (1.0 - p.mixed);
		if (bumpy) {
			bump = (textureGrad(bumps, uv + p.first, dx, dy).rg * 2.0 - 1.0) * (1.0 - p.mixed);
		}
	}
	if (p.mixed > 0.01) {
		colour += textureGrad(look, uv + p.second, dx, dy) * p.mixed;
		if (bumpy) {
			bump += (textureGrad(bumps, uv + p.second, dx, dy).rg * 2.0 - 1.0) * p.mixed;
		}
	}
}

// The same, but each piece turned its own way too, for ground seen from above.
void strew(sampler2D look, sampler2D bumps, vec2 uv, vec2 dx, vec2 dy, Pick p, out vec4 colour, out vec2 bump) {
	colour = vec4(0.0);
	bump = vec2(0.0);
	for (int i = 0; i < 2; i++) {
		float part = i == 0 ? 1.0 - p.mixed : p.mixed;
		if (part > 0.01) {
			vec2 place = i == 0 ? p.first : p.second;
			float c = cos(place.x * 6.283);
			float s = sin(place.x * 6.283);
			mat2 turn = mat2(vec2(c, s), vec2(-s, c));
			vec2 to = turn * uv + place;
			vec2 to_dx = turn * dx;
			vec2 to_dy = turn * dy;
			colour += textureGrad(look, to, to_dx, to_dy) * part;
			vec2 b = textureGrad(bumps, to, to_dx, to_dy).rg * 2.0 - 1.0;
			b = vec2(b.x, -b.y) * turn; // turned back again
			bump += vec2(b.x, -b.y) * part;
		}
	}
}

// The rock from one side, with cracks through it.
void rock_side(vec2 uv, vec2 dx, vec2 dy, float weight, bool bumpy, inout vec4 look, inout vec2 bump) {
	Pick p = pick(textureGrad(noise, uv * 0.0013, dx * 0.0013, dy * 0.0013).g);
	vec4 colour;
	lay(rock_look, rock_bumps, uv * 0.085, dx * 0.085, dy * 0.085, p, bumpy, colour, bump);
	vec2 tall = vec2(0.011, 0.0052); // cracks run down more than along
	float crack = textureGrad(noise, uv * tall, dx * tall, dy * tall).b;
	colour *= mix(0.45, 1.0, smoothstep(0.0, 0.30, crack));
	look += colour * weight;
}

void fragment() {
	vec3 dx = dFdx(at);
	vec3 dy = dFdy(at);
	vec3 face = normalize(cross(dy, dx) + vec3(0.0, 1e-9, 0.0)); // the very triangle
	face *= face.y < 0.0 ? -1.0 : 1.0;
	vec2 on_map = ((at.xz - middle) / bigger + size * 0.5 + 0.5) / size;
	vec2 map_dx = dx.xz / bigger / size;
	vec2 map_dy = dy.xz / bigger / size;
	vec4 bake = texture(baked, on_map);
	vec3 n = normalize(vec3(bake.r, sqrt(max(1.0 - dot(bake.rg, bake.rg), 0.0025)), bake.g)); // and how the land lies there
	float away = -VERTEX.z;
	float far = smoothstep(FAR - 60.0, FAR, away); // 1: only the picture of the whole ground
	vec4 distantly = far > 0.0 ? textureGrad(whole, on_map, map_dx, map_dy) : vec4(0.0);
	if (far > 0.0 && (grass_green != 0.0 || grass_light != 1.0 || dirt_warm != 0.0 || dirt_light != 1.0)) { // that picture knows nothing of the sliders
		vec4 used = textureGrad(cover, on_map, map_dx, map_dy);
		float open = smoothstep(0.22, 0.82, max(used.r * bare_lots, (1.0 - smoothstep(3.0, 7.5, used.b * 12.0)) * used.a));
		distantly.rgb = mix(grass_tint(distantly.rgb), dirt_tint(distantly.rgb), open);
	}

	vec4 grass = vec4(0.344, 0.320, 0.117, 0.52); // what it comes to from far off
	float light = 0.26;
	vec2 grass_bump = vec2(0.0);
	vec4 wheels = vec4(0.5, 0.5, 0.5, 0.0);
	float much = distantly.a; // rock
	vec4 kind;
	vec4 worn;
	vec4 pattern;
	float tufts;
	if (far < 1.0 || much > 0.02) {
		kind = textureGrad(kinds, on_map, map_dx, map_dy);
		worn = textureGrad(cover, on_map, map_dx, map_dy);
		worn.r = min(worn.r * bare_lots, 1.0);
		pattern = textureGrad(patterns, on_map, map_dx, map_dy);
		pattern.a = mix(pattern.a, 0.5, smoothstep(70.0, 260.0, away)); // or it would show it repeats, from the sky
		tufts = (pattern.b - 0.5) * 0.55 + (pattern.a - 0.5) * 0.25;
		// Rock, where the map says so and wherever it's too steep for grass.
		much = max(kind.r, 1.0 - smoothstep(0.62, 0.84, kind.a));
		much = clamp(much + tufts * 1.4 * much * (1.0 - much), 0.0, 1.0);
	}
	if (far < 1.0 && much < 0.9) { // past that, no ground shows between the rock
		Pick p = pick(pattern.r);

		// Where it's worn away: a brown dust full of small stones, with ruts along the tracks, and rubble.
		float off = worn.b * 12.0 + tufts * 3.6; // metres from the middle of the track, its edge uneven
		float track = (1.0 - smoothstep(3.0, 7.5, off)) * worn.a;
		float rut = (1.0 - smoothstep(0.3, 1.5, abs(off - 2.3))) * track * (1.0 - lush);
		if (lush > 0.0) {
			wheels = textureGrad(roads, (at.xz - middle) / bigger / 640.0 + 0.5, dx.xz / bigger / 640.0, dy.xz / bigger / 640.0);
			wheels = vec4(mix(vec3(0.502, 0.502, 0.5), wheels.rgb, ruts_deep), min(wheels.a * puddles_lots, 1.0));
		}
		float bare = max(worn.r, track * (0.80 + 0.35 * max(smoothstep(0.0, 1.8, off), lush))); // some grass left between the ruts
		bare = clamp(bare + tufts * (1.6 - track) * bare * (1.5 - bare), 0.0, 1.0); // tufts and gaps

		// Grass, from above: olive, and dry and brown in clumps and blade by blade.
		float distant = smoothstep(45.0, 140.0, away); // far enough off, only its colour's left
		if (distant < 1.0 && bare < 0.95) {
			vec4 near;
			strew(grass_look, grass_bumps, at.xz * 0.42, dx.xz * 0.42, dy.xz * 0.42, p, near, grass_bump);
			near.rgb = max(mix(grass.rgb, near.rgb, mix(1.45, 1.0, smoothstep(15.0, 60.0, away))), vec3(0.01)); // more light and dark between the blades
			grass = mix(near, grass, distant);
			grass_bump *= 1.0 - distant;
		}
		light = dot(grass.rgb, vec3(0.33));
		float dry = smoothstep(0.10, 1.0, 0.02 + pattern.g * 0.84 + (0.52 - grass.a) * 1.3);
		grass.rgb = mix(grass.rgb, vec3(light), mix(0.3, 0.5, lush)) * mix(mix(vec3(0.225, 0.262, 0.23), vec3(0.250, 0.270, 0.205), lush), mix(vec3(0.325, 0.268, 0.25), vec3(0.355, 0.330, 0.270), lush), dry);
		grass.rgb = grass_tint(grass.rgb * (0.87 + pattern.b * 0.14 + pattern.a * 0.12));

		if (bare > 0.02) {
			vec4 dust;
			vec2 bump;
			strew(gravel_look, gravel_bumps, at.xz * 0.30, dx.xz * 0.30, dy.xz * 0.30, p, dust, bump);
			dust.rgb = mix(dust.rgb, vec3(dot(dust.rgb, vec3(0.33))), 0.4) * mix(vec3(0.80, 0.62, 0.45), vec3(0.96, 0.68, 0.45), pattern.b) * (0.84 + pattern.a * 0.20 + pattern.b * 0.10) * mix(1.0, 0.78, rut);
			dust.rgb = mix(dust.rgb, vec3(dot(dust.rgb, vec3(0.33))) * vec3(1.22, 0.97, 0.70), pale * 0.6) * (1.0 + pale * (0.10 + 0.16 * track));
			dust.rgb *= mix(1.0, clamp(wheels.b * 1.7 + 0.15, 0.45, 1.5), lush) * mix(1.0, 0.52, smoothstep(0.05, 0.5, wheels.a));
			dust.rgb = dirt_tint(dust.rgb);
			float is_bare = smoothstep(0.22, 0.82, bare + (dust.a - grass.a) * 2.2 * bare * (1.0 - bare));
			grass.rgb = mix(grass.rgb, dust.rgb, is_bare);
			grass.a = mix(grass.a, dust.a, is_bare);
			grass_bump = mix(grass_bump, bump, is_bare);
		}
		float stony = clamp(max(worn.g, bare * 0.42) * (1.0 - rut) + (pattern.a - 0.5) * 0.35 * worn.g, 0.0, 1.0);
		if (stony > 0.2) { // with less, not even its biggest stones show
			vec4 rubble;
			vec2 bump;
			strew(rubble_look, rubble_bumps, at.xz * 0.24, dx.xz * 0.24, dy.xz * 0.24, p, rubble, bump);
			rubble.rgb = mix(rubble.rgb, vec3(dot(rubble.rgb, vec3(0.33))), 0.35) * vec3(1.02, 0.82, 0.64) * (0.75 + pattern.a * 0.5);
			float is_rubble = smoothstep(0.40, 0.62, stony + (rubble.a - 0.35) * 2.2 * stony * (1.0 - stony)); // its big stones first
			grass.rgb = mix(grass.rgb, rubble.rgb, is_rubble);
			grass.a = mix(grass.a, rubble.a, is_rubble);
			grass_bump = mix(grass_bump, bump * 1.4, is_rubble);
		}
		float sand = smoothstep(0.3, 0.7, kind.g + (light - 0.12) * 1.2 * kind.g);
		grass.rgb = mix(grass.rgb, vec3(0.21, 0.165, 0.115) * mix(0.75, 1.25, clamp(light * 4.0, 0.0, 1.0)) * (0.8 + pattern.a * 0.4), sand);
	}
	grass.rgb = mix(grass.rgb, distantly.rgb, far);
	grass_bump *= 1.0 - far;

	// The rock. Its edge follows the bumps of both.
	vec4 rock = vec4(0.0);
	vec3 bumps = vec3(grass_bump.x, 0.0, -grass_bump.y) * 0.7;
	float is_rock = 0.0;
	if (much > 0.02) {
		float top = smoothstep(0.50, 0.85, face.y);
		// Which side it's seen from: mostly how the whole cliff lies, and partly the triangle, so none of them is smeared.
		// From far off it's nearly always just one of them.
		vec2 sides = pow(abs(normalize(n.xz + 1e-4)) * 0.6 + abs(normalize(face.xz + 1e-4)) * 0.4, vec2(mix(4.0, 14.0, far)));
		sides /= sides.x + sides.y;
		float least = mix(0.01, 0.12, far); // not worth looking up
		float bumpiness = 1.0 - smoothstep(200.0, 320.0, away);
		bool bumpy = bumpiness > 0.0;
		vec3 rock_bump = vec3(0.0);
		vec2 bump = vec2(0.0);
		float sum = 0.0;
		float w = sides.x * (1.0 - top);
		if (w > least) {
			rock_side(vec2(at.z, -at.y), vec2(dx.z, -dx.y), vec2(dy.z, -dy.y), w, bumpy, rock, bump);
			rock_bump += vec3(0.0, bump.y, bump.x) * w;
			sum += w;
		}
		w = sides.y * (1.0 - top);
		if (w > least) {
			rock_side(vec2(at.x, -at.y), vec2(dx.x, -dx.y), vec2(dy.x, -dy.y), w, bumpy, rock, bump);
			rock_bump += vec3(bump.x, bump.y, 0.0) * w;
			sum += w;
		}
		if (top > least) {
			rock_side(at.xz, dx.xz, dy.xz, top, bumpy, rock, bump);
			rock_bump += vec3(bump.x, 0.0, -bump.y) * top;
			sum += top;
		}
		rock /= sum;
		rock_bump *= bumpiness / sum;
		is_rock = smoothstep(0.35, 0.65, much + (rock.a - grass.a) * 1.6 * much * (1.0 - much));
		bumps = mix(bumps, rock_bump * 1.1, is_rock);

		// It lies in layers, each its own colour, that rise and fall a little along the cliff.
		float level = at.y + (pattern.g * 0.84 - 0.03 - pattern.b * 0.28) * 28.0 + pattern.b * 2.5;
		vec4 layer = textureGrad(noise, vec2(level * 0.0135, 0.37 + (at.x + at.z) * 0.00021), vec2(dx.y * 0.0135, 0.0), vec2(dy.y * 0.0135, 0.0));
		rock.rgb *= mix(vec3(0.62, 0.64, 0.66), vec3(0.98, 0.90, 0.80), layer.r) * (0.80 + layer.a * 0.40);
		// What's grown and run down it: rust and dark water in streaks, pale lichen in spots, moss where it's level enough.
		vec4 run = textureGrad(noise, at.xz * 0.047 + at.y * vec2(0.0021, 0.0013), dx.xz * 0.047, dy.xz * 0.047);
		vec4 spots = textureGrad(noise, at.xz * 0.031 + at.y * vec2(0.027, -0.023), dx.xz * 0.031 + dx.y * vec2(0.027, -0.023), dy.xz * 0.031 + dy.y * vec2(0.027, -0.023));
		rock.rgb *= mix(1.0, 0.62, smoothstep(0.62, 0.92, run.r));
		rock.rgb = mix(rock.rgb, rock.rgb * vec3(1.35, 0.82, 0.55), smoothstep(0.60, 0.95, run.a) * smoothstep(0.45, 0.8, spots.r) * 0.7);
		rock.rgb = mix(rock.rgb, vec3(0.27, 0.275, 0.19) * (0.5 + rock.a), smoothstep(0.72, 0.95, spots.a) * smoothstep(0.35, 0.75, pattern.b) * 0.5);
		rock.rgb = mix(rock.rgb, vec3(0.19, 0.14, 0.095) * (0.4 + rock.a), smoothstep(0.30, 0.80, kind.a + (0.6 - rock.a) * 0.7 + tufts * 0.5) * max(worn.g, 0.35) * 0.8); // soil washed over it
		rock.rgb = mix(rock.rgb, vec3(0.085, 0.08, 0.032) * (0.5 + rock.a), min(smoothstep(0.45, 0.85, kind.a + tufts * 0.6) * 0.6 * moss_lots, 1.0));
		float hangs = smoothstep(0.50, 0.86, run.r * 0.24 + spots.r * 0.50 + kind.a * 0.55 + (rock.a - 0.5) * 0.7);
		rock.rgb = mix(rock.rgb, mix(vec3(0.062, 0.065, 0.036), vec3(0.098, 0.096, 0.055), run.a) * (0.5 + rock.a), min(hangs * lush * 0.6 * moss_lots, 1.0));
		rock.rgb *= rock_light;
	}
	bumps += vec3(wheels.r - 0.502, 0.0, wheels.g - 0.502) * 3.0 * (1.0 - is_rock) * (1.0 - far);
	float pool = smoothstep(0.70, 0.92, wheels.a) * (1.0 - is_rock) * (1.0 - far); // a puddle: flat, dark, and the sky in it
	bumps *= 1.0 - pool;
	float wet = 1.0 - smoothstep(0.1, 0.9, at.y - water + (light - 0.12) * 2.0); // along the waterline
	ALBEDO = mix(grass.rgb, rock.rgb, is_rock) * mix(0.55, 1.0, bake.a) * mix(1.0, 0.55, wet);
	ALBEDO *= mix(1.0, 0.35, pool);
	ROUGHNESS = mix(mix(0.95, 0.5, max(wet, smoothstep(0.1, 0.5, wheels.a) * 0.6)), mix(0.04, 0.16, lush), pool);
	SPECULAR = mix(0.15, mix(0.5, 0.26, lush), pool);
	float shut = shut_in(at.xz); // under bushes, and at the foot of rocks and whatever stands here
	ALBEDO *= 1.0 - 0.42 * shut;
	AO = bake.a * (1.0 - 0.55 * shut);
	NORMAL = normalize((VIEW_MATRIX * vec4(n + bumps, 0.0)).xyz);
	FOG = haze(at, CAMERA_POSITION_WORLD, mist_patchy(texture(noise, mist_at(at, TIME)).r));
	sunlit = smoothstep(-1.2, 1.2, at.y + 0.4 - high_up(bake.b)) * under_clouds(noise, at, TIME) * under_sun(at);
}

void light() {
	float shade = LIGHT_IS_DIRECTIONAL ? min(ATTENUATION, sunlit) : ATTENUATION; // robots' shadows are the game's own
	float facing = dot(NORMAL, LIGHT);
	DIFFUSE_LIGHT += clamp(facing, 0.0, 1.0) * shade * LIGHT_COLOR / PI;
	if (LIGHT_IS_DIRECTIONAL) { // and what bounces back off the sunny ground, so cliffs in the shade aren't black
		DIFFUSE_LIGHT += (0.6 - 0.4 * facing) * (1.0 - shade * clamp(facing, 0.0, 1.0)) * 0.16 * LIGHT_COLOR / PI;
	}
}
