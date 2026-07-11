create table public.participant (
  id bigserial not null,
  code character varying(100) not null,
  participant_name text not null,
  memo text null,
  user_id bigint not null,
  created_at timestamp with time zone not null default now(),
  updated_at timestamp with time zone not null default now(),
  deleted_at timestamp with time zone null,
  constraint participant_pkey primary key (id),
  constraint participant_user_id_code_key unique (user_id, code),
  constraint participant_user_id_fkey foreign key (user_id) references public.users (id)
);

create index if not exists idx_participant_user_id
on public.participant using btree (user_id);
