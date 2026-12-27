-- for a real table: copy this file to <table>_isolation.test.sql, DELETE the "DDL" block (your migration already created the table), then change the table name, the column lists in the fixtures/inserts, and the plan count.

begin;
create extension if not exists pgtap with schema extensions;
select plan(15);

-- ===== DDL: mirror of supabase/templates/tenant_table.sql (table: zz_selftest)
-- Keep in sync with the template. If you change one, change the other.
create table public.zz_selftest (
  id              uuid        primary key default gen_random_uuid(),
  organization_id text        not null default public.requesting_org_id(),
  name            text        not null,
  created_by      text        default public.requesting_user_id(),
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),
  constraint zz_selftest_org_id_id_key unique (organization_id, id)
);
alter table public.zz_selftest enable row level security;
create policy "zz_selftest_select" on public.zz_selftest for select to authenticated
  using (organization_id = (select public.requesting_org_id()));
create policy "zz_selftest_insert" on public.zz_selftest for insert to authenticated
  with check (organization_id = (select public.requesting_org_id()));
create policy "zz_selftest_update" on public.zz_selftest for update to authenticated
  using (organization_id = (select public.requesting_org_id()))
  with check (organization_id = (select public.requesting_org_id()));
create policy "zz_selftest_delete" on public.zz_selftest for delete to authenticated
  using (organization_id = (select public.requesting_org_id()));
revoke all on table public.zz_selftest from public, anon, authenticated;
grant select, insert, update, delete on table public.zz_selftest to authenticated;
grant select, insert, update, delete on table public.zz_selftest to service_role;
create index zz_selftest_org_created_idx on public.zz_selftest (organization_id, created_at desc);
create trigger zz_selftest_set_updated_at before update on public.zz_selftest
  for each row execute function public.set_updated_at();
-- ===== end DDL

-- Fixtures, inserted as the table owner (bypasses RLS). Rolled back at the end.
-- Org ids are explicit because there is no token while arranging data.
insert into public.zz_selftest (id, organization_id, name, created_by) values
  ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'org_test_a', 'row of A', 'user_test_a'),
  ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', 'org_test_b', 'row of B', 'user_test_b');

-- 1. structure
select ok(
  (select relrowsecurity from pg_class where oid = 'public.zz_selftest'::regclass),
  '1. RLS is enabled');

-- 2. anonymous role is locked out entirely (no grant => permission denied)
select tests.act_as_anon();
select is(tests.sqlstate_of('select * from public.zz_selftest'), '42501',
  '2. anon cannot read the table');

-- ===== tenant A
select tests.act_as('user_test_a', 'org_test_a');

select results_eq('select id from public.zz_selftest',
  array['aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'::uuid],
  '3. A sees only A rows');

select is_empty($$select 1 from public.zz_selftest where id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'$$,
  '4. A cannot see the row of B, even by exact id');

-- a different user of the SAME org sees the same rows (tenancy, not ownership)
select tests.act_as('user_test_a2', 'org_test_a');
select results_eq('select id from public.zz_selftest',
  array['aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'::uuid],
  '5. another member of A sees the same rows');

-- insert WITHOUT organization_id: the database stamps tenant and author
select tests.act_as('user_test_a', 'org_test_a');
insert into public.zz_selftest (id, name)
  values ('cccccccc-cccc-cccc-cccc-cccccccccccc', 'inserted by A');
select is((select organization_id from public.zz_selftest where id = 'cccccccc-cccc-cccc-cccc-cccccccccccc'),
  'org_test_a', '6. default stamps the active org');
select is((select created_by from public.zz_selftest where id = 'cccccccc-cccc-cccc-cccc-cccccccccccc'),
  'user_test_a', '7. default stamps the author from the token');

select is(tests.sqlstate_of($$insert into public.zz_selftest (name, organization_id) values ('x', 'org_test_b')$$),
  '42501', '8. A cannot insert a row for B (WITH CHECK)');

select is(tests.rows_affected($$update public.zz_selftest set updated_at = now() where id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'$$),
  0::bigint, '9. A updating B''s row touches 0 rows (silent, no error)');

select is(tests.sqlstate_of($$update public.zz_selftest set organization_id = 'org_test_b' where id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'$$),
  '42501', '10. A cannot move its own row into B (WITH CHECK on UPDATE)');

select is(tests.rows_affected($$delete from public.zz_selftest where id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'$$),
  0::bigint, '11. A deleting B''s row touches 0 rows');

-- verify as owner that B's row survived untouched
select tests.reset();
select is((select count(*) from public.zz_selftest
           where id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb' and organization_id = 'org_test_b' and name = 'row of B'),
  1::bigint, '12. B''s row is intact after A''s attempts');

-- ===== tenant B (catches policies hard-coded to one tenant)
select tests.act_as('user_test_b', 'org_test_b');
select results_eq('select id from public.zz_selftest',
  array['bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'::uuid],
  '13. B sees only B rows');

-- ===== signed in but NO active organization: fail closed
select tests.act_as('user_test_a', null);
select is((select count(*) from public.zz_selftest), 0::bigint,
  '14. a user with no active org sees nothing');
select ok(
  tests.sqlstate_of($$insert into public.zz_selftest (name) values ('orphan')$$) in ('42501', '23502'),
  '15. a user with no active org cannot insert');

select * from finish();
rollback;