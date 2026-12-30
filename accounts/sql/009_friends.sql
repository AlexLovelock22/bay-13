-- What somebody gives out so others can ask to be their friend. Made the first time they look at their friends.
alter table accounts add column code text unique;

-- One row for two people, whichever of them asked.
create table friends (
	asker bigint not null references accounts on delete cascade,
	asked bigint not null references accounts on delete cascade,
	made timestamptz not null default now(),
	since timestamptz, -- when the other said yes. Empty while they haven't
	primary key (asker, asked),
	check (asker <> asked)
);
create unique index on friends (least(asker, asked), greatest(asker, asked));
create index on friends (asked);

-- Who somebody wants nothing to do with. They aren't told.
create table blocks (
	account bigint not null references accounts on delete cascade,
	other bigint not null references accounts on delete cascade,
	made timestamptz not null default now(),
	primary key (account, other),
	check (account <> other)
);
create index on blocks (other);
