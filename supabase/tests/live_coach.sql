begin;
set local search_path = public, extensions;
create extension if not exists pgtap with schema extensions;
select plan(16);

insert into auth.users(id, aud, role, email) values
  ('66666666-6666-4666-8666-666666666666', 'authenticated', 'authenticated', 'coach-a@example.invalid'),
  ('77777777-7777-4777-8777-777777777777', 'authenticated', 'authenticated', 'coach-b@example.invalid');

select ok(not has_function_privilege('anon', 'public.reserve_live_coach(uuid)', 'execute'), 'Guests cannot request sessions directly');
select ok(not has_function_privilege('authenticated', 'public.reserve_live_coach(uuid)', 'execute'), 'Accounts cannot reserve for another user');
select ok(not has_table_privilege('authenticated', 'public.live_coach_limits', 'select,update,insert,delete'), 'Accounts cannot inspect or reset counters');
select ok(not has_function_privilege('anon', 'public.link_live_coach_subscription(uuid,text)', 'execute'), 'Guests cannot bind transactions');
select ok(not has_function_privilege('authenticated', 'public.link_live_coach_subscription(uuid,text)', 'execute'), 'Accounts cannot bind transactions');
select ok(not has_table_privilege('authenticated', 'public.live_coach_subscriptions', 'select,update,insert,delete'), 'Accounts cannot read or edit subscription ownership');

set local role service_role;
select ok(public.link_live_coach_subscription('66666666-6666-4666-8666-666666666666', repeat('a',64)), 'First verified customer claims the subscription');
select ok(public.link_live_coach_subscription('66666666-6666-4666-8666-666666666666', repeat('a',64)), 'Owner can reuse their subscription');
select ok(not public.link_live_coach_subscription('77777777-7777-4777-8777-777777777777', repeat('a',64)), 'Another account cannot replay the subscription');
select ok(public.reserve_live_coach('66666666-6666-4666-8666-666666666666'), 'First session succeeds');
select ok(not public.reserve_live_coach('66666666-6666-4666-8666-666666666666'), 'Immediate repeat is limited');
select ok(public.reserve_live_coach('77777777-7777-4777-8777-777777777777'), 'Accounts have independent quotas');
update public.live_coach_limits set starts = 30, window_start = now() - interval '30 minutes', last_start = now() - interval '1 minute';
select ok(not public.reserve_live_coach('66666666-6666-4666-8666-666666666666'), 'Hourly limit applies after cooldown');
update public.live_coach_limits set window_start = now() - interval '61 minutes';
select ok(public.reserve_live_coach('66666666-6666-4666-8666-666666666666'), 'New window resets quota');
reset role;
delete from auth.users where id = '66666666-6666-4666-8666-666666666666';
select is((select count(*)::int from public.live_coach_limits where user_id = '66666666-6666-4666-8666-666666666666'), 0, 'User deletion removes their counter');
select is((select count(*)::int from public.live_coach_subscriptions where user_id = '66666666-6666-4666-8666-666666666666'), 0, 'User deletion removes their subscription binding');

select * from finish();
rollback;
