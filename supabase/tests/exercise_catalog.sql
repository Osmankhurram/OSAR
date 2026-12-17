begin;
set local search_path = public, extensions;
create extension if not exists pgtap with schema extensions;
select plan(9);

insert into auth.users(id, aud, role, email) values
 ('44444444-4444-4444-8444-444444444444', 'authenticated', 'authenticated', 'exercise-catalog@example.invalid');
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"44444444-4444-4444-8444-444444444444","role":"authenticated"}', true);

select lives_ok($$insert into public.training_results(id,user_id,technique_id) values ('dddddddd-dddd-4ddd-8ddd-000000000001','44444444-4444-4444-8444-444444444444','weight-shift')$$, 'Owner can save weight shifts');
select lives_ok($$insert into public.training_results(id,user_id,technique_id) values ('dddddddd-dddd-4ddd-8ddd-000000000002','44444444-4444-4444-8444-444444444444','side-step')$$, 'Owner can save side steps');
select lives_ok($$insert into public.training_results(id,user_id,technique_id) values ('dddddddd-dddd-4ddd-8ddd-000000000003','44444444-4444-4444-8444-444444444444','mini-squat')$$, 'Owner can save mini squats');
select lives_ok($$insert into public.training_results(id,user_id,technique_id) values ('dddddddd-dddd-4ddd-8ddd-000000000004','44444444-4444-4444-8444-444444444444','heel-raise')$$, 'Owner can save heel raises');
select lives_ok($$insert into public.training_results(id,user_id,technique_id) values ('dddddddd-dddd-4ddd-8ddd-000000000005','44444444-4444-4444-8444-444444444444','march')$$, 'Owner can save marching');
select lives_ok($$insert into public.training_results(id,user_id,technique_id) values ('dddddddd-dddd-4ddd-8ddd-000000000006','44444444-4444-4444-8444-444444444444','arm-raise')$$, 'Owner can save arm raises');
select lives_ok($$insert into public.training_results(id,user_id,technique_id) values ('dddddddd-dddd-4ddd-8ddd-000000000007','44444444-4444-4444-8444-444444444444','jab')$$, 'Legacy exercise IDs remain accepted');
select throws_ok($$insert into public.training_results(id,user_id,technique_id) values ('dddddddd-dddd-4ddd-8ddd-000000000008','44444444-4444-4444-8444-444444444444','unsupported-exercise')$$, '23514', null, 'Unsupported exercise ID is rejected');
select is((select count(*)::integer from public.training_results), 7, 'All six new exercises and the legacy result persist');

select * from finish();
rollback;
