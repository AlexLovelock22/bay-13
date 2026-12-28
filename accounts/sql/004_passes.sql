-- Lets somebody into a match, once. Their game asks for one and hands it to the match server, which asks here whose it was, so the match
-- server never sees what signs them in. Only a hash is kept, as with sessions.
create table passes (
	pass bytea primary key,
	account bigint not null references accounts on delete cascade,
	until timestamptz not null
);
create index on passes (account);
