begin;

-- Prevent re-use of a signed subscription by another account, including for
-- legacy and guest purchases that have no appAccountToken. No receipt is stored.
create table public.live_coach_subscriptions (
  fingerprint text primary key check (fingerprint ~ '^[0-9a-f]{64}$'),
  user_id uuid not null references auth.users(id) on delete cascade
);
create index live_coach_subscriptions_user_id_idx on public.live_coach_subscriptions(user_id);
alter table public.live_coach_subscriptions enable row level security;
revoke all on public.live_coach_subscriptions from public, anon, authenticated, service_role;
grant select, insert on public.live_coach_subscriptions to service_role;

-- The unique index chooses a single owner even on simultaneous first claims.
-- This records ownership only. The broker rechecks paid access with Apple on every set.
create function public.link_live_coach_subscription(account_id uuid, subscription_key text)
returns boolean language plpgsql security invoker set search_path = '' as $$
begin
  insert into public.live_coach_subscriptions(fingerprint, user_id)
    values (subscription_key, account_id)
    on conflict (fingerprint) do nothing;
  return exists (
    select 1 from public.live_coach_subscriptions
    where fingerprint = subscription_key and user_id = account_id
  );
end;
$$;
revoke all on function public.link_live_coach_subscription(uuid, text) from public, anon, authenticated;
grant execute on function public.link_live_coach_subscription(uuid, text) to service_role;

commit;
