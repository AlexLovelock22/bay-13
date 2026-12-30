-- How far everyone's climbed through the levels, in steps (build/levels.gd). Whoever's played already gets what those matches would have given them:
-- a step for each they saw through and did something in, and another for a win till they've 19.
alter table accounts add column climbed int not null default 0;

with fought as (
	select f.account, b.ended, b.request, 1 + (b.score[f.team + 1] > b.score[2 - f.team])::int as gain
	from fighters f join battles b on b.request = f.battle
	where f.account is not null and b.finished and f.stayed and f.worth > 0 and f.seconds * 3 >= b.seconds
), ran as (
	select account, sum(gain) over so_far as steps, count(*) over so_far as many from fought window so_far as (partition by account order by ended, request rows unbounded preceding)
), quick as (
	select account, min(many) filter (where steps >= 19) as till, max(many) as many, max(steps) as steps from ran group by account
)
update accounts a set climbed = coalesce((select r.steps + q.many - q.till from ran r where r.account = q.account and r.many = q.till), q.steps) from quick q where a.id = q.account;
