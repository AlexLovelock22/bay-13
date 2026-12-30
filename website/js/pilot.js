import { $, many, safe } from "./site.js";
import { pilot, battles, rides, tree, ratio, warning, when, won, showing, nothing } from "./data.js";
import { Stage, built, parts } from "./stage.js";
import { ROBOTS, FAMILIES, same, code } from "./facts.js";

const at = $("#pilot");
await showing(at, async () => {
const p = await pilot(new URLSearchParams(location.search).get("pilot"));
if (!p) { at.innerHTML = `<p style="margin-bottom:18px"><a href="leaderboard.html">Leaderboard</a></p><h1 class="title">Pilot</h1>${nothing("There's no such pilot, or they haven't played a match to its end.")}`; return; }
const [fought, used, learnt, about] = await Promise.all([battles({ pilot: p.id }), rides(p), tree(p), parts()]), its = fought.flatMap(b => b.fighters.filter(f => f.pilot == p.id).map(f => ({ battle: b, f, won: won(b, f) }))), last = its.slice(0, 16).reverse(), most = Math.max(...last.map(i => i.f.damage), 1);
const pays = p.cores != null, points = (p.points ?? []).map((n, i) => n ? `<span class="chip t${i + 1}">${many(n)} T${i + 1} TP</span>` : "").join("");
const state = new Map((learnt ?? []).map(l => [l.kind, l.state])), cell = (part, tier) => {
	const k = about.kinds.find(k => same(part).includes(k.part) && k.tier == tier && state.has(k.kind)); if (!k) return "<td></td>";
	const is = state.get(k.kind); return `<td class="${is}" title="${safe(k.name)}: ${is == "known" ? "unlocked" : is == "next" ? "can be unlocked next" : "locked"}">${is == "known" ? code(k) || "✓" : `${many(k.tech)} TP`}</td>`;
};
const branches = learnt ? `<div class="metal"><div class="row between" style="margin-top:0"><h3>Tech tree</h3><span class="small dim">${learnt.filter(l => l.state == "known").length} of ${learnt.length} unlocked. <span class="next">Amber</span> can be unlocked next.</span></div><div class="scroll"><table class="tree"><thead><tr><th>Part</th>${[1, 2, 3, 4, 5].map(t => `<th>T${t}</th>`).join("")}</tr></thead><tbody>${FAMILIES.map(([, all]) => all.filter(([part]) => learnt.some(l => same(part).includes(l.kind % 100))).map(([part, name]) => `<tr><td>${name}</td>${[1, 2, 3, 4, 5].map(t => cell(part, t)).join("")}</tr>`).join("")).join("")}</tbody></table></div></div>` : "";
document.title = `${p.name} · Bay 13`; const stat = (n, says) => `<div class="stat"><b class="num">${n}</b><span>${says}</span></div>`;
at.innerHTML = `<p style="margin-bottom:18px"><a href="leaderboard.html">Leaderboard</a></p><h1 class="title">${safe(p.name)}</h1><div class="row"><span class="chip t${p.tier}">Top tier ${p.tier}</span><span class="chip">${p.matches} ${p.matches == 1 ? "match" : "matches"}</span></div>${warning}
<div class="metal lamp"><div class="grid" style="--min:140px">${stat(p.wins, `wins of ${p.matches}`)}${stat(ratio(p).toFixed(2), "kills for each death")}${stat(many(p.kills), "robots destroyed")}${stat(many(p.damage), "damage a match")}${stat(many(p.healing), "healing a match")}${stat(p.left == null ? "–" : `${Math.round(p.left * 100)}%`, "robot left when destroyed")}${pays ? stat(many(p.cores), "cores earned") : ""}</div>${points ? `<div class="row" style="margin-top:20px"><span class="small dim">Tech points earned</span>${points}</div>` : ""}</div>
<div class="${used.length ? "with" : ""}"><div class="metal"><h3>Damage in the last ${last.length == 1 ? "match" : `${last.length} matches`}</h3><div class="bars">${last.map(i => `<a href="battles.html?match=${i.battle.id}" style="--h:${i.f.damage / most * 100}" aria-label="Match ${i.battle.id}: ${many(i.f.damage)} damage"><i></i><span>Match ${i.battle.id}: ${many(i.f.damage)}</span></a>`).join("")}</div></div>${used.length ? `<div class="hollow" style="padding:0"><canvas id="ride" role="img" aria-label="Their robot in 3D"></canvas><p id="about" style="position:absolute;left:24px;bottom:16px"></p>${used.length > 1 ? `<div class="tabs" id="rides" role="group" aria-label="Robots they've used" style="position:absolute;left:24px;top:16px">${used.map((r, i) => `<button title="${i ? "One they used before" : "The one they used last"}">${i ? i + 1 : "Latest"}</button>`).join("")}</div>` : ""}</div>` : ""}</div>${branches}
<div class="metal" style="margin-top:22px"><h3>Match history</h3><div class="scroll"><table><thead><tr><th>Match</th><th>When</th><th>Tier</th><th>Result</th><th class="r">Kills</th><th class="r">Deaths</th><th class="r">Damage</th>${pays ? `<th class="r">Cores</th><th class="r">TP</th>` : ""}</tr></thead><tbody>${its.map(({ battle: b, f, won }) => `<tr><td><a href="battles.html?match=${b.id}">Match ${b.id}</a></td><td class="dim">${when(b.at)}</td><td><span class="chip t${b.tier}">T${b.tier}</span></td><td class="${won ? "won" : "lost"}">${won ? "Won" : !f.stayed ? "Left" : b.score[0] == b.score[1] ? "Drew" : "Lost"} ${b.score[f.team]}–${b.score[1 - f.team]}</td><td class="r">${f.kills}</td><td class="r">${f.deaths}</td><td class="r">${many(f.damage)}</td>${pays ? `<td class="r">${f.cores == null ? "–" : `+${many(f.cores)}`}</td><td class="r">${f.points == null ? "–" : `+${many(f.points)}`}</td>` : ""}</tr>`).join("")}</tbody></table></div></div>`;
if (!used.length) return;
const stage = new Stage($("#ride"), { zoom: 1.1, pitch: 0.25 }), tabs = [...$("#rides")?.children ?? []];
const see = async i => {
	const r = used[i]; tabs.forEach((b, n) => b.setAttribute("aria-pressed", n == i));
	$("#about").innerHTML = r.robot ? `<b>${ROBOTS[r.robot][0]}</b><br><a class="small" href="garage.html?robot=${r.robot}">Take a closer look</a>` : `<b>Tier ${r.tier} robot</b><br><span class="small dim">In ${r.matches} ${r.matches == 1 ? "match" : "matches"}, last on ${when(r.last)}</span>`;
	await stage.robot(r.robot ?? await built(r.parts));
};
tabs.forEach((b, i) => { b.onclick = () => see(i); }); await see(0);
});
