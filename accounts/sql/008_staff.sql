-- Whoever looks after the game besides its owner, who's named in the settings (BAY13_OWNER) and not here.
create table staff (
	account bigint primary key references accounts on delete cascade,
	made timestamptz not null default now()
);

-- Signed in to the staff page. As with sessions, only a hash is kept.
create table staff_sessions (
	token bytea primary key,
	account bigint not null references accounts on delete cascade,
	until timestamptz not null
);

-- What players have said about each other.
create table reports (
	id bigint generated always as identity primary key,
	made timestamptz not null default now(),
	teller bigint references accounts on delete set null,
	about bigint not null references accounts on delete cascade,
	named text not null, -- what they were called then
	reason text not null,
	tier integer not null,
	done timestamptz, -- when somebody had dealt with it
	done_by bigint references accounts on delete set null
);
create index on reports (about) where done is null;
create index on reports (teller, made);

create table bans (
	account bigint primary key references accounts on delete cascade,
	made timestamptz not null default now(),
	until timestamptz, -- null is for good
	made_by bigint references accounts on delete set null
);

-- Somebody the match server's to send away, once.
create table kicks (
	id bigint generated always as identity primary key,
	account bigint not null references accounts on delete cascade,
	made timestamptz not null default now(),
	made_by bigint references accounts on delete set null
);

-- When the match server's going to restart, so it can say so. One row, or none.
create table restart (
	only_one boolean primary key default true check (only_one),
	due timestamptz not null
);
