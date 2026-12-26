-- A player. How they sign in is kept apart from who they are, so there can be other ways than Steam later.
create table accounts (
	id bigint generated always as identity primary key,
	named text not null,
	bolts bigint not null check (bolts >= 0),
	tech integer[] not null check (0 <= all (tech)), -- points of each tier, tier 1's first
	made timestamptz not null default now(),
	seen timestamptz not null default now()
);

create table identities (
	provider text not null, -- steam
	subject text not null, -- who they are there: a Steam ID
	account bigint not null references accounts on delete cascade,
	primary key (provider, subject)
);
create index on identities (account);

-- Someone who's signed in. Only a hash of what their game was given is kept, so a copy of the database signs nobody in.
create table sessions (
	token bytea primary key,
	account bigint not null references accounts on delete cascade,
	until timestamptz not null
);
create index on sessions (account);

-- Someone who's on their way through signing in: the game started it, and it's waiting for their browser.
create table signins (
	id text primary key, -- in the address the browser opens
	secret bytea not null, -- a hash of what only the game knows
	code text not null, -- shown in both, so they can see it's theirs
	browser bytea, -- a hash of what only that browser knows
	account bigint references accounts on delete cascade, -- once it's worked
	until timestamptz not null
);

create table blueprints (
	account bigint not null references accounts on delete cascade,
	kind integer not null,
	primary key (account, kind)
);

create table owned (
	account bigint not null references accounts on delete cascade,
	kind integer not null,
	many integer not null check (many between 0 and 999),
	primary key (account, kind)
);

-- Everything that's ever changed what somebody has. Each change has a number made up by whoever asked for it, so asking twice does it once.
create table ledger (
	account bigint not null references accounts on delete cascade,
	request uuid not null,
	made timestamptz not null default now(),
	what text not null,
	kind integer,
	many integer not null default 0,
	bolts bigint not null default 0,
	tier integer,
	tech integer not null default 0,
	primary key (account, request)
);
