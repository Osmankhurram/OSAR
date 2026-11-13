-- No object storage bucket is provisioned: training recordings never upload.
create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text check (char_length(display_name) <= 100),
  created_at timestamptz not null default now()
);

create table public.training_results (
  id uuid primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  technique_id text not null check (technique_id in ('jab','cross','hook','one-two','one-two-hook','slip-cross')),
  created_at timestamptz not null default now(),
  score integer check (score between 0 and 100),
  cues jsonb not null default '[]'::jsonb check (jsonb_typeof(cues) = 'array' and pg_column_size(cues) <= 8192),
  metrics jsonb not null default '[]'::jsonb check (jsonb_typeof(metrics) = 'array' and pg_column_size(metrics) <= 16384),
  analysis_note text not null default '' check (char_length(analysis_note) <= 2000)
);
create index training_results_user_date on public.training_results(user_id, created_at desc);

alter table public.profiles enable row level security;
alter table public.training_results enable row level security;
create policy "Read own profile" on public.profiles for select to authenticated using ((select auth.uid()) = id);
create policy "Create own profile" on public.profiles for insert to authenticated with check ((select auth.uid()) = id);
create policy "Update own profile" on public.profiles for update to authenticated using ((select auth.uid()) = id) with check ((select auth.uid()) = id);
create policy "Read own results" on public.training_results for select to authenticated using ((select auth.uid()) = user_id);
create policy "Create own results" on public.training_results for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "Update own results" on public.training_results for update to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy "Delete own results" on public.training_results for delete to authenticated using ((select auth.uid()) = user_id);
revoke all on public.profiles, public.training_results from anon;
grant select, insert, update on public.profiles to authenticated;
grant select, insert, update, delete on public.training_results to authenticated;

-- The service role alone can read this table. Tokens are AES-256-GCM ciphertext,
-- not plaintext. The encryption key is an Edge secret, never a database column.
create table public.apple_credentials (
  user_id uuid primary key references auth.users(id) on delete cascade,
  encrypted_refresh_token text not null,
  updated_at timestamptz not null default now()
);
alter table public.apple_credentials enable row level security;
revoke all on public.apple_credentials from public, anon, authenticated;
grant select, insert, update, delete on public.apple_credentials to service_role;

comment on table public.training_results is 'Optional account-linked movement estimates; never video, image, audio, or a local filename.';
comment on table public.apple_credentials is 'Service-role-only encrypted Apple token for authorization revocation on account deletion.';
