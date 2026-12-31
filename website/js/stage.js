// Draws the game's own robots and parts, straight from its models: no libraries, just WebGL. tools/make_website.py makes what it loads.
// Light chassis: white blocks in no tier's colour, in the shape of the other four (LIKE in build/tiers.gd)
const WHITE = [0.75, 0.75, 0.78], light = kind => kind >= 20 && kind <= 23, isCube = kind => kind % 100 == 1 || kind == 20;
// A robot is a list of parts, each with a place of its own, so it can be put together, pulled apart, shot to bits and grown back.

const ASSETS = new URL("../assets/", import.meta.url);
const calm = matchMedia("(prefers-reduced-motion: reduce)");
const kept = new Map();
const get = (what, as) => {
	if (!kept.has(what)) kept.set(what, fetch(new URL(what, ASSETS)).then(r => { if (!r.ok) throw new Error(what); return r[as](); }));
	return kept.get(what);
};
export const models = () => get("models.json", "json");
export const robots = () => get("robots.json", "json");
export const parts = () => get("parts.json", "json");
/** A robot somebody's built, for Stage.robot, from what the accounts service has of it: 7 bytes a part, as _ride in net/match.gd writes them. */
export const built = async told => {
	const [all, { paint }] = await Promise.all([get("places.json", "json"), models()]), raw = Uint8Array.from(atob(told), c => c.charCodeAt(0)), list = [], cubes = new Set();
	for (let i = 0; i + 7 <= raw.length; i += 7) list.push({ cell: [raw[i] - 128, raw[i + 1] - 128, raw[i + 2] - 128], kind: raw[i + 3] + raw[i + 4] * 256, colour: raw[i + 5], rot: raw[i + 6] });
	for (const p of list) if (isCube(p.kind)) cubes.add(p.cell.join());
	const hidden = ([x, y, z]) => [[1, 0, 0], [-1, 0, 0], [0, 1, 0], [0, -1, 0], [0, 0, 1], [0, 0, -1]].every(([a, b, c]) => cubes.has([x + a, y + b, z + c].join()));
	return { models: all.models, turns: all.turns, parts: list.filter(p => all.places[p.kind]?.[p.rot]).map(({ cell, kind, colour, rot }) => [kind, cell, isCube(kind) && hidden(cell) ? 1 : 0,
		all.accented.includes(kind % 100) ? all.palette[colour] ?? all.palette[0] : light(kind) ? WHITE : paint[Math.floor(kind / 100)], all.places[kind][rot].map(([m, t, x, y, z]) => [m, t, x - cell[1] / 2, y + cell[2] / 2, z + cell[0] / 2])]) };
};

// --- Sums. A matrix is 12 numbers: three columns that turn, then where it is.
const mul = (a, b) => {
	const o = new Array(12);
	for (let c = 0; c < 4; c++) for (let r = 0; r < 3; r++)
		o[c * 3 + r] = a[r] * b[c * 3] + a[3 + r] * b[c * 3 + 1] + a[6 + r] * b[c * 3 + 2] + (c == 3 ? a[9 + r] : 0);
	return o;
};
const at = (x, y, z) => [1, 0, 0, 0, 1, 0, 0, 0, 1, x, y, z];
const turn = (x, y, z, by) => {
	const l = Math.hypot(x, y, z) || 1, c = Math.cos(by), s = Math.sin(by), k = 1 - c;
	x /= l; y /= l; z /= l;
	return [c + x * x * k, y * x * k + z * s, z * x * k - y * s, x * y * k - z * s, c + y * y * k, z * y * k + x * s, x * z * k + y * s, y * z * k - x * s, c + z * z * k, 0, 0, 0];
};
const size = s => [s, 0, 0, 0, s, 0, 0, 0, s, 0, 0, 0];
const full = (a, b) => { // two whole 4x4s
	const o = new Float32Array(16);
	for (let c = 0; c < 4; c++) for (let r = 0; r < 4; r++) for (let i = 0; i < 4; i++) o[c * 4 + r] += a[i * 4 + r] * b[c * 4 + i];
	return o;
};
const look = (eye, to) => {
	let z = [eye[0] - to[0], eye[1] - to[1], eye[2] - to[2]]; const l = Math.hypot(...z); z = z.map(v => v / l);
	let x = [z[2], 0, -z[0]]; const m = Math.hypot(...x) || 1; x = x.map(v => v / m);
	const y = [z[1] * x[2] - z[2] * x[1], z[2] * x[0] - z[0] * x[2], z[0] * x[1] - z[1] * x[0]];
	const d = v => -(v[0] * eye[0] + v[1] * eye[1] + v[2] * eye[2]);
	return new Float32Array([x[0], y[0], z[0], 0, x[1], y[1], z[1], 0, x[2], y[2], z[2], 0, d(x), d(y), d(z), 1]);
};
const lens = (fov, wide, near, far) => { const f = 1 / Math.tan(fov / 2), n = 1 / (near - far); return new Float32Array([f / wide, 0, 0, 0, 0, f, 0, 0, 0, 0, (far + near) * n, -1, 0, 0, 2 * far * near * n, 0]); };
const flat = (r, near, far) => new Float32Array([1 / r, 0, 0, 0, 0, 1 / r, 0, 0, 0, 0, -2 / (far - near), 0, 0, 0, -(far + near) / (far - near), 1]);
const ease = (now, to, rate, dt) => now + (to - now) * (1 - Math.exp(-rate * dt));

// --- Shaders
const PLACE = `#version 300 es
precision highp float;
layout(location=0) in vec4 p; layout(location=1) in vec4 n; layout(location=2) in vec2 t;
layout(location=3) in vec3 m0; layout(location=4) in vec3 m1; layout(location=5) in vec3 m2; layout(location=6) in vec3 m3;
layout(location=7) in vec4 paint; layout(location=8) in vec2 more;
uniform vec3 low, high; uniform vec4 uvs; uniform mat4 view, sun;
out vec3 world, normal; out vec2 uv; out vec4 vPaint; out vec2 vMore; out vec4 shade;
void main() {
	vec3 a = mix(low, high, p.xyz);
	mat3 r = mat3(m0, m1, m2);
	world = r * a + m3; normal = r * n.xyz; uv = mix(uvs.xy, uvs.zw, t); vPaint = paint; vMore = more;
	shade = sun * vec4(world, 1.0);
	gl_Position = view * vec4(world, 1.0);
}`;
const PAINT = `#version 300 es
precision highp float;
in vec3 world, normal; in vec2 uv; in vec4 vPaint; in vec2 vMore; in vec4 shade;
uniform int kind; uniform sampler2D color, extra, bump; uniform highp sampler2DShadow dark; uniform vec3 eye, light, glow; uniform float time, still; uniform vec4 pane;
out vec4 o;
float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float noise(vec2 p) { vec2 i = floor(p), f = p - i; f = f * f * (3.0 - 2.0 * f); return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), f.x), f.y); }
vec3 room(vec3 d, float rough) { // what shiny things have to reflect: a dim hangar with two long lamps and an amber one low down
	float soft = mix(0.05, 0.6, rough);
	vec3 c = mix(vec3(0.035, 0.042, 0.052), vec3(0.20, 0.24, 0.29), smoothstep(-0.5, 0.9, d.y));
	c += vec3(0.9, 0.97, 1.05) * smoothstep(soft, 0.0, abs(d.x - 0.35)) * smoothstep(0.1, 0.7, d.y) * mix(2.6, 0.7, rough);
	c += vec3(0.25, 0.75, 1.0) * smoothstep(soft, 0.0, abs(d.z + 0.55)) * smoothstep(0.9, 0.0, abs(d.y - 0.1)) * mix(1.4, 0.35, rough);
	c += vec3(0.6, 0.3, 0.1) * smoothstep(soft, 0.0, abs(d.z - 0.7)) * smoothstep(0.5, 0.0, abs(d.y + 0.05)) * mix(0.9, 0.22, rough);
	return c;
}
vec3 lit(vec3 N, vec3 V, vec3 L, vec3 c, vec3 f0, vec3 base, float rough) {
	vec3 H = normalize(L + V); float nl = max(dot(N, L), 0.0), nh = max(dot(N, H), 0.0), nv = max(dot(N, V), 0.05), a = rough * rough, k = a * a;
	float d = nh * nh * (k - 1.0) + 1.0;
	float g = 0.25 / mix(nl * nv, 1.0, 0.5);
	return (base + (f0 + (1.0 - f0) * pow(1.0 - max(dot(H, V), 0.0), 5.0)) * min(k / (3.14 * d * d), 40.0) * g) * nl * c;
}
void main() {
	vec3 N = normalize(normal), V = normalize(eye - world);
	if (dot(N, V) < 0.0) N = -N;
	vec3 base = vec3(0.4), lamp = vec3(0.0); float rough = 0.45, metal = 0.1, seen = 1.0;
	if (kind == 0 || kind == 1) {
		vec3 q = texture(bump, uv).xyz * 2.0 - 1.0;
		vec3 dx = dFdx(world), dy = dFdy(world); vec2 ux = dFdx(uv), uy = dFdy(uv);
		vec3 a = cross(dy, N), b = cross(N, dx), T = a * ux.x + b * uy.x, B = a * ux.y + b * uy.y;
		float big = max(dot(T, T), dot(B, B));
		if (big > 0.0) N = normalize(mat3(T / sqrt(big), -B / sqrt(big), N) * vec3(q.xy, max(q.z, 0.2)));
	}
	if (kind == 0) {
		vec3 e = texture(extra, uv).rgb;
		base = texture(color, uv).rgb * mix(vec3(1.0), vPaint.rgb, e.r); rough = clamp(e.g, 0.12, 1.0); metal = e.b;
	} else if (kind == 1) {
		vec3 m = texture(color, uv).rgb;
		base = mix(vec3(0.91, 0.905, 0.89) * vPaint.rgb * mix(0.93, 1.04, fract(vMore.y * 7.31)), vec3(0.06, 0.052, 0.045), clamp(m.r * 0.3 + m.g * 0.85, 0.0, 0.85));
		rough = 0.5; metal = 0.0;
	} else if (kind == 2) { base = glow * 0.2; lamp = glow * 2.6; }
	else if (kind == 3) { base = vec3(0.3, 0.1, 0.0); lamp = vec3(1.0, 0.33, 0.04) * 2.4; }
	else if (kind == 4) { // an electroplate's pane
		vec2 at = vec2(uv.x, 1.0 - uv.y), blocks = at * 2.0; // metres on the plate laid flat, so the triangles go over its folds (build/plate_pane.gdshader)
		float in_by = max(texture(color, (uv - pane.xy) / (pane.zw - pane.xy)).r - 0.01, 0.0), across = 0.13;
		vec2 p = vec2(at.x - at.y / 1.7320508, at.y * 2.0 / 1.7320508) / across, f = fract(p);
		bool upper = f.x + f.y > 1.0;
		float off = (upper ? min(min(1.0 - f.x, 1.0 - f.y), f.x + f.y - 1.0) : min(min(f.x, f.y), 1.0 - f.x - f.y)) * 0.866 * across;
		float pixel = max(max(length(dFdx(at)), length(dFdy(at))), 0.0002);
		float line = 1.0 - smoothstep(0.0012, 0.0012 + max(pixel * 1.4, 0.0025), off);
		line = mix(line, 0.1, smoothstep(0.25, 0.7, pixel * 1.4 / across)); // too far off to see the lines
		float chance = hash(floor(p) * 2.0 + (upper ? 1.0 : 0.0)), facet = 0.55 + 0.9 * (0.5 + 0.5 * sin(chance * 6.2832 + time * (0.4 + chance * 0.5)));
		vec2 span = 2.0 - pane.wy * 2.0; // its bottom and top, in blocks
		float front = mix(span.x - 0.2, span.y + 1.35, mod(time, 1.3) / 1.1), middle = (floor(p.y) + (upper ? 2.0 : 1.0) / 3.0) * across * 1.7320508;
		vec2 behind = vec2(front - middle, front - blocks.y), swept = smoothstep(vec2(0.0), vec2(0.12), behind) * exp(-max(behind, vec2(0.0)) * 3.55);
		float hot = 1.0 - smoothstep(0.0315, 0.09, in_by), spill = exp(-in_by * 2.6), facing = clamp(dot(N, V), 0.0, 1.0);
		vec2 low = blocks + fract(vMore.y * 0.618) * 40.0, bent = low + 0.7 * vec2(noise(low * 0.9 + time * 0.10), noise(low * 0.9 + 7.3 - time * 0.08));
		float cloud = noise(bent * 1.1 + vec2(time * 0.06, 0.0)) * 0.65 + noise(bent * 2.7 - vec2(0.0, time * 0.11)) * 0.35;
		vec3 hue = vec3(0.10, 0.55, 1.0), body = hue * sqrt(hue), pale = mix(hue, vec3(1.0), 0.18);
		lamp = body * 0.20 * (0.45 + 1.1 * cloud) * facet + hue * 0.55 * line * (0.55 + 0.7 * cloud + 0.8 * spill);
		lamp += hue * 0.38 * (pow(1.0 - abs(cloud * 2.0 - 1.0), 7.0) * 0.55 + pow(1.0 - facing, 3.0) * 0.5) + body * 0.38 * spill + pale * hot;
		lamp += hue * 0.42 * swept.x * (0.6 + 0.4 * facet) + pale * 0.9 * swept.y * line;
		lamp *= 0.4; base = body * 0.09 + 0.005; rough = 0.32; metal = 0.0; // this picture's brighter than the game's
	} else if (kind == 5) { // the arcs of a tesla blade
		float s = sin(uv.y * 60.0 - time * 14.0 + uv.x * 6.28) * sin(uv.y * 23.0 + time * 9.0);
		lamp = mix(glow * 2.0, vec3(0.8, 0.97, 1.0) * 2.6, 0.45 + 0.4 * s); base = vec3(0.0); seen = 0.85;
	}
	float hurt = vMore.x; base *= 1.0 - 0.82 * hurt; lamp *= 1.0 - hurt;
	vec3 s = shade.xyz * 0.5 + 0.5; float sunny = 0.0;
	for (int i = 0; i < 4; i++) sunny += texture(dark, vec3(s.xy + vec2(float(i & 1) - 0.5, float(i >> 1) - 0.5) / 900.0, s.z - 0.0022)) * 0.25;
	vec3 f0 = mix(vec3(kind == 4 ? 0.004 : 0.04), base, metal), d = base * (1.0 - metal) / 3.14;
	vec3 c = lit(N, V, light, vec3(3.3, 3.25, 3.15) * sunny, f0, d, rough);
	c += lit(N, V, normalize(vec3(-0.7, 0.25, -0.65)), vec3(0.35, 1.5, 2.3), f0, d, rough);
	c += lit(N, V, normalize(vec3(0.75, 0.05, 0.6)), vec3(0.4, 0.2, 0.08), f0, d, rough);
	c += base * (1.0 - metal) * mix(vec3(0.035, 0.04, 0.05), vec3(0.17, 0.205, 0.25), N.y * 0.5 + 0.5);
	float fres = pow(1.0 - max(dot(N, V), 0.0), 5.0);
	c += room(reflect(-V, N), rough) * mix(f0, vec3(1.0), fres * (1.0 - rough) * 0.8);
	c += lamp + vec3(0.36, 0.88, 1.0) * vPaint.a * (0.5 + 2.5 * pow(1.0 - max(dot(N, V), 0.0), 1.5)); // it's just been printed
	c = c * (2.51 * c + 0.03) / (c * (2.43 * c + 0.59) + 0.14);
	o = vec4(pow(clamp(c, 0.0, 1.0), vec3(1.0 / 2.2)) * seen, seen);
}`;
const SHADOW = `#version 300 es
precision highp float; void main() {}`;
const FLOOR_AT = `#version 300 es
precision highp float; uniform mat4 view, sun; uniform float low, wide; out vec3 world; out vec4 shade;
void main() { vec2 c = vec2(gl_VertexID & 1, gl_VertexID >> 1) * 2.0 - 1.0; world = vec3(c.x * wide, low, c.y * wide); shade = sun * vec4(world, 1.0); gl_Position = view * vec4(world, 1.0); }`;
const FLOOR = `#version 300 es
precision highp float; in vec3 world; in vec4 shade; uniform highp sampler2DShadow dark; uniform float time, wide, power; uniform vec3 glow; out vec4 o;
void main() { // the pad it stands on: rings, ticks and a light going round
	float r = length(world.xz), a = atan(world.z, world.x), w = fwidth(r) * 1.2, R = wide * 0.62;
	float ring = smoothstep(w + 0.02, 0.0, abs(r - R)) + 0.6 * smoothstep(w, 0.0, abs(r - R * 0.93)) + 0.35 * smoothstep(w, 0.0, abs(r - R * 0.5));
	float tick = step(0.86, fract(a * 72.0 / 6.2832)) * step(R * 0.945, r) * step(r, R * 0.985);
	float big = step(0.94, fract(a * 12.0 / 6.2832)) * step(R * 1.03, r) * step(r, R * 1.1);
	float round_ = pow(fract((a + time * 0.5) / 6.2832), 7.0) * smoothstep(w * 2.0 + 0.05, 0.0, abs(r - R));
	vec3 s = shade.xyz * 0.5 + 0.5; float sunny = 0.0;
	for (int i = 0; i < 9; i++) sunny += texture(dark, vec3(s.xy + vec2(float(i % 3) - 1.0, float(i / 3) - 1.0) / 420.0, s.z - 0.003)) / 9.0;
	float fade = smoothstep(wide, R * 0.4, r);
	float under = (1.0 - sunny) * 0.62 * fade;
	float light = (ring * 0.55 + tick * 0.7 + big * 0.8 + round_ * 1.6 + 0.10 * smoothstep(R, 0.0, r)) * power;
	vec3 c = glow * light + vec3(0.5, 0.62, 0.7) * 0.055 * fade * sunny;
	o = vec4(pow(min(c, 1.0), vec3(1.0 / 2.2)) * min(1.0, light + 0.2), clamp(under + light * 0.6 + fade * 0.12, 0.0, 1.0));
}`;
const WHOLE = `#version 300 es
out vec2 uv; void main() { uv = vec2((gl_VertexID << 1) & 2, gl_VertexID & 2); gl_Position = vec4(uv * 2.0 - 1.0, 0.0, 1.0); }`;
const SOFT = `#version 300 es
precision highp float; in vec2 uv; uniform sampler2D from; uniform vec2 way; uniform float first; out vec4 o;
void main() { vec4 c = vec4(0.0); float w[5] = float[](0.227, 0.194, 0.121, 0.054, 0.016);
	for (int i = -4; i <= 4; i++) { vec4 t = texture(from, uv + way * float(i)); if (first > 0.5) { float l = max(t.g, max(t.r, t.b)); float cool = l - min(t.r, min(t.g, t.b)); t *= smoothstep(0.72, 1.0, l) * smoothstep(0.08, 0.35, cool); } c += t * w[abs(i)]; }
	o = c; }`;
const FINISH = `#version 300 es
precision highp float; in vec2 uv; uniform sampler2D from, soft; out vec4 o;
void main() { vec4 c = texture(from, uv); vec3 b = texture(soft, uv).rgb * 1.15; o = vec4(c.rgb + b * (1.0 - c.rgb * 0.6), min(1.0, max(c.a, max(b.r, max(b.g, b.b))))); }`;

const program = (gl, a, b) => {
	const p = gl.createProgram();
	for (const [type, text] of [[gl.VERTEX_SHADER, a], [gl.FRAGMENT_SHADER, b]]) {
		const s = gl.createShader(type); gl.shaderSource(s, text); gl.compileShader(s); gl.attachShader(p, s);
		if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) console.error(gl.getShaderInfoLog(s));
	}
	gl.linkProgram(p);
	const at = {};
	return { use: () => gl.useProgram(p), u: n => n in at ? at[n] : at[n] = gl.getUniformLocation(p, n) };
};

/** How far each spot on an electroplate's pane is from its edge, in blocks, as a picture: its rim glows by that. */
const pane = (gl, info, vertices, index, [, from, many]) => {
	const raw = new DataView(vertices.buffer, vertices.byteOffset), [u, v, u2, v2] = info.uv, box = [99, 99, -99, -99], edges = new Map();
	const spot = i => [u + raw.getUint16(i * 16 + 12, true) / 65535 * (u2 - u), v + raw.getUint16(i * 16 + 14, true) / 65535 * (v2 - v)], key = p => p.map(n => Math.round(n * 2000)).join();
	for (let t = from; t < from + many; t += 3) for (let k = 0; k < 3; k++) {
		const a = spot(index[t + k]), b = spot(index[t + (k + 1) % 3]), name = [key(a), key(b)].sort().join("|");
		if (edges.has(name)) edges.delete(name); else edges.set(name, [...a, ...b]); // two triangles share it, so it's not the pane's edge
		for (const i of [0, 1]) { box[i] = Math.min(box[i], a[i]); box[i + 2] = Math.max(box[i + 2], a[i]); }
	}
	const W = 256, H = 128, far = new Uint8Array(W * H), rim = [...edges.values()];
	for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
		const px = box[0] + (x + 0.5) / W * (box[2] - box[0]), py = box[1] + (y + 0.5) / H * (box[3] - box[1]); let near = 1;
		for (const [ax, ay, bx, by] of rim) { const dx = bx - ax, dy = by - ay, k = Math.max(0, Math.min(1, ((px - ax) * dx + (py - ay) * dy) / (dx * dx + dy * dy || 1))), ex = px - ax - dx * k, ey = py - ay - dy * k; near = Math.min(near, ex * ex + ey * ey); }
		far[y * W + x] = Math.min(255, Math.sqrt(near) * 2 * 255);
	}
	const t = gl.createTexture(); gl.activeTexture(gl.TEXTURE0); gl.bindTexture(gl.TEXTURE_2D, t); gl.pixelStorei(gl.UNPACK_ALIGNMENT, 1); gl.texImage2D(gl.TEXTURE_2D, 0, gl.R8, W, H, 0, gl.RED, gl.UNSIGNED_BYTE, far); gl.pixelStorei(gl.UNPACK_ALIGNMENT, 4);
	for (const [k, v] of [[gl.TEXTURE_MIN_FILTER, gl.LINEAR], [gl.TEXTURE_MAG_FILTER, gl.LINEAR], [gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE]]) gl.texParameteri(gl.TEXTURE_2D, k, v);
	return { t, box };
};

const BLOCKS = new Set([0, 1, 6, 7, 8, 20, 21, 22, 23]);
const ROUND = 17; // numbers for each piece: its matrix, its paint and how new it is, how hurt it is and a number of its own
const MAP = 1536;

export class Stage {
	constructor(canvas, { floor = true, spin = 0.22, pitch = 0.3, yaw = 0.7, zoom = 1, shift = 0, aim = true, drag = true, wheels = 0.6 } = {}) {
		Object.assign(this, { canvas, floor, spin, pitch, yaw, zoom, shift, aim, wheels });
		this.gl = canvas.getContext("webgl2", { alpha: true, antialias: false, powerPreference: "high-performance" });
		this.time = 0; this.parts = []; this.meshes = {}; this.skins = {}; this.apart = this.apartTo = 0; this.shake = 0; this.lift = 0; this.pull = 1; this.away = 1;
		this.glow = [0.05, 0.62, 0.95]; this.mouse = [0, 0]; this.target = [0, 0, 0]; this.reach = 4; this.low = -1; this.power = 1; this.bob = 1; this.on = true;
		this.onframe = null;
		if (!this.gl) { canvas.classList.add("no-webgl"); return; }
		const gl = this.gl;
		this.paint = program(gl, PLACE, PAINT); this.dark = program(gl, PLACE, SHADOW); this.pad = program(gl, FLOOR_AT, FLOOR);
		this.soft = program(gl, WHOLE, SOFT); this.finish = program(gl, WHOLE, FINISH);
		gl.getExtension("EXT_color_buffer_float"); this.sharp = gl.getExtension("EXT_texture_filter_anisotropic");
		this.empty = gl.createVertexArray();
		this.shadow = gl.createTexture(); gl.bindTexture(gl.TEXTURE_2D, this.shadow);
		gl.texStorage2D(gl.TEXTURE_2D, 1, gl.DEPTH_COMPONENT24, MAP, MAP);
		for (const [k, v] of [[gl.TEXTURE_MIN_FILTER, gl.LINEAR], [gl.TEXTURE_MAG_FILTER, gl.LINEAR], [gl.TEXTURE_COMPARE_MODE, gl.COMPARE_REF_TO_TEXTURE], [gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE]]) gl.texParameteri(gl.TEXTURE_2D, k, v);
		this.shadowTo = gl.createFramebuffer(); gl.bindFramebuffer(gl.FRAMEBUFFER, this.shadowTo);
		gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, gl.TEXTURE_2D, this.shadow, 0); gl.drawBuffers([gl.NONE]);
		canvas.addEventListener("webglcontextlost", e => { e.preventDefault(); this.lost = true; canvas.classList.add("no-webgl"); });
		new IntersectionObserver(e => { this.on = e[e.length - 1].isIntersecting; this._wake(); }).observe(canvas);
		document.addEventListener("visibilitychange", () => this._wake());
		addEventListener("pointermove", e => { const b = canvas.getBoundingClientRect(); this.mouse = [(e.clientX - b.left) / b.width * 2 - 1, 1 - (e.clientY - b.top) / b.height * 2]; }, { passive: true });
		if (drag) this._drags();
		this._wake();
	}

	_drags() {
		const c = this.canvas; let from = null;
		c.style.touchAction = "pan-y";
		c.addEventListener("pointerdown", e => { from = [e.clientX, e.clientY, this.yaw, this.pitch, 0]; });
		addEventListener("pointermove", e => {
			if (!from) return;
			const x = e.clientX - from[0], y = e.clientY - from[1];
			from[4] = Math.max(from[4], Math.hypot(x, y));
			if (from[4] < 5) return;
			this.held = true; this.yaw = from[2] - x * 0.008; this.pitch = Math.min(1.25, Math.max(-0.05, from[3] + y * 0.005));
		});
		const drop = e => { if (from && from[4] < 5 && e.type == "pointerup" && this.onclick) { const b = c.getBoundingClientRect(); this.onclick((e.clientX - b.left) / b.width * 2 - 1, 1 - (e.clientY - b.top) / b.height * 2, e); } from = null; this.held = false; };
		addEventListener("pointerup", drop); addEventListener("pointercancel", drop);
	}

	_wake() {
		const run = this.on && !document.hidden && !this.lost;
		if (run && !this.running) { this.running = true; this.last = performance.now(); requestAnimationFrame(t => this._frame(t)); }
		if (!run) this.running = false;
	}

	// --- Loading
	async _mesh(name) {
		return this.meshes[name] ??= (async () => {
			const gl = this.gl, all = await models();
			let info = all.models[name], vertices, index;
			if (name.endsWith("Arcs")) ({ info, vertices, index } = arcs(all.arcs[name], all.arcs.half));
			else {
				const raw = await get(`models/${name}.bin`, "arrayBuffer"), n = info.verts * 16;
				vertices = new Uint8Array(raw, 0, n); index = info.wide ? new Uint32Array(raw.slice(n)) : new Uint16Array(raw.slice(n));
			}
			await Promise.all(info.sections.map(s => this._skin(s[0])));
			const made = { info, vao: gl.createVertexArray(), room: 0, many: 0, places: gl.createBuffer(), type: info.wide ? gl.UNSIGNED_INT : gl.UNSIGNED_SHORT, bytes: info.wide ? 4 : 2 };
			const glass = info.sections.find(s => s[0] == "PANE"); if (glass) made.pane = pane(gl, info, vertices, index, glass);
			gl.bindVertexArray(made.vao);
			gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer()); gl.bufferData(gl.ARRAY_BUFFER, vertices, gl.STATIC_DRAW);
			gl.vertexAttribPointer(0, 4, gl.UNSIGNED_SHORT, true, 16, 0); gl.vertexAttribPointer(1, 4, gl.BYTE, true, 16, 8); gl.vertexAttribPointer(2, 2, gl.UNSIGNED_SHORT, true, 16, 12);
			gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, gl.createBuffer()); gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, index, gl.STATIC_DRAW);
			gl.bindBuffer(gl.ARRAY_BUFFER, made.places);
			[[3, 3, 0], [4, 3, 12], [5, 3, 24], [6, 3, 36], [7, 4, 48], [8, 1, 64]].forEach(([i, n, from]) => { gl.enableVertexAttribArray(i); gl.vertexAttribPointer(i, i == 8 ? 2 : n, gl.FLOAT, false, (ROUND + 1) * 4, from); gl.vertexAttribDivisor(i, 1); });
			for (const i of [0, 1, 2]) gl.enableVertexAttribArray(i);
			gl.bindVertexArray(null);
			return made;
		})();
	}

	_skin(slot) {
		if (!slot.endsWith("SKIN") && slot != "BLOCK") return null;
		return this.skins[slot] ??= Promise.all((slot == "BLOCK" ? ["block", "block", "block_bump"] : [slot, slot + "_more", slot + "_bump"]).map((n, i) => this._picture(n, i == 0 && slot != "BLOCK"))).then(all => this.skins[slot] = all);
	}

	async _picture(name, coloured) {
		const gl = this.gl, blob = await get(`skins/${name}.webp`, "blob"), picture = await createImageBitmap(blob, { colorSpaceConversion: "none", premultiplyAlpha: "none" });
		const t = gl.createTexture(); gl.bindTexture(gl.TEXTURE_2D, t);
		gl.texImage2D(gl.TEXTURE_2D, 0, coloured ? gl.SRGB8_ALPHA8 : gl.RGBA8, gl.RGBA, gl.UNSIGNED_BYTE, picture);
		gl.generateMipmap(gl.TEXTURE_2D); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR);
		if (this.sharp) gl.texParameteri(gl.TEXTURE_2D, this.sharp.TEXTURE_MAX_ANISOTROPY_EXT, 4);
		return t;
	}

	// --- What's on it
	/** Puts one of the robots in robots.json on the pad, or one from built(). how: "fly" has its parts fly in. */
	async robot(name, how = "fly") {
		if (!this.gl) return null;
		const turnNo = this.asked = (this.asked || 0) + 1, all = typeof name == "string" ? await robots() : name, its = all.robots?.[name] ?? all;
		await this._load(its.parts.flatMap(p => p[2] ? [] : p[4].map(q => all.models[q[0]])));
		if (turnNo != this.asked) return null;
		this._set(its.parts.map(([kind, cell, buried, paint, pieces]) => ({ kind, cell, buried, paint, pieces: pieces.map(q => ({ model: all.models[q[0]], rest: [...all.turns[q[1]], q[2], q[3], q[4]] })) })));
		this._join(); if (how == "fly") this.fly();
		return its;
	}

	/** Parts by themselves, side by side. */
	async show(kinds, { gap = 0.5, paint = null } = {}) {
		if (!this.gl) return;
		const turnNo = this.asked = (this.asked || 0) + 1, [all] = await Promise.all([models(), this._load(kinds.flatMap(k => k.pieces.map(p => p[0])))]);
		if (turnNo != this.asked) return;
		let x = 0;
		const list = kinds.map(k => {
			let low = [9, 9, 9], high = [-9, -9, -9];
			for (const [m, ...o] of k.pieces) { const i = all.models[m]; if (i) for (let a = 0; a < 3; a++) { low[a] = Math.min(low[a], i.low[a] + o[a]); high[a] = Math.max(high[a], i.high[a] + o[a]); } }
			const by = [x - low[0], -low[1], -(low[2] + high[2]) / 2]; x += high[0] - low[0] + gap;
			const colour = [1, 6, 7, 8, 13, 14, 15, 16].includes(k.part) ? all.paint[k.tier - 1] : light(k.part) ? WHITE : paint || WHITE;
			return { kind: k.kind, cell: [k.kind, 0, 0], buried: 0, paint: colour, which: k, pieces: k.pieces.map(([model, a, b, c]) => ({ model, rest: at(a + by[0], b + by[1], c + by[2]) })) };
		});
		for (const p of list) for (const q of p.pieces) q.rest[9] -= (x - gap) / 2;
		this._set(list); this.fly(0.5);
	}

	_load(names) { return Promise.all([...new Set(names)].map(async n => { this.meshes[n] = await this._mesh(n); })); }

	_set(list) {
		let low = [99, 99, 99], high = [-99, -99, -99];
		for (const p of list) {
			const l = [99, 99, 99], h = [-99, -99, -99];
			for (const q of p.pieces) {
				const mesh = this.meshes[q.model], i = mesh?.info, box = i ? [i.low, i.high] : [[-0.25, -0.25, -0.25], [0.25, 0.25, 0.25]];
				for (let c = 0; c < 8; c++) { const v = mul(q.rest, at(box[c & 1][0], box[c >> 1 & 1][1], box[c >> 2][2])); for (let a = 0; a < 3; a++) { l[a] = Math.min(l[a], v[9 + a]); h[a] = Math.max(h[a], v[9 + a]); } }
				q.spin = /Rotor/.test(q.model) ? 1 : /Tyre/.test(q.model) ? 2 : /Turret/.test(q.model) ? 3 : /(Plasma|Smg\d)Base/.test(q.model) ? 4 : 0;
				if (q.spin == 2 && i) q.mid = i.low.map((v, a) => (v + i.high[a]) / 2);
			}
			const gun = p.pieces.find(q => q.spin == 3), base = p.pieces.find(q => q.spin == 4);
			if (gun && base) { // where it hinges, from its base
				const d = [0, 1, 2].map(a => gun.rest[9 + a] - base.rest[9 + a]), r = base.rest;
				p.gun = { base: r, hinge: [0, 1, 2].map(c => r[c * 3] * d[0] + r[c * 3 + 1] * d[1] + r[c * 3 + 2] * d[2]), yaw: 0, tilt: 0 };
			}
			p.low = l; p.high = h; p.mid = l.map((v, a) => (v + h[a]) / 2);
			p.p = [0, 0, 0]; p.v = [0, 0, 0]; p.r = null; p.w = [0, 1, 0, 0]; p.state = "home"; p.fresh = 0; p.hurt = 0; p.wait = 0; p.life = p.kind % 100 == 0 ? 8 : BLOCKS.has(p.kind % 100) ? 2 : 4; p.most = p.life; p.no = (p.cell[0] * 0.137 + p.cell[1] * 0.411 + p.cell[2] * 0.733) % 1;
			for (let a = 0; a < 3; a++) { low[a] = Math.min(low[a], l[a]); high[a] = Math.max(high[a], h[a]); }
		}
		this.parts = list; this.target = low.map((v, a) => (v + high[a]) / 2); this.low = low[1] - (this.hover ? 0.6 : 0.02);
		this.reach = Math.hypot(...low.map((v, a) => high[a] - v)) / 2; this.box = [low, high];
	}

	_join() { // which parts hold each other on
		const where = new Map(this.parts.map((p, i) => [p.cell.join(), i])); this.links = this.parts.map(() => []);
		const block = p => BLOCKS.has(p.kind % 100);
		this.parts.forEach((p, i) => {
			let any = false;
			for (const d of [[1, 0, 0], [0, 1, 0], [0, 0, 1], [-1, 0, 0], [0, -1, 0], [0, 0, -1]]) {
				const j = where.get(p.cell.map((v, a) => v + d[a]).join());
				if (j !== undefined && (block(p) || block(this.parts[j]))) { this.links[i].push(j); this.links[j].push(i); any = true; }
			}
			if (any) return;
			let best = -1, near = 1e9;
			this.parts.forEach((q, j) => { const d = Math.hypot(...p.cell.map((v, a) => v - q.cell[a])); if (block(q) && d < near && j != i) { near = d; best = j; } });
			if (best >= 0) { this.links[i].push(best); this.links[best].push(i); }
		});
	}

	/** Has every part fly in and lock on, nearest the seat first. */
	fly(seconds = 1.5) {
		if (calm.matches) return;
		const seat = this.parts[0]?.mid || [0, 0, 0], far = Math.max(1, ...this.parts.map(p => Math.hypot(...p.mid.map((v, a) => v - seat[a]))));
		for (const p of this.parts) {
			const d = Math.hypot(...p.mid.map((v, a) => v - seat[a])), a = Math.random() * 6.28, r = this.reach * (1 + Math.random());
			p.p = [Math.cos(a) * r, Math.random() * this.reach * 1.4, Math.sin(a) * r]; p.r = turn(Math.random() - 0.5, Math.random() - 0.5, Math.random() - 0.5, 2 + Math.random() * 3);
			p.from = [...p.p]; p.turnBy = [Math.random() - 0.5, Math.random() - 0.5, Math.random() - 0.5, 2 + Math.random() * 3]; p.state = "fly"; p.t = -d / far * seconds - Math.random() * 0.25; p.life = p.most; p.hurt = 0;
		}
	}

	/** Knocks a part off, and whatever it was holding on. Says how many went. */
	knock(which, way = [0, 0.5, 0], hard = 3) {
		const p = this.parts[which]; if (!p || p.state != "home") return 0;
		if (which == 0) { this.parts.forEach((q, i) => this._loose(q, way, hard * 1.7, i)); this.shake = 1; return this.parts.length; }
		this._loose(p, way, hard, which); let lost = 1;
		if (this.links) {
			const held = new Set([0]), next = [0];
			while (next.length) for (const j of this.links[next.pop()]) if (!held.has(j) && this.parts[j].state == "home") { held.add(j); next.push(j); }
			this.parts.forEach((q, j) => { if (q.state == "home" && !held.has(j)) { this._loose(q, way, hard * 0.4, j); lost++; } });
		}
		return lost;
	}

	_loose(p, way, hard) {
		if (p.state != "home") return;
		const out = p.mid.map((v, a) => v - this.target[a]), l = Math.hypot(...out) || 1, r = () => Math.random() - 0.5;
		p.state = "loose"; p.t = 0; p.hurt = 0.75; p.r ??= [1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0];
		p.v = [way[0] * hard + out[0] / l * hard * 0.7 + r() * 2, Math.abs(way[1]) * hard * 0.4 + 2 + Math.random() * 3, way[2] * hard + out[2] / l * hard * 0.7 + r() * 2]; p.w = [r(), r(), r(), 3 + Math.random() * 7];
	}

	/** Every part that's off flies back. */
	mend() { let i = 0; for (const p of this.parts) if (p.state == "loose") { p.from = [...p.p]; p.back = p.r; p.state = "back"; p.t = -(i++ % 60) * 0.012 - Math.random() * 0.2; } else if (p.state == "home") { p.life = p.most; p.hurt = 0; } }

	get whole() { return this.parts.length ? this.parts.reduce((n, p) => n + (p.state != "loose"), 0) / this.parts.length : 1; }

	/** The first part under a spot on the canvas, from -1 to 1 each way: [which, where it was hit, which way]. */
	pick(x, y) {
		if (!this.eye) return null; x += this._shift;
		const { eye, axes, tan, wide } = this, d = [0, 1, 2].map(a => axes[0][a] * x * tan * wide + axes[1][a] * y * tan - axes[2][a]), l = Math.hypot(...d); let best = null, near = 1e9;
		for (let a = 0; a < 3; a++) d[a] /= l;
		const s = this._spin || 0, c = Math.cos(-s), n = Math.sin(-s), from = [c * eye[0] + n * eye[2], eye[1] - (this._bob || 0), -n * eye[0] + c * eye[2]], way = [c * d[0] + n * d[2], d[1], -n * d[0] + c * d[2]];
		this.parts.forEach((p, i) => {
			if (p.state != "home" || p.buried) return;
			let a = 0, b = 1e9; const slim = BLOCKS.has(p.kind % 100) ? 0 : 0.06;
			for (let k = 0; k < 3; k++) { const u = (p.low[k] + slim - from[k]) / way[k], v = (p.high[k] - slim - from[k]) / way[k]; a = Math.max(a, Math.min(u, v)); b = Math.min(b, Math.max(u, v)); }
			if (a < b && a < near) { near = a; best = [i, eye.map((v, k) => v + d[k] * a), d]; }
		});
		return best;
	}

	/** Where somewhere in the world is on the canvas, in its own pixels. */
	spot(v) {
		const m = this.view; if (!m) return [0, 0];
		const w = m[3] * v[0] + m[7] * v[1] + m[11] * v[2] + m[15];
		return [((m[0] * v[0] + m[4] * v[1] + m[8] * v[2] + m[12]) / w * 0.5 + 0.5) * this.canvas.clientWidth, (0.5 - (m[1] * v[0] + m[5] * v[1] + m[9] * v[2] + m[13]) / w * 0.5) * this.canvas.clientHeight, w];
	}

	/** Where a part is now, in the world. */
	place(p) { const s = this._spin || 0, c = Math.cos(s), n = Math.sin(s), v = p.mid.map((v, a) => v + p.p[a]); return [c * v[0] + n * v[2], v[1] + (this._bob || 0), -n * v[0] + c * v[2]]; }

	// --- Each frame
	_frame(now) {
		if (!this.running) return;
		requestAnimationFrame(t => this._frame(t));
		const dt = Math.min(0.05, (now - this.last) / 1000); this.last = now; this.time += dt;
		if (this.onframe) this.onframe(dt, this);
		if (!this.parts.length) return;
		this._move(dt); this._camera(dt); this._draw();
	}

	_move(dt) {
		if (!this.held && !calm.matches) this._spin = (this._spin || 0) + this.spin * dt;
		this.apart = ease(this.apart, this.apartTo, 5, dt); this.shake = Math.max(0, this.shake - dt * 2.5);
		this._bob = calm.matches ? 0 : Math.sin(this.time * 1.3) * 0.05 * this.bob + this.lift;
		const lists = {}, whole = mul(at(0, this._bob, 0), turn(0, 1, 0, this._spin || 0));
		let look = null;
		if (this.aim && this.eye) { // what the guns are watching: a spot out past the robot, under the mouse
			const { eye, axes, tan, wide } = this, x = Math.max(-1.4, Math.min(1.4, this.mouse[0])), y = Math.max(-1.2, Math.min(1.2, this.mouse[1])), far = this.reach * 0.6;
			const v = [0, 1, 2].map(a => eye[a] + (axes[0][a] * x * tan * wide + axes[1][a] * y * tan - axes[2][a]) * far), s = -(this._spin || 0), c = Math.cos(s), n = Math.sin(s);
			look = this.watch || [c * v[0] + n * v[2], v[1] - this._bob, -n * v[0] + c * v[2]];
		}
		const locked = [];
		for (const p of this.parts) {
			if (p.state == "loose") {
				p.t += dt; p.v[1] -= 11 * dt;
				for (let a = 0; a < 3; a++) p.p[a] += p.v[a] * dt;
				const floor = this.low - this._bob + (p.high[1] - p.low[1]) * 0.3 - p.mid[1];
				if (p.p[1] < floor) { p.p[1] = floor; if (p.v[1] < -1) { p.v[1] *= -0.38; p.w[3] *= 0.6; } else { p.v[1] = 0; p.w[3] *= Math.exp(-8 * dt); } p.v[0] *= 0.8; p.v[2] *= 0.8; }
				p.r = mul(turn(p.w[0], p.w[1], p.w[2], p.w[3] * dt), p.r);
			} else if (p.state == "fly" || p.state == "back") {
				p.t += dt / (p.state == "fly" ? 0.75 : 0.6); const t = Math.min(1, Math.max(0, p.t)), k = 1 - (1 - t) ** 3;
				for (let a = 0; a < 3; a++) p.p[a] = p.from[a] * (1 - k);
				if (p.state == "fly") p.r = turn(p.turnBy[0], p.turnBy[1], p.turnBy[2], p.turnBy[3] * (1 - k)); else if (p.back) { const [x, y, z, by] = angle(p.back); p.r = turn(x, y, z, by * (1 - k)); }
				p.fresh = Math.max(p.fresh, t * 0.6); p.hurt *= Math.exp(-4 * dt);
				if (t >= 1) { p.state = "home"; p.r = null; p.p = [0, 0, 0]; p.fresh = 1; p.hurt = 0; p.life = p.most; locked.push(p); }
			} else p.fresh = Math.max(0, p.fresh - dt * 1.8);
			if (p.buried && p.state == "home" && this.apart < 0.01 && !this.gappy) continue;
			let body = whole;
			if (p.r || p.state != "home" || this.apart > 0.001) {
				const o = p.mid.map((v, a) => p.p[a] + (v - this.target[a]) * this.apart * (1.1 + p.no * 0.7));
				body = mul(whole, mul(at(p.mid[0] + o[0], p.mid[1] + o[1], p.mid[2] + o[2]), mul(p.r || turn(0, 1, 0, 0), at(-p.mid[0], -p.mid[1], -p.mid[2]))));
			}
			if (p.gun) {
				const g = p.gun, r = g.base; let yaw = Math.sin(this.time * 0.5 + p.no * 9) * 0.5, tilt = 0.1;
				if (look) { const d = look.map((v, a) => v - r[9 + a]), l = [0, 1, 2].map(c => r[c * 3] * d[0] + r[c * 3 + 1] * d[1] + r[c * 3 + 2] * d[2]); yaw = Math.atan2(l[0], l[2]); tilt = Math.min(1.4, Math.max(-0.4, Math.atan2(l[1] - g.hinge[1], Math.hypot(l[0], l[2])))); }
				g.yaw += Math.atan2(Math.sin(yaw - g.yaw), Math.cos(yaw - g.yaw)) * (1 - Math.exp(-7 * dt)); g.tilt = ease(g.tilt, tilt, 7, dt); g.kick = Math.max(0, (g.kick || 0) - dt * 8);
			}
			for (const q of p.pieces) {
				let its = q.rest;
				if (q.spin == 1) its = mul(q.rest, turn(0, 1, 0, this.time * 9 * (p.no > 0.5 ? 1 : -1)));
				else if (q.spin == 2 && this.wheels) its = mul(mul(q.rest, at(...q.mid)), mul(turn(1, 0, 0, this.time * this.wheels * 4), at(...q.mid.map(v => -v))));
				else if (p.gun && q.spin == 4) its = mul(p.gun.base, turn(0, 1, 0, p.gun.yaw));
				else if (p.gun && q.spin == 3) its = mul(mul(mul(p.gun.base, turn(0, 1, 0, p.gun.yaw)), at(...p.gun.hinge)), mul(turn(1, 0, 0, -p.gun.tilt), at(0, 0, -0.12 * (p.gun.kick || 0))));
				(lists[q.model] ??= []).push(...mul(body, its), ...p.paint, p.fresh * p.fresh, p.hurt, p.no);
			}
		}
		if (locked.length && this.onlock) this.onlock(locked);
		const gl = this.gl;
		for (const name in this.meshes) {
			const m = this.meshes[name], list = lists[name]; if (!m.vao) continue;
			m.many = list ? list.length / (ROUND + 1) : 0;
			if (!m.many) continue;
			gl.bindBuffer(gl.ARRAY_BUFFER, m.places); gl.bufferData(gl.ARRAY_BUFFER, new Float32Array(list), gl.DYNAMIC_DRAW);
		}
	}

	_camera(dt) {
		const c = this.canvas, dpr = Math.min(devicePixelRatio || 1, 1.75), w = Math.max(2, Math.round(c.clientWidth * dpr)), h = Math.max(2, Math.round(c.clientHeight * dpr));
		if (c.width != w || c.height != h) { c.width = w; c.height = h; this._buffers(w, h); }
		const wide = w / h, tan = Math.tan(0.31); this.wide = wide; this.tan = tan;
		this._reach = this._reach ? ease(this._reach, this.reach, 4, dt) : this.reach; this._to = this._to ? this._to.map((v, a) => ease(v, this.target[a], 4, dt)) : [...this.target];
		this._zoom = ease(this._zoom || this.zoom, this.zoom, 4, dt); this._shift = ease(this._shift ?? this.shift, this.shift, 4, dt); this._pitch = ease(this._pitch ?? this.pitch, this.pitch, 8, dt); this._yaw = ease(this._yaw ?? this.yaw, this.yaw, 10, dt);
		const far = this._reach / tan / Math.min(1, wide * 0.92) * 0.98 / this._zoom * (1 + this.apart * 0.5), sway = calm.matches ? 0 : 0.05, y = this._yaw - this.mouse[0] * sway, p = this._pitch + this.mouse[1] * sway * 0.6;
		const jolt = this.shake * 0.12, r = () => (Math.random() - 0.5) * jolt, to = this._to.map(v => v + r());
		this.eye = [to[0] + Math.sin(y) * Math.cos(p) * far, to[1] + Math.sin(p) * far, to[2] + Math.cos(y) * Math.cos(p) * far];
		const v = look(this.eye, to), l = lens(0.62, wide, 0.1, 200); l[8] = this._shift; // moves the picture to one side, without turning it
		this.axes = [[v[0], v[4], v[8]], [v[1], v[5], v[9]], [v[2], v[6], v[10]]]; this.view = full(l, v);
		const s = this._reach * 1.35, L = this.sunAt = [0.42, 0.82, 0.39]; this.sun = full(flat(s, 0.1, s * 4), look(to.map((q, a) => q + L[a] * s * 2), to));
	}

	_buffers(w, h) {
		const gl = this.gl; for (const o of this.made || []) o[0] == "t" ? gl.deleteTexture(o[1]) : o[0] == "r" ? gl.deleteRenderbuffer(o[1]) : gl.deleteFramebuffer(o[1]);
		this.made = []; const many = Math.min(4, gl.getParameter(gl.MAX_SAMPLES));
		const store = form => { const r = gl.createRenderbuffer(); this.made.push(["r", r]); gl.bindRenderbuffer(gl.RENDERBUFFER, r); gl.renderbufferStorageMultisample(gl.RENDERBUFFER, many, form, w, h); return r; };
		const frame = () => { const f = gl.createFramebuffer(); this.made.push(["f", f]); gl.bindFramebuffer(gl.FRAMEBUFFER, f); return f; };
		const target = (tw, th) => { const f = frame(), t = gl.createTexture(); this.made.push(["t", t]); gl.bindTexture(gl.TEXTURE_2D, t); gl.texStorage2D(gl.TEXTURE_2D, 1, gl.RGBA8, tw, th);
			for (const [k, v] of [[gl.TEXTURE_MIN_FILTER, gl.LINEAR], [gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE]]) gl.texParameteri(gl.TEXTURE_2D, k, v);
			gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, t, 0); return { f, t, w: tw, h: th }; };
		const a = store(gl.RGBA8), b = store(gl.DEPTH_COMPONENT24); this.many = frame();
		gl.framebufferRenderbuffer(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.RENDERBUFFER, a); gl.framebufferRenderbuffer(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, gl.RENDERBUFFER, b);
		this.one = target(w, h); this.small = [0, 1].map(() => target(Math.max(1, w >> 2), Math.max(1, h >> 2)));
	}

	_pieces(p, dark) {
		const gl = this.gl, KIND = { BLOCK: 1, GLOW: 2, PLASMA: 2, AMBER: 3, PANE: 4, ARC: 5 }, late = [];
		const one = (m, s) => {
			if (!dark) {
				const kind = s[0].endsWith("SKIN") ? 0 : KIND[s[0]] ?? 2; gl.uniform1i(p.u("kind"), kind);
				if (kind == 4) { gl.activeTexture(gl.TEXTURE0); gl.bindTexture(gl.TEXTURE_2D, m.pane.t); gl.uniform4fv(p.u("pane"), m.pane.box); }
				if (kind < 2) this.skins[s[0]].forEach((t, i) => { gl.activeTexture(gl.TEXTURE0 + i); gl.bindTexture(gl.TEXTURE_2D, t); });
			}
			gl.drawElementsInstanced(gl.TRIANGLES, s[2], m.type, s[1] * m.bytes, m.many);
		};
		const ready = m => { gl.bindVertexArray(m.vao); gl.uniform3fv(p.u("low"), m.info.low); gl.uniform3fv(p.u("high"), m.info.high); gl.uniform4fv(p.u("uvs"), m.info.uv); };
		for (const name in this.meshes) { const m = this.meshes[name]; if (!m.many) continue; ready(m); for (const s of m.info.sections) if (s[0] == "ARC") late.push([m, s]); else one(m, s); }
		if (dark || !late.length) return;
		gl.enable(gl.BLEND); gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA); gl.depthMask(false);
		for (const [m, s] of late) { ready(m); one(m, s); }
		gl.depthMask(true); gl.disable(gl.BLEND);
	}

	_draw() {
		const gl = this.gl, { width: w, height: h } = this.canvas;
		gl.bindFramebuffer(gl.FRAMEBUFFER, this.shadowTo); gl.viewport(0, 0, MAP, MAP); gl.enable(gl.DEPTH_TEST); gl.clear(gl.DEPTH_BUFFER_BIT);
		gl.enable(gl.POLYGON_OFFSET_FILL); gl.polygonOffset(1.5, 2); this.dark.use(); gl.uniformMatrix4fv(this.dark.u("view"), false, this.sun); this._pieces(this.dark, true); gl.disable(gl.POLYGON_OFFSET_FILL);

		gl.bindFramebuffer(gl.FRAMEBUFFER, this.many); gl.viewport(0, 0, w, h); gl.clearColor(0, 0, 0, 0); gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
		gl.activeTexture(gl.TEXTURE3); gl.bindTexture(gl.TEXTURE_2D, this.shadow);
		if (this.floor) {
			const p = this.pad; p.use(); gl.bindVertexArray(this.empty); gl.enable(gl.BLEND); gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA); gl.depthMask(false);
			gl.uniformMatrix4fv(p.u("view"), false, this.view); gl.uniformMatrix4fv(p.u("sun"), false, this.sun); gl.uniform1f(p.u("low"), this.low); gl.uniform1f(p.u("wide"), this._reach * 1.9); gl.uniform1f(p.u("time"), this.time); gl.uniform1f(p.u("power"), this.power); gl.uniform3fv(p.u("glow"), this.glow); gl.uniform1i(p.u("dark"), 3);
			gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4); gl.depthMask(true); gl.disable(gl.BLEND);
		}
		const p = this.paint; p.use();
		gl.uniformMatrix4fv(p.u("view"), false, this.view); gl.uniformMatrix4fv(p.u("sun"), false, this.sun); gl.uniform3fv(p.u("eye"), this.eye); gl.uniform3fv(p.u("light"), this.sunAt); gl.uniform3fv(p.u("glow"), this.glow); gl.uniform1f(p.u("time"), this.time);
		["color", "extra", "bump", "dark"].forEach((n, i) => gl.uniform1i(p.u(n), i));
		this._pieces(p, false);

		gl.bindFramebuffer(gl.READ_FRAMEBUFFER, this.many); gl.bindFramebuffer(gl.DRAW_FRAMEBUFFER, this.one.f); gl.blitFramebuffer(0, 0, w, h, 0, 0, w, h, gl.COLOR_BUFFER_BIT, gl.NEAREST);
		gl.disable(gl.DEPTH_TEST); gl.bindVertexArray(this.empty); gl.activeTexture(gl.TEXTURE0);
		const s = this.soft, [a, b] = this.small; s.use(); gl.uniform1i(s.u("from"), 0); gl.viewport(0, 0, a.w, a.h);
		for (const [from, to, x, y, first] of [[this.one, a, 1.4 / a.w, 0, 1], [a, b, 0, 1.6 / a.h, 0], [b, a, 3.2 / a.w, 0, 0], [a, b, 0, 3.2 / a.h, 0]]) { gl.bindFramebuffer(gl.FRAMEBUFFER, to.f); gl.bindTexture(gl.TEXTURE_2D, from.t); gl.uniform2f(s.u("way"), x, y); gl.uniform1f(s.u("first"), first); gl.drawArrays(gl.TRIANGLES, 0, 3); }
		gl.bindFramebuffer(gl.FRAMEBUFFER, null); gl.viewport(0, 0, w, h); const f = this.finish; f.use(); gl.uniform1i(f.u("from"), 0); gl.uniform1i(f.u("soft"), 1); gl.bindTexture(gl.TEXTURE_2D, this.one.t); gl.activeTexture(gl.TEXTURE1); gl.bindTexture(gl.TEXTURE_2D, b.t); gl.drawArrays(gl.TRIANGLES, 0, 3);
	}
}

const angle = m => { const c = Math.max(-1, Math.min(1, (m[0] + m[4] + m[8] - 1) / 2)), by = Math.acos(c); return [m[5] - m[7] || 0.001, m[6] - m[2], m[1] - m[3], by]; };

// A tesla blade's arcs, as _arc_mesh in build/models.gd makes them.
function arcs(list, half) {
	const STEPS = 48, SIDES = 8, rows = [], index = [];
	for (const [wide, high, thick] of list) {
		const bend = wide / Math.sin(half), mid = high - bend * Math.cos(half), first = rows.length;
		for (let i = 0; i <= STEPS; i++) for (let s = 0; s <= SIDES; s++) {
			const a = (i / STEPS * 2 - 1) * half, r = s / SIDES * 6.2832, n = [Math.sin(a) * Math.cos(r), Math.cos(a) * Math.cos(r), Math.sin(r)];
			rows.push([Math.sin(a) * bend + n[0] * thick * 0.8, mid + Math.cos(a) * bend + n[1] * thick * 0.8, n[2] * thick * 0.8, ...n, s / SIDES, i / STEPS]);
			if (i < STEPS && s < SIDES) { const k = first + i * (SIDES + 1) + s, j = k + SIDES + 1; index.push(k, j, k + 1, k + 1, j, j + 1); }
		}
	}
	const low = [-3, -1, -1], high = [3, 4, 1], raw = new DataView(new ArrayBuffer(rows.length * 16));
	rows.forEach((v, i) => { for (let a = 0; a < 3; a++) { raw.setUint16(i * 16 + a * 2, Math.round((v[a] - low[a]) / (high[a] - low[a]) * 65535), true); raw.setInt8(i * 16 + 8 + a, Math.round(v[3 + a] * 127)); } raw.setUint16(i * 16 + 12, v[6] * 65535, true); raw.setUint16(i * 16 + 14, v[7] * 65535, true); });
	return { info: { low, high, uv: [0, 0, 1, 1], wide: false, sections: [["ARC", 0, index.length]] }, vertices: new Uint8Array(raw.buffer), index: new Uint16Array(index) };
}
