-- The three small things there are for each player to do that day (build/challenges.gd), made when they're first asked for or a match counts towards them.
create table challenges (
	account bigint not null references accounts on delete cascade,
	day date not null, -- by UTC
	slot integer not null check (slot between 0 and 2), -- one of each set
	key text not null,
	tier integer not null default 0, -- of the robot it asks for, or 0
	done integer not null default 0,
	paid boolean not null default false,
	was text, -- what it was before they swapped it
	primary key (account, day, slot)
);
