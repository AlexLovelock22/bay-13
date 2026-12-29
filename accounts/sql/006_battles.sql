-- Every match that's been played, as the match server told it, for the page at /battles.
create table battles (
	request uuid primary key, -- made up by the match server, so telling it twice keeps it once
	ended timestamptz not null,
	tier integer not null,
	mode text not null,
	seconds integer not null,
	finished boolean not null, -- or everyone left first
	score integer[] not null -- by team
);
create index on battles (ended);

create table fighters (
	battle uuid not null references battles on delete cascade,
	place integer not null, -- as someone can leave and come back, and is then in it twice
	bot boolean not null,
	account bigint references accounts on delete set null, -- empty for bots, and for people who aren't here any more
	named text, -- only a bot's. People's names are in accounts
	team integer not null,
	tier integer not null, -- of their robot
	seconds integer not null,
	kills integer not null,
	deaths integer not null,
	damage bigint not null,
	healed bigint not null,
	worth real not null, -- damage and healing, in whole robots, which can be compared between tiers
	stayed boolean not null, -- till it ended
	died_at integer[] not null, -- how much of their robot was left each time somebody destroyed it, in hundredths
	killed_at integer[] not null, -- and of those they destroyed
	primary key (battle, place)
);
create index on fighters (account);
