-- Permanently reserve the single owner role to the first Google identity
-- that links the configured owner Friend Code.
create table if not exists public.usermods_owner_claim (
  id boolean primary key default true check (id = true),
  google_sub text not null check (char_length(google_sub) between 1 and 255),
  claimed_at timestamptz not null default now()
);

alter table public.usermods_owner_claim enable row level security;
revoke all on public.usermods_owner_claim from anon, authenticated;
grant select, insert on public.usermods_owner_claim to service_role;
