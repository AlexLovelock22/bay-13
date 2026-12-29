import { $, make, many, safe } from "./site.js";
import { pilots, ratio, warning, showing, nothing } from "./data.js";

$("#sample").innerHTML = warning;
const ENOUGH = 5, at = $("#board"), pct = v => `${Math.round(v * 100)}%`;
const BY = [["Kills", p => p.kills, many], ["K/D", ratio, v => v.toFixed(2)], ["Win rate", p => p.wins / p.matches, pct], ["Damage a match", p => p.damage, many], ["Healing a match", p => p.healing, many]]; let by = 0;
await showing(at, async () => {
const all = await pilots(); if (!all.length) { at.innerHTML = nothing("Play a match to its end and you'll be on it."); return; }
const show = () => {
	const [name, of, says] = BY[by], few = p => by && p.matches < ENOUGH, list = [...all].sort((a, b) => few(a) - few(b) || of(b) - of(a)), top = of(list[0]) || 1; $("#few").hidden = !by || !all.some(few);
	[...$("#sort").children].forEach((b, i) => b.setAttribute("aria-pressed", i == by));
	$("#podium").innerHTML = [1, 0, 2].filter(i => list[i]).map(i => { const p = list[i]; return `<a href="pilot.html?pilot=${p.id}"><div class="metal lamp"><span class="place">${i + 1}</span><h3>${safe(p.name)}</h3><div class="stat"><b class="num">${says(of(p))}</b><span>${name}</span></div><span class="gauge" style="margin-top:16px;--share:${of(p) / top}"></span></div></a>`; }).join("");
	$("#heads").innerHTML = `<tr><th class="r">#</th><th>Pilot</th><th>Top tier</th><th class="r">Matches</th>${BY.map(b => `<th class="r">${b[0]}</th>`).join("")}</tr>`;
	$("#rows").innerHTML = list.map((p, i) => `<tr><td class="r dim">${i + 1}</td><td><a href="pilot.html?pilot=${p.id}">${safe(p.name)}</a></td><td><span class="chip t${p.tier}">T${p.tier}</span></td><td class="r">${p.matches}</td>${BY.map((b, j) => `<td class="r"${j == by ? ' style="color:#fff;font-weight:600"' : ""}>${b[2](b[1](p))}</td>`).join("")}</tr>`).join("");
};
BY.forEach(([name], i) => { const b = make(`<button>${name}</button>`); b.onclick = () => { by = i; show(); }; $("#sort").append(b); }); show();
});
