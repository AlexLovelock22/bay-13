// What every page has: the bar along the top, the doors between pages, sparks, and things that arrive as you scroll.
export const DOWNLOAD = "https://github.com/AlexLovelock22/bay-13/releases/latest/download/Bay13-Launcher.exe";
export const calm = matchMedia("(prefers-reduced-motion: reduce)").matches;
export const $ = (q, from = document) => from.querySelector(q);
export const $$ = (q, from = document) => [...from.querySelectorAll(q)];
export const safe = s => String(s).replace(/[&<>"']/g, c => `&#${c.charCodeAt(0)};`);
export const many = n => Math.round(n).toLocaleString("en-GB").replace(/,/g, " ");
export const make = (html) => { const t = document.createElement("template"); t.innerHTML = html.trim(); return t.content.firstElementChild; };
const PAGES = [["arsenal.html", "Arsenal"], ["garage.html", "Robots"], ["leaderboard.html", "Leaderboard"], ["battles.html", "Battles"], ["roadmap.html", "Road map"], ["news.html", "News"]];
const here = location.pathname.split("/").pop() || "index.html";

document.body.prepend(make(`<header class="bar"><nav aria-label="Main"><a class="logo" href="index.html">BAY 13</a><button class="more" aria-expanded="false">MENU</button><div class="links">${PAGES.map(([to, says]) => `<a href="${to}"${here == to ? ' aria-current="page"' : ""}>${says}</a>`).join("")}<a class="play" href="play.html"${here == "play.html" ? ' aria-current="page"' : ""}>Play</a></div></nav></header>`));
document.body.append(make(`<footer><div class="wrap"><div><a href="index.html"><h3>Bay 13</h3></a><p class="dim small">A game in the making, inspired by building robots in 2014.<br>Not connected with Robocraft or Freejam.</p></div><nav class="cols" aria-label="All pages">${[["index.html", "Home"], ...PAGES, ["play.html", "Play"]].map(([to, says]) => `<a href="${to}">${says}</a>`).join("")}<a href="https://github.com/AlexLovelock22/bay-13">GitHub</a></nav></div></footer>`));
const bar = $(".bar"), more = $(".more");
more.onclick = () => more.setAttribute("aria-expanded", bar.classList.toggle("open"));
let was = 0; addEventListener("scroll", () => { bar.classList.toggle("away", scrollY > was && scrollY > 300 && !bar.classList.contains("open")); was = scrollY; }, { passive: true });

// --- The hangar door, the first time you come. Going from page to page is all in site.css (@view-transition): the old page stays up until the new one's ready
const keep = (k, v) => { try { return v ? sessionStorage.setItem(k, v) : sessionStorage.getItem(k); } catch { return null; } };
if (!calm && here == "index.html" && !keep("been")) { const door = make(`<div class="door" aria-hidden="true"><div class="l"></div><div class="r"></div></div>`); document.body.append(door); const gone = () => door.remove(); setTimeout(gone, 2050); door.onclick = gone; }
keep("been", 1);

// --- Arriving
const seen = new IntersectionObserver(all => all.forEach(e => {
	if (!e.isIntersecting) return; seen.unobserve(e.target); e.target.classList.add("in");
	for (const g of $$(".gauge[data-share]", e.target)) g.style.setProperty("--share", g.dataset.share);
	for (const n of $$("[data-count]", e.target)) count(n);
}), { threshold: 0.12 });
export const arrive = (from = document) => $$(".reveal:not(.in)", from).forEach(e => { $$(".gauge[data-share]", e).forEach(g => g.style.setProperty("--share", 0)); seen.observe(e); });
const count = n => { const to = +n.dataset.count, from = performance.now(), step = now => { const t = calm ? 1 : Math.min(1, (now - from) / 1100); n.textContent = many(to * (1 - (1 - t) ** 4)); if (t < 1) requestAnimationFrame(step); }; requestAnimationFrame(step); };
arrive();

// --- Sparks: anywhere can throw some
const pad = make(`<canvas class="sparks" aria-hidden="true"></canvas>`), ink = pad.getContext("2d"); document.body.append(pad);
let bits = [], going = false;
export const sparks = (x, y, count = 14, colour = "255,190,90", hard = 1) => { if (calm) return; for (let i = 0; i < count; i++) { const a = Math.random() * 6.28, v = (80 + Math.random() * 380) * hard; bits.push({ x, y, vx: Math.cos(a) * v, vy: Math.sin(a) * v - 120, t: 0, life: 0.25 + Math.random() * 0.55, colour }); } run(); };
/** A shot, from one spot on the screen to another. */
export const tracer = (x, y, x2, y2, colour = "120,225,255", thick = 3) => { if (calm) return; bits.push({ line: [x, y, x2, y2], t: 0, life: 0.16, colour, thick }); run(); };
/** Damage, written where it was done, as the game does. */
export const says = (x, y, what, colour = "#fff", big = 26) => { bits.push({ what, x: x + (Math.random() - 0.5) * 30, y: y - 10, vx: (Math.random() - 0.5) * 50, vy: -90, t: 0, life: 0.9, colour, big }); run(); };
const run = () => { if (!going) { going = true; let last = performance.now(); const step = now => {
	const dt = Math.min(0.04, (now - last) / 1000); last = now; const d = Math.min(devicePixelRatio || 1, 2);
	if (pad.width != innerWidth * d || pad.height != innerHeight * d) { pad.width = innerWidth * d; pad.height = innerHeight * d; }
	ink.setTransform(d, 0, 0, d, 0, 0); ink.clearRect(0, 0, innerWidth, innerHeight); ink.lineCap = "round";
	bits = bits.filter(b => (b.t += dt) < b.life);
	for (const b of bits) { const left = 1 - b.t / b.life;
		if (b.line) { const [x, y, x2, y2] = b.line; for (const [w, a] of [[b.thick * 4, 0.22], [b.thick, 0.95]]) { ink.strokeStyle = `rgba(${w > b.thick ? b.colour : "235,252,255"},${a * left})`; ink.lineWidth = w * left; ink.beginPath(); ink.moveTo(x + (x2 - x) * b.t / b.life * 0.6, y + (y2 - y) * b.t / b.life * 0.6); ink.lineTo(x2, y2); ink.stroke(); } continue; }
		b.x += b.vx * dt; b.y += b.vy * dt;
		if (b.what) { b.vy *= 0.94; ink.globalAlpha = Math.min(1, left * 2); ink.font = `700 ${b.big * (1 + Math.max(0, 0.12 - b.t) * 5)}px Bahnschrift, "DIN Alternate", sans-serif`; ink.textAlign = "center"; ink.lineWidth = 5; ink.strokeStyle = "#000a"; ink.strokeText(b.what, b.x, b.y); ink.fillStyle = b.colour; ink.fillText(b.what, b.x, b.y); ink.globalAlpha = 1; continue; }
		b.vy += 900 * dt; ink.strokeStyle = `rgba(${b.colour},${left})`; ink.lineWidth = 2; ink.beginPath(); ink.moveTo(b.x, b.y); ink.lineTo(b.x - b.vx * 0.025, b.y - b.vy * 0.025); ink.stroke(); }
	if (bits.length) requestAnimationFrame(step); else { going = false; ink.clearRect(0, 0, innerWidth, innerHeight); }
}; requestAnimationFrame(step); } };
document.addEventListener("pointerdown", e => { if (e.target.closest(".btn, .tabs button")) sparks(e.clientX, e.clientY, 12); });
