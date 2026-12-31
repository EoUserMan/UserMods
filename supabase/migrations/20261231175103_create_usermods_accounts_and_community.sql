-- Supabase-backed Among Us identities and community queue.
-- All access is performed by Edge Functions after validating the Innersloth/Google ID token.
-- Public clients do not receive direct table permissions; RLS is enabled as defense in depth.

create table if not exists public.usermods_game_accounts (
  google_sub text primary key check (char_length(google_sub) between 1 and 255),
  friend_code text not null check (friend_code ~ '^[^#[:space:]]{1,32}#[0-9]{4,8}$'),
  display_name text not null default '',
  role text not null default 'user' check (role in ('user', 'owner')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  last_seen_at timestamptz not null default now()
);
create unique index if not exists usermods_game_accounts_friend_code_norm_uidx
  on public.usermods_game_accounts (lower(btrim(friend_code)));

create table if not exists public.usermods_rooms (
  id uuid primary key default gen_random_uuid(),
  owner_sub text not null references public.usermods_game_accounts(google_sub) on delete restrict,
  lobby_code text not null check (lobby_code ~ '^[A-Z0-9]{4,6}$'),
  max_players integer not null default 15 check (max_players between 4 and 15),
  active boolean not null default true,
  current_queue_entry_id uuid,
  current_caller_sub text references public.usermods_game_accounts(google_sub) on delete set null,
  current_call_started_at timestamptz,
  current_call_deadline timestamptz,
  created_at timestamptz not null default now(),
  closed_at timestamptz
);
create unique index if not exists usermods_one_active_room_uidx
  on public.usermods_rooms (active) where active = true;
create index if not exists usermods_rooms_owner_created_idx
  on public.usermods_rooms(owner_sub, created_at desc);

create table if not exists public.usermods_queue_entries (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references public.usermods_rooms(id) on delete cascade,
  google_sub text not null references public.usermods_game_accounts(google_sub) on delete restrict,
  status text not null default 'waiting'
    check (status in ('waiting','called','needs_help','completed','left','skipped','kicked')),
  joined_at timestamptz not null default now(),
  called_at timestamptz,
  completed_at timestamptz
);
create unique index if not exists usermods_queue_one_active_entry_uidx
  on public.usermods_queue_entries(room_id, google_sub)
  where status in ('waiting','called','needs_help');
create index if not exists usermods_queue_order_idx
  on public.usermods_queue_entries(room_id, status, joined_at);

alter table public.usermods_rooms
  drop constraint if exists usermods_rooms_current_queue_entry_fkey;
alter table public.usermods_rooms
  add constraint usermods_rooms_current_queue_entry_fkey
  foreign key (current_queue_entry_id)
  references public.usermods_queue_entries(id) on delete set null;

create table if not exists public.usermods_messages (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references public.usermods_rooms(id) on delete cascade,
  sender_sub text references public.usermods_game_accounts(google_sub) on delete set null,
  display_name text not null default '',
  friend_code text not null default '',
  message_text text not null check (char_length(message_text) between 1 and 280),
  is_system boolean not null default false,
  is_deleted boolean not null default false,
  created_at timestamptz not null default now()
);
create index if not exists usermods_messages_room_created_idx
  on public.usermods_messages(room_id, created_at desc);

create table if not exists public.usermods_moderators (
  moderator_sub text primary key references public.usermods_game_accounts(google_sub) on delete cascade,
  assigned_by text not null references public.usermods_game_accounts(google_sub) on delete restrict,
  active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.usermods_mutes (
  room_id uuid not null references public.usermods_rooms(id) on delete cascade,
  target_sub text not null references public.usermods_game_accounts(google_sub) on delete cascade,
  created_by text not null references public.usermods_game_accounts(google_sub) on delete restrict,
  reason text not null default '',
  expires_at timestamptz not null,
  created_at timestamptz not null default now(),
  primary key(room_id, target_sub)
);

create table if not exists public.usermods_bans (
  target_sub text primary key references public.usermods_game_accounts(google_sub) on delete cascade,
  created_by text not null references public.usermods_game_accounts(google_sub) on delete restrict,
  reason text not null default '',
  created_at timestamptz not null default now()
);

create table if not exists public.usermods_reports (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references public.usermods_rooms(id) on delete cascade,
  message_id uuid references public.usermods_messages(id) on delete set null,
  reporter_sub text not null references public.usermods_game_accounts(google_sub) on delete cascade,
  target_sub text references public.usermods_game_accounts(google_sub) on delete set null,
  reason text not null default '',
  status text not null default 'open' check (status in ('open','reviewed','dismissed')),
  created_at timestamptz not null default now()
);
create index if not exists usermods_reports_room_created_idx
  on public.usermods_reports(room_id, created_at desc);

create table if not exists public.usermods_audit (
  id uuid primary key default gen_random_uuid(),
  room_id uuid references public.usermods_rooms(id) on delete set null,
  actor_sub text references public.usermods_game_accounts(google_sub) on delete set null,
  action text not null,
  target_sub text references public.usermods_game_accounts(google_sub) on delete set null,
  target_friend_code text not null default '',
  reason text not null default '',
  created_at timestamptz not null default now()
);
create index if not exists usermods_audit_created_idx
  on public.usermods_audit(created_at desc);

alter table public.usermods_game_accounts enable row level security;
alter table public.usermods_rooms enable row level security;
alter table public.usermods_queue_entries enable row level security;
alter table public.usermods_messages enable row level security;
alter table public.usermods_moderators enable row level security;
alter table public.usermods_mutes enable row level security;
alter table public.usermods_bans enable row level security;
alter table public.usermods_reports enable row level security;
alter table public.usermods_audit enable row level security;

revoke all on public.usermods_game_accounts from anon, authenticated;
revoke all on public.usermods_rooms from anon, authenticated;
revoke all on public.usermods_queue_entries from anon, authenticated;
revoke all on public.usermods_messages from anon, authenticated;
revoke all on public.usermods_moderators from anon, authenticated;
revoke all on public.usermods_mutes from anon, authenticated;
revoke all on public.usermods_bans from anon, authenticated;
revoke all on public.usermods_reports from anon, authenticated;
revoke all on public.usermods_audit from anon, authenticated;

grant select, insert, update, delete on public.usermods_game_accounts to service_role;
grant select, insert, update, delete on public.usermods_rooms to service_role;
grant select, insert, update, delete on public.usermods_queue_entries to service_role;
grant select, insert, update, delete on public.usermods_messages to service_role;
grant select, insert, update, delete on public.usermods_moderators to service_role;
grant select, insert, update, delete on public.usermods_mutes to service_role;
grant select, insert, update, delete on public.usermods_bans to service_role;
grant select, insert, update, delete on public.usermods_reports to service_role;
grant select, insert, update, delete on public.usermods_audit to service_role;

create or replace function public.usermods_queue_advance(p_room_id uuid, p_skip_current boolean default false)
returns jsonb
language plpgsql
security invoker
set search_path = public, pg_temp
as $$
declare
  v_room public.usermods_rooms%rowtype;
  v_current public.usermods_queue_entries%rowtype;
  v_next public.usermods_queue_entries%rowtype;
begin
  select * into v_room
    from public.usermods_rooms
    where id = p_room_id and active = true
    for update;
  if not found then
    return jsonb_build_object('ok', false, 'error', 'Sala não encontrada ou encerrada.');
  end if;

  if v_room.current_queue_entry_id is not null then
    select * into v_current
      from public.usermods_queue_entries
      where id = v_room.current_queue_entry_id
      for update;
    if found then
      if p_skip_current then
        update public.usermods_queue_entries set status = 'skipped' where id = v_current.id;
        update public.usermods_rooms
          set current_queue_entry_id = null, current_caller_sub = null,
              current_call_started_at = null, current_call_deadline = null
          where id = p_room_id;
      elsif v_current.status = 'needs_help' then
        return jsonb_build_object('ok', true, 'currentEntryId', v_current.id, 'needsHelp', true);
      elsif v_current.status = 'called'
            and v_room.current_call_deadline is not null
            and v_room.current_call_deadline > now() then
        return jsonb_build_object('ok', true, 'currentEntryId', v_current.id, 'deadline', v_room.current_call_deadline);
      elsif v_current.status = 'called' then
        update public.usermods_queue_entries
          set status = 'waiting', joined_at = now() + interval '1 millisecond'
          where id = v_current.id;
        update public.usermods_rooms
          set current_queue_entry_id = null, current_caller_sub = null,
              current_call_started_at = null, current_call_deadline = null
          where id = p_room_id;
      else
        update public.usermods_rooms
          set current_queue_entry_id = null, current_caller_sub = null,
              current_call_started_at = null, current_call_deadline = null
          where id = p_room_id;
      end if;
    else
      update public.usermods_rooms
        set current_queue_entry_id = null, current_caller_sub = null,
            current_call_started_at = null, current_call_deadline = null
        where id = p_room_id;
    end if;
  end if;

  select * into v_next
    from public.usermods_queue_entries
    where room_id = p_room_id and status = 'waiting'
    order by joined_at asc, id asc
    limit 1
    for update skip locked;

  if not found then
    return jsonb_build_object('ok', true, 'currentEntryId', null);
  end if;

  update public.usermods_queue_entries set status = 'called', called_at = now() where id = v_next.id;
  update public.usermods_rooms
    set current_queue_entry_id = v_next.id, current_caller_sub = v_next.google_sub,
        current_call_started_at = now(), current_call_deadline = now() + interval '10 seconds'
    where id = p_room_id;

  return jsonb_build_object('ok', true, 'currentEntryId', v_next.id, 'currentCallerSub', v_next.google_sub,
                            'deadline', now() + interval '10 seconds');
end;
$$;

create or replace function public.usermods_queue_join(p_room_id uuid, p_google_sub text)
returns jsonb
language plpgsql
security invoker
set search_path = public, pg_temp
as $$
declare
  v_room public.usermods_rooms%rowtype;
  v_count integer;
begin
  select * into v_room from public.usermods_rooms
    where id = p_room_id and active = true for update;
  if not found then return jsonb_build_object('ok', false, 'error', 'Não há uma sala aberta.'); end if;
  if v_room.owner_sub = p_google_sub then
    return jsonb_build_object('ok', false, 'error', 'O anfitrião não entra na própria fila.');
  end if;
  if exists (select 1 from public.usermods_queue_entries
    where room_id = p_room_id and google_sub = p_google_sub and status in ('waiting','called','needs_help')) then
    return jsonb_build_object('ok', true, 'alreadyJoined', true);
  end if;
  select count(*) into v_count from public.usermods_queue_entries
    where room_id = p_room_id and status in ('waiting','called','needs_help');
  if v_count >= v_room.max_players - 1 then
    return jsonb_build_object('ok', false, 'error', 'A fila já atingiu o limite de jogadores desta sala.');
  end if;
  insert into public.usermods_queue_entries(room_id, google_sub, status) values (p_room_id, p_google_sub, 'waiting');
  perform public.usermods_queue_advance(p_room_id, false);
  return jsonb_build_object('ok', true);
end;
$$;

revoke all on function public.usermods_queue_advance(uuid, boolean) from public, anon, authenticated;
revoke all on function public.usermods_queue_join(uuid, text) from public, anon, authenticated;
grant execute on function public.usermods_queue_advance(uuid, boolean) to service_role;
grant execute on function public.usermods_queue_join(uuid, text) to service_role;
