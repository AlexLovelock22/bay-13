import { $, $$, make, many, calm, sparks, tracer, says, arrive, DOWNLOAD } from "./site.js";
import { Stage, parts } from "./stage.js";
import { FAMILIES, ROBOTS, TIERS, P, code, same } from "./facts.js";

$("#get").href = DOWNLOAD;
$("#ticker").innerHTML = ["Build", "Fight", "Lose a wheel", "Carry on anyway", "Lose the other wheel", "Print more wheels", "Mirror mode is on", "Mind the pilot seat", "Six against six", "Paint it pink", "Bolt a rail gun to it", "Reload", "Reload", "Reload"].flatMap((s, i, all) => i < all.length ? [`<span>${s}</span>`] : []).join("").repeat(2);

// --- The robot you scroll past, and can shoot
const canvas = $("#robot"), names = Object.keys(ROBOTS), narrow = matchMedia("(max-width: 900px)");
const stage = new Stage(canvas, { yaw: 0.65, pitch: 0.24, zoom: 1.08, wheels: 0.5 });
let which = names.indexOf("t1_smg_hover"), scene = "hero", quiet = 0, next = 0, blown = 0;
const load = async () => {
	const its = await stage.robot(names[which]); if (!its) return;
	$("#its-name").textContent = ROBOTS[names[which]][0]; $("#its-facts").textContent = `Tier ${its.tier} · ${its.parts.length} parts`; $("#hud").className = `hud t${its.tier}`;
};
globalThis.bay = { stage }; // to play with from the console
load(); $("#swap").onclick = () => { which = (which + 1) % names.length; load(); };

const onScreen = v => { const b = canvas.getBoundingClientRect(), s = stage.spot(v); return [s[0] + b.left, s[1] + b.top]; };
function hit(got, from, colour = "120,225,255", hard = 1) {
	const [i, where, way] = got, p = stage.parts[i], [x, y] = onScreen(where);
	tracer(...from, x, y, colour, 2 + hard); sparks(x, y, 8 + 6 * hard, "255,190,90", 0.6 + hard * 0.25);
	p.life -= hard; p.hurt = 0.7 * (1 - Math.max(0, p.life) / p.most); p.fresh = 0.35;
	const seat = i == 0, lost = p.life <= 0 ? stage.knock(i, way, 3 + hard) : 0;
	says(x, y, many(38 * hard + Math.random() * 22), seat ? "#ffa83d" : "#fff", seat ? 34 : 24);
	if (lost > 3) { says(x, y - 40, seat ? "DESTROYED" : `${lost} PARTS OFF`, "#ff5c47", seat ? 54 : 32); sparks(x, y, 60, "255,150,60", 1.5); stage.shake = Math.max(stage.shake, 0.6); }
	quiet = 0;
}
stage.onclick = (x, y) => { const got = stage.pick(x, y), from = [innerWidth * (narrow.matches ? 0.9 : 0.94), innerHeight + 10]; if (got) hit(got, from, "120,225,255", 2); else if (scene == "hero") tracer(...from, (x + 1) / 2 * innerWidth, (1 - y) / 2 * innerHeight); };
stage.onlock = list => { if (list.length && Math.random() < 0.35) { const [x, y] = onScreen(stage.place(list[0])); if (scrollY < innerHeight * 5) sparks(x, y, 3, "120,225,255", 0.5); } };

const panels = $$(".panel"), story = $("#story"), huge = $(".huge span");
const SCENES = { hero: [-0.42, 1.08, 0.22], build: [0.42, 0.98, 0.5], fight: [-0.42, 1.05, 0.14], wreck: [0.4, 0.88, 0.32], home: [-0.42, 1.12, 0.28] };
stage.onframe = dt => {
	const mid = innerHeight / 2; let near = 1e9, how = 0, now = scene;
	for (const p of panels) { const b = p.getBoundingClientRect(), d = Math.abs(b.top + b.height / 2 - mid); if (d < near) { near = d; now = p.dataset.scene; how = 0.5 - (b.top + b.height / 2 - mid) / b.height; } }
	if (now != scene) { scene = now; blown = 0; next = 0.8; $("#hud").style.opacity = scene == "hero" || scene == "wreck" ? 1 : 0; if (scene == "home" || scene == "build" || scene == "hero") stage.mend(); }
	const [shift, zoom, pitch] = SCENES[scene]; stage.shift = narrow.matches ? 0 : shift; stage.zoom = zoom * (narrow.matches ? 0.86 : 1); if (!stage.held && stage._was != scene) { stage.pitch = pitch; stage._was = scene; }
	stage.lift = narrow.matches ? stage.reach * 0.3 : 0; stage.spin = scene == "fight" ? 0.42 : 0.2; stage.wheels = scene == "fight" ? 1.6 : 0.5;
	stage.apartTo = scene == "build" ? Math.max(0, Math.min(1, (0.78 - how) * 2.1)) * 0.55 : 0;
	huge.style.setProperty("--slide", calm ? 0 : -scrollY * 0.12);
	next -= dt; quiet += dt;
	if (!calm && scene == "fight" && next < 0 && stage.eye) {
		next = 0.13 + Math.random() * 0.22; const ours = stage.parts.filter(p => p.gun && p.state == "home"), side = Math.random() < 0.5;
		if (side && ours.length) { const p = ours[Math.floor(Math.random() * ours.length)], [x, y] = onScreen(stage.place(p)), b = [(stage.mouse[0] + 1) / 2 * innerWidth, (1 - stage.mouse[1]) / 2 * innerHeight]; p.gun.kick = 1; tracer(x, y, b[0] + (Math.random() - 0.5) * 40, b[1] + (Math.random() - 0.5) * 40, "120,225,255", 2); sparks(x, y, 3, "150,230,255", 0.4); }
		else { const got = stage.pick(-(stage._shift || 0) + (Math.random() - 0.5) * 0.7, (Math.random() - 0.5) * 0.6); if (got && got[0]) hit(got, [Math.random() < 0.5 ? innerWidth + 20 : innerWidth * Math.random(), Math.random() * innerHeight * 0.4 - 20], "255,96,72", 1); }
		if (stage.whole < 0.6) stage.mend();
	}
	if (scene == "wreck" && how > 0.42 && !blown && !calm && stage.parts.length) { blown = 1; const [x, y] = onScreen(stage.place(stage.parts[0])); tracer(innerWidth * 0.98, -20, x, y, "255,96,72", 8); sparks(x, y, 90, "255,150,60", 1.8); says(x, y - 30, "3 600", "#ffa83d", 58); stage.knock(0, [0, 0.6, 0], 5); }
	if (scene == "hero" && quiet > 3.5 && stage.whole < 1) { stage.mend(); quiet = 0; }
	const share = stage.whole; if (share != stage._share) { stage._share = share; $("#health").style.setProperty("--share", share); }
	$("#hint").textContent = share < 0.05 ? "That was the pilot seat" : share < 1 ? `${Math.round(share * 100)}% left` : "Click it. Go on.";
};

// --- One part in every tier
const rack = $("#rack"), five = $("#five"), line = new Stage($("#lineup"), { spin: 0, yaw: 0.5, pitch: 0.2, zoom: 1.2, wheels: 0.7 });
bay.line = line;
const WANT = [P.SMG, P.PLASMA, P.RAIL, P.NANO, P.TESLA, P.WHEEL, P.HOVER, P.LEG, P.THRUSTER, P.PLATE], all = FAMILIES.flatMap(f => f[1]);
parts().then(({ kinds }) => {
	const show = part => {
		for (const b of rack.children) b.setAttribute("aria-pressed", b.dataset.part == part);
		const its = kinds.filter(k => same(part).includes(k.part)).sort((a, b) => a.tier - b.tier); line.yaw = part == P.PLATE ? 0.25 : part == P.TESLA ? 0.35 : part == P.WHEEL ? 0.7 : 0.55; line.show(its, { gap: 0.35 });
		five.innerHTML = [1, 2, 3, 4, 5].map(t => { const k = its.find(k => k.tier == t); return `<div class="t${t} ${k ? "" : "none"}"><b>${k ? code(k) : `Tier ${t}`}</b><span>${k ? `Tier ${t} · ${many(k.health)} health` : "Not in this tier"}</span>${k ? `<span>${many(k.cores)} cores to print</span>` : ""}</div>`; }).join("");
	};
	for (const part of WANT) { const b = make(`<button data-part="${part}">${all.find(a => a[0] == part)[1]}</button>`); b.onclick = () => show(part); rack.append(b); }
	new IntersectionObserver((e, me) => { if (e.some(x => x.isIntersecting)) { me.disconnect(); show(P.SMG); } }, { rootMargin: "600px" }).observe(rack);
});

// --- Tiers
const PAINT = ["#d9dde1", "#38b9dc", "#ee6d9e", "#a81a16", "#3a4149"], NOTE = ["Where everybody starts", "Rail guns arrive", "Legs and nano healers", "Tesla blades", "Everything, at its worst"];
$("#steps").innerHTML = TIERS.map((from, i) => `<div class="step reveal t${i + 1}" style="--i:${i};--b:${PAINT[i]}"><div class="stack" aria-hidden="true">${Array.from({ length: i + 1 }, (_, n) => `<div class="cube" style="--n:${n}"><i></i><i></i><i></i></div>`).join("")}</div><div class="foot"><b>Tier ${i + 1}</b><div class="small dim">${NOTE[i]}</div><div class="small num">${from ? `From ${many(from)} ranking` : "Any ranking"}</div></div></div>`).join("");
arrive($("#steps"));

// --- The map
new IntersectionObserver((e, me) => { if (e.some(x => x.isIntersecting)) { me.disconnect(); import("./yard.js").then(m => m.yard($("#holo"), [[$("#p-wreck"), 0, 0, 0.05], [$("#p-north"), 128, -186], [$("#p-south"), -84, 210], [$("#p-you"), -236, 38], [$("#p-them"), 236, 38]])); } }, { rootMargin: "500px" }).observe($("#holo"));
