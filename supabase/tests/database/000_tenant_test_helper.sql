-- installs helper functions in schema "tests" on the LOCAL test database.
-- they impersonate users, so they must never exist in production.

create extension if not exists pgtap with schema extensions;

begin;

create schema if not exists tests;
grant usage on schema tests to anon, authenticated, service_role;

-- clerk-shaped claims document. Sends BOTH the v1 (org_id) and v2 (o.id)organization shapes so this works with whichever your V5 function reads.
create or replace function tests.claims(
  p_user_id text, p_org_id text default null, p_org_role text default 'member'
) returns jsonb language sql immutable as $$
  select jsonb_strip_nulls(jsonb_build_object(
    'role', 'authenticated',
    'sub', p_user_id,
    'v', 2,
    'org_id', p_org_id,
    'org_role', case when p_org_id is null then null else 'org:' || p_org_role end,
    'o', case when p_org_id is null then null
              else jsonb_build_object('id', p_org_id, 'rol', p_org_role) end
  ));
$$;

-- become a signed-in user (optionally with an active org) until the transaction ends.
create or replace function tests.act_as(p_user_id text, p_org_id text default null)
returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', tests.claims(p_user_id, p_org_id)::text, true);
  perform set_config('request.jwt.claim.sub', p_user_id, true);
  perform set_config('role', 'authenticated', true);
end;
$$;

-- become anonymous role.
create or replace function tests.act_as_anon()
returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', '{"role":"anon"}', true);
  perform set_config('request.jwt.claim.sub', '', true);
  perform set_config('role', 'anon', true);
end;
$$;

-- back to the owner role (bypasses RLS) for arranging data and verifying results.
create or replace function tests.reset()
returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', '{}', true);
  perform set_config('request.jwt.claim.sub', '', true);
  execute 'reset role';
end;
$$;

-- runs a statement and returns its SQLSTATE ('ok' when it succeeded).
create or replace function tests.sqlstate_of(p_sql text)
returns text language plpgsql as $$
begin
  execute p_sql;
  return 'ok';
exception when others then
  return sqlstate;
end;
$$;

-- runs an INSERT/UPDATE/DELETE and returns how many rows it touched.
create or replace function tests.rows_affected(p_sql text)
returns bigint language plpgsql as $$
declare n bigint;
begin
  execute p_sql;
  get diagnostics n = row_count;
  return n;
end;
$$;

grant execute on all functions in schema tests to anon, authenticated, service_role;

commit;

-- pg_prove needs TAP output from every file.
begin;
select plan(1);
select ok(true, 'tenant test helpers installed');
select * from finish();
rollback;