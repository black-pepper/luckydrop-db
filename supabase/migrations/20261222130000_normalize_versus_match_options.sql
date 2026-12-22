begin;

-- Run after all writers using the prior VS schema have stopped.
lock table public.versus_matches, public.versus_votes, public.versus_chats in access exclusive mode;

create table public.versus_match_options (
  match_id bigint not null,
  option_id bigint not null,
  content_id bigint not null,
  ordinal integer not null check (ordinal in (0, 1)),
  vote_count bigint check (vote_count >= 0),
  primary key (match_id, option_id),
  unique (match_id, ordinal),
  foreign key (content_id, match_id) references public.versus_matches (content_id, id),
  foreign key (content_id, option_id) references public.versus_options (content_id, id)
);

alter table public.versus_match_options enable row level security;
revoke all on table public.versus_match_options from PUBLIC, anon, authenticated;

insert into public.versus_match_options (match_id, option_id, content_id, ordinal, vote_count)
select m.id, slot.option_id, m.content_id, slot.ordinal, slot.vote_count
from public.versus_matches m
cross join lateral (values (0, m.a_id, m.a_count), (1, m.b_id, m.b_count)) slot(ordinal, option_id, vote_count)
where slot.option_id is not null;

alter table public.versus_votes add column option_id bigint;
alter table public.versus_chats add column option_id bigint;

update public.versus_votes v
set option_id = a.option_id
from public.versus_match_options a
where a.match_id = v.match_id and a.ordinal = case v.side when 'A' then 0 when 'B' then 1 end;

update public.versus_chats c
set option_id = a.option_id
from public.versus_match_options a
where a.match_id = c.match_id and a.ordinal = case c.side when 'A' then 0 when 'B' then 1 end;

do $$
begin
  if exists (
    select 1 from public.versus_matches m
    left join public.versus_match_options a on a.match_id = m.id and a.ordinal = 0
    left join public.versus_match_options b on b.match_id = m.id and b.ordinal = 1
    where (a.option_id, a.vote_count, b.option_id, b.vote_count)
      is distinct from (m.a_id, m.a_count, m.b_id, m.b_count)
      or (m.phase in ('OPEN', 'CLOSED') and (a.option_id is null or b.option_id is null))
      or (m.phase = 'BYE' and (a.option_id is null or b.option_id is not null or m.winner_id is distinct from a.option_id))
      or (m.phase = 'CLOSED' and (a.vote_count is null or b.vote_count is null))
      or (m.phase <> 'CLOSED' and (a.vote_count is not null or b.vote_count is not null))
  ) or exists (
    select 1 from public.versus_votes where (side is null) <> (option_id is null)
  ) then
    raise exception 'VS match assignments, aggregates or vote mapping are incomplete';
  end if;
end
$$;

alter table public.versus_matches
  add constraint versus_matches_winner_assignment_fkey
    foreign key (id, winner_id) references public.versus_match_options (match_id, option_id),
  add constraint versus_matches_closed_at_check check (phase <> 'CLOSED' or closed_at is not null);

alter table public.versus_votes
  add constraint versus_votes_assignment_fkey
    foreign key (match_id, option_id) references public.versus_match_options (match_id, option_id);

alter table public.versus_chats
  alter column option_id set not null,
  add constraint versus_chats_assignment_fkey
    foreign key (match_id, option_id) references public.versus_match_options (match_id, option_id);

drop index public.idx_versus_chats_visible_match_side;
create index idx_versus_chats_visible_match_option
  on public.versus_chats (match_id, option_id, id desc) where hidden_at is null;

alter table public.versus_votes drop column side;
alter table public.versus_chats drop column side;
alter table public.versus_matches
  drop constraint versus_matches_content_id_winner_id_fkey,
  drop column a_id, drop column b_id, drop column a_count, drop column b_count;

commit;
