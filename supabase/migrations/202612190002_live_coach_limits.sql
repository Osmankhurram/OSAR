begin;

-- One rate counter per account. Never store the SDP, exercise, audio or video here.
create table public.live_coach_limits (
  user_id uuid primary key references auth.users(id) on delete cascade,
  window_start timestamptz not null,
  last_start timestamptz not null,
  starts integer not null check (starts between 1 and 30)
);
alter table public.live_coach_limits enable row level security;
revoke all on public.live_coach_limits from public, anon, authenticated;
grant select, insert, update on public.live_coach_limits to service_role;

-- The broker checks identity before calling this RPC. A single upsert locks
-- the account row so simultaneous requests cannot bypass the cooldown.
create function public.reserve_live_coach(account_id uuid) returns boolean
language plpgsql security invoker set search_path = '' as $$
declare
  requested_at timestamptz := statement_timestamp();
  cutoff timestamptz := requested_at - interval '1 hour';
begin
  insert into public.live_coach_limits as quota(user_id, window_start, last_start, starts)
  values (account_id, requested_at, requested_at, 1)
  on conflict (user_id) do update set
    window_start = case when quota.window_start <= cutoff then requested_at else quota.window_start end,
    last_start = requested_at,
    starts = case when quota.window_start <= cutoff then 1 else quota.starts + 1 end
  where quota.last_start <= requested_at - interval '10 seconds'
    and (quota.window_start <= cutoff or quota.starts < 30);
  return found;
end;
$$;
revoke all on function public.reserve_live_coach(uuid) from public, anon, authenticated;
grant execute on function public.reserve_live_coach(uuid) to service_role;
commit;
