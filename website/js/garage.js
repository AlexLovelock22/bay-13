import { $, make, many, sparks, tracer, says } from "./site.js";
import { Stage, robots, parts } from "./stage.js";
import { ROBOTS, FAMILIES, same } from "./facts.js";

const canvas = $("#view"), narrow = matchMedia("(max-width: 900px)"), stage = new Stage(canvas, { shift: narrow.matches ? 0 : -0.14, pitch: 0.26, zoom: narrow.matches ? 0.85 : 1.05, wheels: 0.3 }), all = (await robots()).robots, list = $("#robots"); let now = "";
globalThis.bay = { stage };
const show = async name => {
	now = name; for (const b of list.children) b.setAttribute("aria-pressed", b.dataset.robot == name);
	const its = all[name], [says_, about] = ROBOTS[name], names = FAMILIES.slice(0, 3).flatMap(f => f[1]);
	$("#name").textContent = says_; $("#about").textContent = about; $("#apart").value = 0; stage.apartTo = 0;
	const count = names.map(([part, n]) => [n, its.parts.filter(p => same(part).includes(p[0] % 100)).length]).filter(c => c[1]);
	$("#chips").innerHTML = `<span class="chip t${its.tier}">Tier ${its.tier}</span><span class="chip">${its.parts.length} parts</span><span class="chip">${many(its.cpu)} CPU</span>${count.map(([n, c]) => `<span class="chip" style="--light:var(--amber)">${c} × ${n}</span>`).join("")}`;
	history.replaceState(null, "", `?robot=${name}`); await stage.robot(name);
};
for (const name in ROBOTS) { const its = all[name], b = make(`<button class="item t${its.tier}" data-robot="${name}"><span>${ROBOTS[name][0].replace(", tier 5", "")}</span><span class="dim small">T${its.tier}</span></button>`); b.onclick = () => { show(name); canvas.scrollIntoView({ block: "center", behavior: "smooth" }); }; list.append(b); }
$("#apart").oninput = e => { stage.apartTo = e.target.value / 100; };
const on = v => { const b = canvas.getBoundingClientRect(), s = stage.spot(v); return [s[0] + b.left, s[1] + b.top]; };
const wreck = () => { const [x, y] = on(stage.place(stage.parts[0])); tracer(innerWidth, 0, x, y, "255,96,72", 7); sparks(x, y, 80, "255,150,60", 1.6); says(x, y - 20, "DESTROYED", "#ff5c47", 48); stage.knock(0, [0, 0.6, 0], 5); };
$("#wreck").onclick = () => { if (stage.parts[0]?.state == "home") wreck(); }; $("#mend").onclick = () => { stage.mend(); $("#apart").value = 0; stage.apartTo = 0; };
stage.onclick = (x, y) => { const got = stage.apart < 0.05 && stage.pick(x, y); if (!got) return; const [i, where, way] = got, p = stage.parts[i], [a, b] = on(where); tracer(innerWidth * 0.95, innerHeight, a, b); sparks(a, b, 18); p.life -= 2; p.hurt = 0.4; p.fresh = 0.3; if (i == 0) { says(a, b, "PILOT SEAT", "#ffa83d", 28); if (p.life <= 0) wreck(); return; } if (p.life <= 0) { const n = stage.knock(i, way, 5); says(a, b, n > 1 ? `${n} parts off` : "1 part off", n > 3 ? "#ff5c47" : "#fff", n > 3 ? 34 : 22); } };
const asked = new URLSearchParams(location.search).get("robot"); show(ROBOTS[asked] ? asked : "t1_plasma_cruiser");
