// Where the leaderboard, battle log and pilots get what they show: the accounts service's /public pages (accounts/Public.cs).
// SERVICE is its address, as ACCOUNTS in build/player.gd is. With "" it's all made up here instead, and every page that uses it says so.
const SERVICE = "https://bay13-accounts.sconch.cc";
// Shown on this computer (Website.bat) with Development server.bat running, it's that one's matches instead.
const OWN = "http://localhost:8480", isOwn = ["localhost", "127.0.0.1"].includes(location.hostname) && await fetch(`${OWN}/public/battles`, { signal: AbortSignal.timeout(2000) }).then(got => got.ok, () => false);
export const isSample = !SERVICE && !isOwn;
export const warning = isSample ? `<div class="sample"><b>SAMPLE DATA</b><span>Nobody here is real, and none of these matches happened. They show what this page will look like once real ones are kept.</span></div>` : isOwn ? `<div class="sample"><b>YOUR SERVER</b><span>These are from the development server on this computer, not the live one.</span></div>` : "";

const NAMES = ["Rivet", "Sprocket", "Gasket", "Dynamo", "Flange", "Camshaft", "Piston", "Grommet", "Ratchet", "Spanner", "Solder", "Toggle", "Washer", "Bearing", "Crankcase", "Magneto", "Shim", "Cotter", "Bodkin", "Tappet"];
const RIDES = ["starter", "t1_smg_hover", "t1_plasma_cruiser", "t1_plasma_hover", "rail_wheels_t2", "smg_legs_t3", "healer_hover_t3", "tesla_hover_t4", "plasma_legs_t5", "rail_wheels_t5"];

/** A battle: { id, at, tier, mode, seconds, score: [ours, theirs], fighters: [{ pilot, name, bot, team, kills, deaths, damage, healing, left, stayed, cores, points }] }. Cores and points (tech points, of the match's tier)
 *  are what they were paid, or null if it isn't known. left is
 *  how much of their robot was left when it was destroyed, on average, from 0 to 1, or null if it never was. */
function samples() {
	let seed = 13; const r = () => { seed = seed + 0x6D2B79F5 | 0; let t = Math.imul(seed ^ seed >>> 15, 1 | seed); t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) / 4294967296; };
	const pilots = NAMES.map((name, i) => ({ id: i + 1, name: `Sample ${name}`, robot: RIDES[Math.floor(r() * RIDES.length)], skill: 0.55 + r() * 0.9, heals: r() < 0.25 })), battles = [];
	for (let n = 60; n > 0; n--) {
		const tier = 1 + Math.floor(r() ** 1.8 * 5), here = [...pilots].sort(() => r() - 0.5).slice(0, 12 - Math.floor(r() * 5)), grow = 1.69 ** (tier - 1);
		const fighters = Array.from({ length: 12 }, (_, i) => { const p = here[i]; return { pilot: p?.id ?? 0, name: p?.name ?? `Bot ${i + 1}`, bot: !p, team: i % 2, skill: p?.skill ?? 0.6, heals: p?.heals, kills: 0, deaths: 0, stayed: !p || r() > 0.06 }; });
		const score = [0, 0], draw = team => { const t = fighters.filter(f => f.team == team), all = t.reduce((s, f) => s + f.skill, 0); let at = r() * all; return t.find(f => (at -= f.skill) < 0) ?? t[0]; }, lean = t => fighters.filter(f => f.team == t).reduce((s, f) => s + f.skill, 0);
		const edge = lean(0) / (lean(0) + lean(1)); while (Math.max(...score) < 15 && score[0] + score[1] < 27) { const t = r() < edge ? 0 : 1; score[t]++; draw(t).kills++; fighters.filter(f => f.team != t)[Math.floor(r() * 6)].deaths++; }
		for (const f of fighters) { f.damage = Math.round((f.kills * 0.8 + 0.6 + r() * 1.6) * 5200 * grow); f.healing = f.heals ? Math.round(9000 * grow * (0.4 + r())) : 0; f.left = f.deaths ? 0.3 + r() * 0.5 : null; delete f.skill; delete f.heals; }
		battles.push({ id: n, at: Date.UTC(2026, 11, 29, 20) - (60 - n) * 5400e3 * (1 + r() * 0.3), tier, mode: "deathmatch", seconds: 420 + Math.floor(r() * 480), score, fighters });
	}
	return { pilots: pilots.map(({ id, name, robot }) => ({ id, name, robot })), battles };
}
let made;
const sample = () => made ??= samples();
const ask = async what => {
	const got = await fetch(`${isOwn ? OWN : SERVICE}/public/${what}`, { signal: AbortSignal.timeout(10000) });
	if (got.status == 404) return null;
	if (!got.ok) throw new Error(`${what}: ${got.status}`);
	return got.json();
};
/** How somebody's done, from their battles. The accounts service does this sum itself. */
const tally = p => {
	const its = sample().battles.flatMap(b => b.fighters.filter(f => f.pilot == p.id).map(f => ({ b, f }))), sum = k => its.reduce((n, i) => n + i.f[k], 0), died = its.filter(i => i.f.left != null);
	return { ...p, matches: its.length, wins: its.filter(i => won(i.b, i.f)).length, kills: sum("kills"), deaths: sum("deaths"), damage: sum("damage") / (its.length || 1), healing: sum("healing") / (its.length || 1), left: died.length ? died.reduce((n, i) => n + i.f.left, 0) / died.length : null, tier: Math.max(1, ...its.map(i => i.b.tier)) };
};
/** Leaving early is never a win. */
export const won = (b, f) => f.stayed && b.score[f.team] > b.score[1 - f.team];
/** How many battles come at once. */
export const EACH = 50;
/** The latest, newest first: of one tier, with one pilot in them, or from before one we've had. */
export const battles = async ({ tier = 0, pilot = 0, before = 0 } = {}) => isSample
	? sample().battles.filter(b => (!tier || b.tier == tier) && (!pilot || b.fighters.some(f => f.pilot == pilot)) && (!before || b.id < before)).slice(0, EACH)
	: ask(`battles?tier=${tier}&pilot=${pilot}&before=${before}`);
export const battle = async id => isSample ? sample().battles.find(b => b.id == id) : ask(`battles/${+id || 0}`);
export const pilots = async () => isSample ? sample().pilots.map(tally).filter(p => p.matches) : ask("pilots");
export const pilot = async id => isSample ? sample().pilots.filter(p => p.id == id).map(tally)[0] : ask(`pilots/${+id || 0}`);
/** The robots somebody's used lately, the latest first: { parts, tier, matches, last }, or { robot } for a sample. */
export const rides = async p => isSample ? [{ robot: p.robot }] : ask(`pilots/${p.id}/robots`);
/** Every blueprint, as { kind, state }, where state is "known", "next" if it could be unlocked now, or "shut". Null if the service is too old to say. */
export const tree = async p => isSample ? null : ask(`pilots/${p.id}/tree`).catch(() => null); // which is an error, not a 404, from another site
/** Shows a page's battles or pilots, or says that they can't be had. */
export const showing = async (where, show) => {
	try { await show(); } catch (why) { console.error(why); where.innerHTML = `<h2>Can't get the matches</h2><p class="lead">The server they're kept on isn't answering. The game may still be fine: try this page again in a few minutes.</p>`; }
};
export const nothing = says => `<div class="metal"><h3>Nothing here yet</h3><p style="margin-top:10px">${says}</p></div>`;
export const MODES = { deathmatch: "Team deathmatch", arena: "Battle Arena" };
export const ratio = p => p.kills / Math.max(1, p.deaths);
export const when = at => new Date(at).toLocaleString("en-GB", { day: "numeric", month: "short", hour: "2-digit", minute: "2-digit" });
export const clock = s => `${Math.floor(s / 60)}:${String(s % 60).padStart(2, "0")}`;
