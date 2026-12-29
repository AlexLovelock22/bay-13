// The breaker's yard as a hologram, from the real ground of the map (tools/make_website.py).
const N = 256, ACROSS = 1024; // points a side, and metres from edge to edge
const LAND = `#version 300 es
precision highp float; layout(location=0) in vec2 at; layout(location=1) in float h; uniform mat4 view; uniform float rise; out vec3 w; out float high;
void main() { high = h; w = vec3(at.x, h * 0.16 * rise, at.y); gl_Position = view * vec4(w, 1.0); }`;
const LIGHT = `#version 300 es
precision highp float; in vec3 w; in float high; uniform float time, rise; uniform vec3 eye; out vec4 o;
void main() {
	float l = high * 34.0, line = 1.0 - smoothstep(0.0, 1.3, min(fract(l), 1.0 - fract(l)) / fwidth(l));
	vec2 g = w.xz * 20.0, f = min(fract(g), 1.0 - fract(g)) / fwidth(g); float grid = 1.0 - smoothstep(0.0, 1.2, min(f.x, f.y));
	float r = length(w.xz), edge = smoothstep(0.62, 0.36, r), ring = fract(time * 0.13) * 0.8, sweep = smoothstep(0.05, 0.0, abs(r - ring)) * step(r, ring + 0.005) + 0.5 * smoothstep(0.004, 0.0, abs(r - ring));
	float river = smoothstep(0.12, 0.02, high);
	vec3 col = mix(vec3(0.05, 0.42, 0.62), vec3(0.36, 0.88, 1.0), high) * (line * 0.75 + grid * 0.16 + 0.075 + high * 0.09);
	col += vec3(0.0, 0.22, 0.42) * river * (0.6 + 0.4 * sin(w.z * 90.0 + time * 3.0)); col += vec3(1.0, 0.66, 0.24) * sweep * 0.55;
	float a = edge * rise; o = vec4(col * a, min(1.0, max(col.g, 0.35) * a));
}`;
export async function yard(canvas, pins) {
	const gl = canvas.getContext("webgl2", { alpha: true, antialias: true }); if (!gl) return canvas.classList.add("no-webgl");
	const h = new Uint16Array(await (await fetch(new URL("../assets/yard.bin", import.meta.url))).arrayBuffer());
	const data = new Float32Array(N * N * 3), index = new Uint32Array((N - 1) * (N - 1) * 6); let k = 0;
	for (let z = 0; z < N; z++) for (let x = 0; x < N; x++) {
		const i = z * N + x; data[i * 3] = x / (N - 1) - 0.5; data[i * 3 + 1] = z / (N - 1) - 0.5; data[i * 3 + 2] = h[i] / 65535;
		if (x < N - 1 && z < N - 1) for (const v of [i, i + N, i + 1, i + 1, i + N, i + N + 1]) index[k++] = v;
	}
	const p = gl.createProgram(); for (const [t, s] of [[gl.VERTEX_SHADER, LAND], [gl.FRAGMENT_SHADER, LIGHT]]) { const o = gl.createShader(t); gl.shaderSource(o, s); gl.compileShader(o); if (!gl.getShaderParameter(o, gl.COMPILE_STATUS)) console.error(gl.getShaderInfoLog(o)); gl.attachShader(p, o); }
	gl.linkProgram(p); gl.useProgram(p);
	gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer()); gl.bufferData(gl.ARRAY_BUFFER, data, gl.STATIC_DRAW); gl.enableVertexAttribArray(0); gl.enableVertexAttribArray(1); gl.vertexAttribPointer(0, 2, gl.FLOAT, false, 12, 0); gl.vertexAttribPointer(1, 1, gl.FLOAT, false, 12, 8);
	gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, gl.createBuffer()); gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, index, gl.STATIC_DRAW);
	const u = n => gl.getUniformLocation(p, n), at = { view: u("view"), time: u("time"), rise: u("rise"), eye: u("eye") }, still = matchMedia("(prefers-reduced-motion: reduce)");
	let yaw = 0.5, pull = 0, from = null, on = false, time = 0, last = 0, rise = 0, running = false;
	canvas.style.touchAction = "pan-y"; canvas.addEventListener("pointerdown", e => from = [e.clientX, yaw]); addEventListener("pointermove", e => { if (from) yaw = from[1] + (e.clientX - from[0]) * 0.006; }); addEventListener("pointerup", () => from = null); addEventListener("pointercancel", () => from = null);
	const places = pins.map(([el, x, z, up]) => { const X = x / ACROSS, Z = z / ACROSS, i = Math.round((Z + 0.5) * (N - 1)) * N + Math.round((X + 0.5) * (N - 1)); return [el, X, up ?? h[i] / 65535 * 0.16, Z]; });
	const draw = now => {
		if (!running) return; requestAnimationFrame(draw);
		const dt = Math.min(0.05, (now - last) / 1000); last = now; time += dt; rise = Math.min(1, rise + dt * 0.7); if (!from && !still.matches) yaw += dt * 0.09;
		const d = Math.min(devicePixelRatio || 1, 1.5), w = Math.round(canvas.clientWidth * d), hh = Math.round(canvas.clientHeight * d); if (canvas.width != w || canvas.height != hh) { canvas.width = w; canvas.height = hh; }
		const wide = w / hh, far = 1.15 / Math.min(1, wide * 0.75), pitch = 0.62, f = 1 / Math.tan(0.36), cy = Math.cos(yaw), sy = Math.sin(yaw), cp = Math.cos(pitch), sp = Math.sin(pitch), a = 0.05, b = 6;
		const V = [cy, sy * sp, -sy * cp, 0, 0, cp, sp, 0, sy, -cy * sp, cy * cp, 0, 0, 0.02, -far, 1]; // turned, tipped, then moved back
		const P = [f / wide, 0, 0, 0, 0, f, 0, 0, 0, 0, (b + a) / (a - b), -1, 0, 0, 2 * a * b / (a - b), 0], M = new Float32Array(16);
		for (let c = 0; c < 4; c++) for (let r = 0; r < 4; r++) for (let i = 0; i < 4; i++) M[c * 4 + r] += P[i * 4 + r] * V[c * 4 + i];
		const up = 1 - (1 - rise) ** 3; gl.viewport(0, 0, w, hh); gl.clearColor(0, 0, 0, 0); gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT); gl.enable(gl.DEPTH_TEST); gl.uniformMatrix4fv(at.view, false, M); gl.uniform1f(at.time, time); gl.uniform1f(at.rise, up);
		gl.drawElements(gl.TRIANGLES, index.length, gl.UNSIGNED_INT, 0);
		for (const [el, x, y, z] of places) { const q = M[3] * x + M[7] * y * up + M[11] * z + M[15]; el.style.transform = `translate(${((M[0] * x + M[4] * y * up + M[8] * z + M[12]) / q * 0.5 + 0.5) * canvas.clientWidth}px, ${(0.5 - (M[1] * x + M[5] * y * up + M[9] * z + M[13]) / q * 0.5) * canvas.clientHeight}px)`; el.style.zIndex = Math.round(1000 - q * 100); el.classList.toggle("up", rise > 0.7); }
	};
	const wake = () => { const go = on && !document.hidden; if (go && !running) { running = true; last = performance.now(); requestAnimationFrame(draw); } if (!go) running = false; };
	new IntersectionObserver(e => { on = e[e.length - 1].isIntersecting; wake(); }).observe(canvas); document.addEventListener("visibilitychange", wake);
}
