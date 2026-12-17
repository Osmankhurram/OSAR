import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';
import path from 'node:path';
const require = createRequire(process.env.COMBO_FLOW_SQL_TOOLS ? path.join(process.env.COMBO_FLOW_SQL_TOOLS, 'package.json') : import.meta.url);
const { PGlite } = require('@electric-sql/pglite');
const projectRoot = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
import { readFile } from 'node:fs/promises';
const db=new PGlite();
await db.exec(`create role anon; create role authenticated; create role service_role bypassrls; create schema auth; create table auth.users(id uuid primary key); create function auth.uid() returns uuid language sql stable as $$select (current_setting('request.jwt.claims',true)::jsonb->>'sub')::uuid$$; grant usage on schema auth to authenticated; grant execute on function auth.uid() to authenticated;`);
for(const file of ['202611120001_private_training.sql','202611120002_deletion_tombstones.sql']) await db.exec(await readFile(path.join(projectRoot, 'supabase/migrations', file),'utf8'));
const a='11111111-1111-4111-8111-111111111111',b='22222222-2222-4222-8222-222222222222',r1='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',r2='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
await db.exec(`insert into auth.users values('${a}'),('${b}'); insert into public.training_results(id,user_id,technique_id) values('${r1}','${a}','jab'),('${r2}','${b}','cross'); `);
// Seed old content before applying the update to prove existing data survives.
await db.exec(await readFile(path.join(projectRoot, 'supabase/migrations', '202611130001_senior_exercise_catalog.sql'), 'utf8'));
await db.exec(`set role authenticated; select set_config('request.jwt.claims','{"sub":"${a}","role":"authenticated"}',false);`);
let checks=0;
async function assert(sql,expected,label){const result=await db.query(sql);if(JSON.stringify(result.rows)!==JSON.stringify(expected))throw Error(label+': '+JSON.stringify(result.rows));checks++;}
async function forbidden(sql,label){try{await db.exec(sql)}catch(error){if(error.code==='42501'){checks++;return;}throw error;}throw Error(label+' unexpectedly allowed');}
await assert('select technique_id from training_results',[{technique_id:'jab'}],'owner visibility and legacy result preserved after catalog migration');
// Roll back sample new results so the existing tombstone assertions stay isolated.
await db.exec('begin');
for (const [index, technique] of ['weight-shift', 'side-step', 'mini-squat', 'heel-raise', 'march', 'arm-raise'].entries()) {
  const id = `dddddddd-dddd-4ddd-8ddd-${String(index + 1).padStart(12, '0')}`;
  await db.exec(`insert into training_results(id,user_id,technique_id) values('${id}','${a}','${technique}')`);
  await assert(`select technique_id from training_results where id='${id}'`, [{technique_id:technique}], `${technique} accepted for owner`);
}
await db.exec('rollback');
try {
  await db.exec(`insert into training_results(id,user_id,technique_id) values('eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee','${a}','unsupported-exercise')`);
  throw Error('unsupported exercise unexpectedly allowed');
} catch (error) {
  if (error.code !== '23514') throw error;
  checks++;
}

await forbidden(`insert into training_results(id,user_id,technique_id) values('cccccccc-cccc-4ccc-8ccc-cccccccccccc','${b}','hook')`,'cross user insert');
await forbidden(`update training_results set user_id='${b}' where id='${r1}'`,'owner transfer');
await forbidden('select * from apple_credentials','token access');
await db.exec(`delete from training_results where id='${r2}'; delete from training_results where id='${r1}';`);
await assert('select id from training_result_deletions',[{id:r1}],'tombstone');
await db.exec(`insert into training_results(id,user_id,technique_id) values('${r1}','${a}','jab');`);
await assert('select count(*)::int as count from training_results',[{count:0}],'resurrection');
await forbidden('delete from training_result_deletions','tombstone erase');
await db.exec('reset role');
await assert(`select technique_id from training_results where user_id='${b}'`,[{technique_id:'cross'}],'cross user delete prevented');
await db.exec(`delete from auth.users where id='${a}'; delete from auth.users where id='${b}';`);
await assert('select count(*)::int as count from training_result_deletions',[{count:0}],'cascade tombstones');
await assert('select count(*)::int as count from training_results',[{count:0}],'cascade history');
console.log(`${checks} database catalog/authorization/deletion checks passed against PGlite PostgreSQL`);
await db.close();
