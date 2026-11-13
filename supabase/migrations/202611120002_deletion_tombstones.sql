-- Preserve per-result deletion across devices that were offline. Tombstones
-- contain only UUIDs and deletion time, and disappear with account deletion.
create table public.training_result_deletions (
  id uuid primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  deleted_at timestamptz not null default now()
);
create index training_result_deletions_user on public.training_result_deletions(user_id);
alter table public.training_result_deletions enable row level security;
create policy "Read own deletions" on public.training_result_deletions for select to authenticated using ((select auth.uid()) = user_id);
revoke all on public.training_result_deletions from public, anon, authenticated;
grant select on public.training_result_deletions to authenticated;
grant all on public.training_result_deletions to service_role;

create function public.remember_training_deletion() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  -- Auth-user cascade must not recreate a foreign key to the deleted account.
  if exists (select 1 from auth.users where id = old.user_id) then
    insert into public.training_result_deletions(id, user_id) values(old.id, old.user_id)
    on conflict (id) do nothing;
  end if;
  return old;
end;
$$;
create trigger remember_training_deletion after delete on public.training_results
for each row execute function public.remember_training_deletion();

create function public.prevent_training_resurrection() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if exists (select 1 from public.training_result_deletions where id = new.id) then
    return null; -- Idempotently ignore an offline device's stale upsert.
  end if;
  return new;
end;
$$;
create trigger prevent_training_resurrection before insert or update on public.training_results
for each row execute function public.prevent_training_resurrection();
revoke all on function public.remember_training_deletion() from public, anon, authenticated;
revoke all on function public.prevent_training_resurrection() from public, anon, authenticated;
