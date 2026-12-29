-- Blocks have a price now. They used to be free, so nobody was down as having any: everyone has as many as the robot in their garage with the most.
-- The numbers are cubes, wedges, corners and inner corners (RCGrid.Part), with 100 more for each tier.
alter table owned drop constraint owned_many_check;
alter table owned add constraint owned_many_check check (many between 0 and 9999);

insert into owned (account, kind, many)
select account, kind, max(many) from (
	select robots.account, (part->>3)::integer as kind, count(*)::integer as many
	from robots cross join lateral jsonb_array_elements(robots.parts) as part
	where robots.deleted is null and jsonb_array_length(part) = 6 and (part->>3)::integer % 100 in (1, 6, 7, 8) and (part->>3)::integer between 1 and 499
	group by robots.account, robots.key, (part->>3)::integer
) as needs
group by account, kind
on conflict (account, kind) do update set many = greatest(owned.many, excluded.many);
