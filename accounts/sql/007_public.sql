-- Short numbers for matches, for the website: "Match 214", and which came first.
alter table battles add column number bigint generated always as identity unique;

-- The robots people have fought in, each kept once however many matches it's been in. 7 bytes a part, as _ride in net/match.gd writes them.
create table rides (
	id bytea primary key, -- a hash of its parts
	parts bytea not null
);
alter table fighters add column ride bytea references rides; -- empty for bots, and from before these were kept
create index on fighters (ride);
