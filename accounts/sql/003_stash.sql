-- Never the same for two accounts, even if the database is started again and the numbers with it. The game names their folder after it.
alter table accounts add column uid uuid not null default gen_random_uuid();

-- What was asked for, where it's more than a kind and how many. Then tier's empty, and tech is all the tiers' together.
alter table ledger add column detail jsonb;
