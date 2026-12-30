-- Whether they've been paid for winning the tutorial's fight, which is only ever done once.
alter table accounts add column taught boolean not null default false;
