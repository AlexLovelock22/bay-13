-- What friends have said to each other by themselves. Kept for 30 days (Chat.KEPT). What's said to everyone in the lobby or to a platoon isn't here at all.
create table messages (
	id bigint generated always as identity primary key,
	teller bigint not null references accounts on delete cascade,
	told bigint not null references accounts on delete cascade,
	said text not null,
	made timestamptz not null default now(),
	seen boolean not null default false
);
create index on messages (least(teller, told), greatest(teller, told), id);
create index on messages (told, teller) where not seen;
create index on messages (made);

-- Who can play, but not say anything.
create table silences (
	account bigint primary key references accounts on delete cascade,
	made timestamptz not null default now(),
	until timestamptz, -- null is for good
	made_by bigint references accounts on delete set null
);

-- What they'd said to whoever reported them, as the service heard it. A line for each.
alter table reports add column said text not null default '';
