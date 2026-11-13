begin;
set local search_path = public, extensions;
create extension if not exists pgtap with schema extensions;
select plan(9);

insert into auth.users (id, aud, role, email) values
 ('11111111-1111-4111-8111-111111111111', 'authenticated', 'authenticated', 'rls-a@example.invalid'),
 ('22222222-2222-4222-8222-222222222222', 'authenticated', 'authenticated', 'rls-b@example.invalid');
insert into public.training_results(id, user_id, technique_id) values
 ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','11111111-1111-4111-8111-111111111111','jab'),
 ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','22222222-2222-4222-8222-222222222222','cross');
insert into public.apple_credentials(user_id, encrypted_refresh_token) values ('11111111-1111-4111-8111-111111111111','test-ciphertext');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}', true);
select is((select count(*)::integer from public.training_results), 1, 'Only own result is visible');
select is((select technique_id from public.training_results limit 1), 'jab', 'Visible result belongs to caller');
select throws_ok($$insert into public.training_results(id,user_id,technique_id) values ('cccccccc-cccc-4ccc-8ccc-cccccccccccc','22222222-2222-4222-8222-222222222222','jab')$$, '42501', null, 'Cannot insert as another user');
select throws_ok($$update public.training_results set user_id='22222222-2222-4222-8222-222222222222' where id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'$$, '42501', null, 'Cannot transfer ownership');
select throws_ok($$select * from public.apple_credentials$$, '42501', null, 'Cannot read Apple token ciphertext');
delete from public.training_results where id='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
select lives_ok($$insert into public.training_results(id,user_id,technique_id) values ('dddddddd-dddd-4ddd-8ddd-dddddddddddd','11111111-1111-4111-8111-111111111111','hook')$$, 'Can insert own result');

reset role;
select is((select count(*)::integer from public.training_results where user_id='22222222-2222-4222-8222-222222222222'), 1, 'Other user result survived attempted delete');
delete from auth.users where id='11111111-1111-4111-8111-111111111111';
select is((select count(*)::integer from public.training_results where user_id='11111111-1111-4111-8111-111111111111'), 0, 'Account deletion cascades results');
select is((select count(*)::integer from public.apple_credentials), 0, 'Account deletion cascades Apple ciphertext');
select * from finish();
rollback;
