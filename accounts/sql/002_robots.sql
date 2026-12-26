-- Goes up by one each time anything in their garage changes. 0 is a garage nothing's ever been put in.
alter table accounts add column garage bigint not null default 0;
alter table accounts add column robot_order text[] not null default '{}';

create table robots (
	account bigint not null references accounts on delete cascade,
	key text not null, -- made up by the game
	named text not null,
	parts jsonb not null, -- as RCDesign.to_data() has them
	revision bigint not null, -- what accounts.garage was when this was last changed
	changed timestamptz not null default now(),
	deleted timestamptz, -- they're kept a while, in case one's missed
	primary key (account, key)
);
