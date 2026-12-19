begin;
set local search_path = public, extensions;
create extension if not exists pgtap with schema extensions;
select plan(23);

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
select lives_ok($$insert into public.training_results(id,user_id,technique_id) values ('dddddddd-dddd-4ddd-8ddd-000000000009','44444444-4444-4444-8444-444444444444','seated-march')$$, 'Owner can save seated-march');
select lives_ok($$insert into public.training_results(id,user_id,technique_id) values ('dddddddd-dddd-4ddd-8ddd-000000000010','44444444-4444-4444-8444-444444444444','knee-extension')$$, 'Owner can save knee-extension');
select lives_ok($$insert into public.training_results(id,user_id,technique_id) values ('dddddddd-dddd-4ddd-8ddd-000000000011','44444444-4444-4444-8444-444444444444','sit-to-stand')$$, 'Owner can save sit-to-stand');
select lives_ok($$insert into public.training_results(id,user_id,technique_id) values ('dddddddd-dddd-4ddd-8ddd-000000000012','44444444-4444-4444-8444-444444444444','seated-side-bend')$$, 'Owner can save seated-side-bend');
select lives_ok($$insert into public.training_results(id,user_id,technique_id) values ('dddddddd-dddd-4ddd-8ddd-000000000013','44444444-4444-4444-8444-444444444444','seated-reach')$$, 'Owner can save seated-reach');
select lives_ok($$insert into public.training_results(id,user_id,technique_id) values ('dddddddd-dddd-4ddd-8ddd-000000000014','44444444-4444-4444-8444-444444444444','seated-row')$$, 'Owner can save seated-row');
select lives_ok($$insert into public.training_results(id,user_id,technique_id) values ('dddddddd-dddd-4ddd-8ddd-000000000015','44444444-4444-4444-8444-444444444444','bicep-curl')$$, 'Owner can save bicep-curl');
select lives_ok($$insert into public.training_results(id,user_id,technique_id) values ('dddddddd-dddd-4ddd-8ddd-000000000016','44444444-4444-4444-8444-444444444444','front-raise')$$, 'Owner can save front-raise');
select lives_ok($$insert into public.training_results(id,user_id,technique_id) values ('dddddddd-dddd-4ddd-8ddd-000000000017','44444444-4444-4444-8444-444444444444','shoulder-shrug')$$, 'Owner can save shoulder-shrug');
select lives_ok($$insert into public.training_results(id,user_id,technique_id) values ('dddddddd-dddd-4ddd-8ddd-000000000018','44444444-4444-4444-8444-444444444444','side-leg-raise')$$, 'Owner can save side-leg-raise');
select lives_ok($$insert into public.training_results(id,user_id,technique_id) values ('dddddddd-dddd-4ddd-8ddd-000000000019','44444444-4444-4444-8444-444444444444','hamstring-curl')$$, 'Owner can save hamstring-curl');
select lives_ok($$insert into public.training_results(id,user_id,technique_id) values ('dddddddd-dddd-4ddd-8ddd-000000000020','44444444-4444-4444-8444-444444444444','side-tap')$$, 'Owner can save side-tap');
select lives_ok($$insert into public.training_results(id,user_id,technique_id) values ('dddddddd-dddd-4ddd-8ddd-000000000021','44444444-4444-4444-8444-444444444444','forward-tap')$$, 'Owner can save forward-tap');
select lives_ok($$insert into public.training_results(id,user_id,technique_id) values ('dddddddd-dddd-4ddd-8ddd-000000000022','44444444-4444-4444-8444-444444444444','supported-knee-lift')$$, 'Owner can save supported-knee-lift');
select is((select count(*)::integer from public.training_results), 21, 'All 20 exercises and a legacy result persist');

select * from finish();
rollback;
