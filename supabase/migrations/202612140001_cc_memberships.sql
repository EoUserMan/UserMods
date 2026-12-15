-- Shared CC authorization for UserMods and EoUser-BR.
-- CC applications remain in public.cc_requests. This table is the canonical entitlement.
create table if not exists public.cc_memberships (
  user_id uuid primary key references auth.users(id) on delete cascade,
  status text not null check (status in ('approved', 'revoked')),
  approved_at timestamptz,
  revoked_at timestamptz,
  reviewed_by uuid references auth.users(id),
  updated_at timestamptz not null default now()
);

create index if not exists cc_memberships_status_idx
  on public.cc_memberships (status, updated_at desc);
create index if not exists cc_memberships_reviewed_by_idx
  on public.cc_memberships (reviewed_by);

alter table public.cc_memberships enable row level security;
revoke all on public.cc_memberships from anon, authenticated;
grant select on public.cc_memberships to authenticated;
grant select, insert, update, delete on public.cc_memberships to service_role;

drop policy if exists "Users read own CC membership" on public.cc_memberships;
create policy "Users read own CC membership"
  on public.cc_memberships for select to authenticated
  using (
    (select auth.uid()) = user_id
    or (select auth.jwt() -> 'app_metadata' ->> 'role') = 'owner'
  );

-- Invoker function; only the service_role can execute it.
-- It updates the application and entitlement in one database transaction.
create or replace function public.review_cc_request(
  p_request_id uuid,
  p_decision text,
  p_reviewer_id uuid,
  p_target_user_id uuid default null
)
returns jsonb
language plpgsql
security invoker
set search_path = pg_catalog
as $$
declare
  v_request public.cc_requests%rowtype;
begin
  if p_decision = 'revoked' then
    if p_target_user_id is null then
      raise exception 'target user is required for revocation' using errcode = '22023';
    end if;
    insert into public.cc_memberships (
      user_id, status, revoked_at, reviewed_by, updated_at
    ) values (
      p_target_user_id, 'revoked', pg_catalog.now(), p_reviewer_id, pg_catalog.now()
    )
    on conflict (user_id) do update set
      status = 'revoked',
      revoked_at = pg_catalog.now(),
      reviewed_by = excluded.reviewed_by,
      updated_at = pg_catalog.now();
    return pg_catalog.jsonb_build_object(
      'success', true, 'user_id', p_target_user_id, 'status', 'revoked'
    );
  end if;

  if p_decision not in ('approved', 'rejected') then
    raise exception 'invalid decision' using errcode = '22023';
  end if;

  select * into v_request
  from public.cc_requests
  where id = p_request_id and status = 'pending'
  for update;
  if not found then
    raise exception 'request not found or already reviewed' using errcode = 'P0002';
  end if;

  update public.cc_requests
  set status = p_decision,
      reviewed_by = p_reviewer_id,
      reviewed_at = pg_catalog.now()
  where id = p_request_id;

  if p_decision = 'approved' then
    insert into public.cc_memberships (
      user_id, status, approved_at, revoked_at, reviewed_by, updated_at
    ) values (
      v_request.user_id, 'approved', pg_catalog.now(), null, p_reviewer_id, pg_catalog.now()
    )
    on conflict (user_id) do update set
      status = 'approved',
      approved_at = pg_catalog.now(),
      revoked_at = null,
      reviewed_by = excluded.reviewed_by,
      updated_at = pg_catalog.now();
  end if;

  return pg_catalog.jsonb_build_object(
    'success', true,
    'request_id', p_request_id,
    'user_id', v_request.user_id,
    'status', p_decision
  );
end;
$$;

revoke all on function public.review_cc_request(uuid, text, uuid, uuid) from public, anon, authenticated;
grant execute on function public.review_cc_request(uuid, text, uuid, uuid) to service_role;

notify pgrst, 'reload schema';
