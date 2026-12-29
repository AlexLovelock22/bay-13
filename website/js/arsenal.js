import { $, make, many } from "./site.js";
import { Stage, parts } from "./stage.js";
import { FAMILIES, code, same } from "./facts.js";

const stage = new Stage($("#view"), { spin: 0.35, pitch: 0.25, yaw: 0.6, wheels: 0.6, zoom: matchMedia("(max-width: 900px)").matches ? 0.72 : 1.1 }), shelf = $("#shelf"), tiers = $("#tiers");
globalThis.bay = { stage };
const { kinds } = await parts(); let tier = 0, now = +new URLSearchParams(location.search).get("part") || 304;
if (!kinds.some(k => k.kind == now)) now = 304;
const about = k => FAMILIES.flatMap(f => f[1]).find(a => same(a[0]).includes(k.part));
const shelve = () => {
	for (const b of tiers.children) b.setAttribute("aria-pressed", +b.dataset.tier == tier);
	shelf.innerHTML = FAMILIES.map(([family, its]) => { const all = its.flatMap(([part, name]) => kinds.filter(k => same(part).includes(k.part) && (!tier || k.tier == tier)).sort((a, b) => a.tier - b.tier).map(k => `<button class="item t${k.tier}" data-kind="${k.kind}" aria-pressed="${k.kind == now}"><span>${name}${tier ? "" : ` <span class="dim">T${k.tier}</span>`}</span><span class="dim small">${code(k)}</span></button>`)); return all.length ? `<h3>${family}</h3><div class="items">${all.join("")}</div>` : ""; }).join("");
};
const show = kind => {
	now = kind; const k = kinds.find(k => k.kind == kind), a = about(k), like = kinds.filter(q => same(k.part).includes(q.part)), most = what => Math.max(...like.map(q => q[what]));
	for (const b of shelf.querySelectorAll(".item")) b.setAttribute("aria-pressed", +b.dataset.kind == now);
	stage.show([k]); $("#code").textContent = code(k) || a[1]; $(".view").className = `hollow view t${k.tier}`; $("#about").className = `metal lamp t${k.tier}`;
	const bar = (says, what, unit = "") => `<div><span><span class="dim">${says}</span><b class="num">${k[what] < 10 ? +k[what].toFixed(1) : many(k[what])}${unit}</b></span><span class="gauge" style="--share:${most(what) ? k[what] / most(what) : 0}"></span></div>`;
	$("#about").innerHTML = `<div class="row"><h2 style="font-size:36px">${a[1]}</h2><span class="chip">Tier ${k.tier}</span>${code(k) ? `<span class="chip">${code(k)}</span>` : ""}</div><p style="margin-top:12px">${a[2]}</p><div class="nums">${bar("Health", "health")}${bar("Weight", "mass", " kg")}${bar("CPU", "cpu")}${bar("Ranking", "rank")}</div><div class="buy"><span><img src="assets/img/core.webp" alt="Cores">${k.cores ? many(k.cores) : "Free"}</span><span><img src="assets/img/tech_${k.tier}.webp" alt="Tech points">${k.tech ? `${many(k.tech)} to unlock` : "Yours from the start"}</span></div>`;
	history.replaceState(null, "", `?part=${kind}`);
};
for (const t of [0, 1, 2, 3, 4, 5]) { const b = make(`<button class="${t ? `t${t}` : ""}" data-tier="${t}">${t ? `T${t}` : "All"}</button>`); b.onclick = () => { tier = t; shelve(); }; tiers.append(b); }
shelf.onclick = e => { const b = e.target.closest(".item"); if (b) show(+b.dataset.kind); };
shelve(); show(now);
