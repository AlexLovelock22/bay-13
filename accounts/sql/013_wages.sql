-- What a match paid each of them, for the page at /battles and the website. Empty for bots, and where it isn't known.
alter table fighters add column bolts bigint;
alter table fighters add column points integer; -- tech points, of their robot's tier

-- Matches from before this was kept: whatever that account was paid nearest to when it ended. Those who left early were paid as they went.
with near as (
	select f.battle, f.place, l.request, l.bolts, l.tech, abs(extract(epoch from l.made - b.ended)) as off
	from fighters f join battles b on b.request = f.battle join ledger l on l.account = f.account and l.what = 'pay'
		and l.made between b.ended - make_interval(secs => b.seconds) and b.ended + interval '5 minutes'
), theirs as (
	select distinct on (battle, place) * from near order by battle, place, off
), once as (
	select distinct on (request) * from theirs order by request, off
)
update fighters f set bolts = once.bolts, points = once.tech from once where f.battle = once.battle and f.place = once.place;
