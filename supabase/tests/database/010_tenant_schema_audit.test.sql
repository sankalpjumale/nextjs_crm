--fails the build when ANY table in public breaks the tenant rules.
--with zero tenant tables it passes vacuously; it starts biting at V9.

begin;
create extension if not exists pgtap with schema extensions;
select plan(11);

--V6 mirror tables are intentionally NOT tenant tables (select-only mirrors).
create temp view tenant_tables as
select c.oid as oid, c.relname as name
from pg_class c
join pg_namespace n on n.oid = c.relnamespace
where n.nspname = 'public'
  and c.relkind in ('r', 'p')
  and c.relname <> all (array['users', 'organizations', 'organization_memberships']);

-- 1. RLS on everywhere (mirror tables included)
select is_empty($$
  select c.relname from pg_class c
  join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public' and c.relkind in ('r','p') and not c.relrowsecurity
$$, '1. every table in public has RLS enabled');

-- 2. organization_id: text, not null, default requesting_org_id()
select is_empty($$
  select t.name from tenant_tables t
  left join pg_attribute a on a.attrelid = t.oid and a.attname = 'organization_id' and not a.attisdropped
  left join pg_attrdef d on d.adrelid = a.attrelid and d.adnum = a.attnum
  where a.attnum is null
     or not a.attnotnull
     or a.atttypid <> 'text'::regtype
     or d.adbin is null
     or pg_get_expr(d.adbin, d.adrelid) not like '%requesting_org_id%'
$$, '2. tenant tables have organization_id text NOT NULL default requesting_org_id()');

-- 3. anon has nothing on any public table or view
select is_empty($$
  select c.relname from pg_class c
  join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public' and c.relkind in ('r','p','v','m')
    and has_table_privilege('anon', c.oid, 'select,insert,update,delete,truncate,references,trigger')
$$, '3. anon has no privileges on public tables/views');

-- 4. authenticated never holds TRUNCATE/REFERENCES/TRIGGER on tenant tables
select is_empty($$
  select t.name from tenant_tables t
  where has_table_privilege('authenticated', t.oid, 'truncate,references,trigger')
$$, '4. authenticated has no TRUNCATE/REFERENCES/TRIGGER on tenant tables');

-- 5. a policy exists for each operation, for authenticated
select is_empty($$
  select t.name || ' missing ' || cmd.c
  from tenant_tables t
  cross join (values ('SELECT'),('INSERT'),('UPDATE'),('DELETE')) as cmd(c)
  where not exists (
    select 1 from pg_policies p
    where p.schemaname = 'public' and p.tablename = t.name
      and p.cmd in (cmd.c, 'ALL')
      and p.roles = array['authenticated']::name[])
$$, '5. every tenant table has a policy for each operation');

-- 6a. policies are scoped to authenticated and mention the tenant function
select is_empty($$
  select p.tablename || '.' || p.policyname from pg_policies p
  where p.schemaname = 'public'
    and p.tablename in (select name from tenant_tables)
    and ( p.roles <> array['authenticated']::name[]
       or (coalesce(p.qual,'') || coalesce(p.with_check,'')) not like '%requesting_org_id%' )
$$, '6a. policies are authenticated-only and tenant-scoped');

-- 6b. write policies carry an explicit WITH CHECK
select is_empty($$
  select p.tablename || '.' || p.policyname from pg_policies p
  where p.schemaname = 'public'
    and p.tablename in (select name from tenant_tables)
    and p.cmd in ('INSERT','UPDATE','ALL') and p.with_check is null
$$, '6b. insert/update policies have an explicit WITH CHECK');

-- 7. some index leads with organization_id
select is_empty($$
  select t.name from tenant_tables t
  where not exists (
    select 1 from pg_index i
    where i.indrelid = t.oid
      and i.indkey[0] = (select a.attnum from pg_attribute a
                         where a.attrelid = t.oid and a.attname = 'organization_id'))
$$, '7. tenant tables have an index led by organization_id');

-- 8. no foreign keys from tenant tables to mirror tables (rules R6/R7)
select is_empty($$
  select t.name || ': ' || c.conname from pg_constraint c
  join tenant_tables t on t.oid = c.conrelid
  where c.contype = 'f'
    and c.confrelid in ('public.users'::regclass,
                        'public.organizations'::regclass,
                        'public.organization_memberships'::regclass)
$$, '8. no foreign keys to mirror tables');

-- 9. tenant-to-tenant foreign keys are composite and lead with organization_id (R8)
select is_empty($$
  select t.name || ': ' || c.conname from pg_constraint c
  join tenant_tables t on t.oid = c.conrelid
  join tenant_tables p on p.oid = c.confrelid
  where c.contype = 'f'
    and ( (select attname from pg_attribute where attrelid = c.conrelid  and attnum = c.conkey[1])  <> 'organization_id'
       or (select attname from pg_attribute where attrelid = c.confrelid and attnum = c.confkey[1]) <> 'organization_id' )
$$, '9. tenant foreign keys are composite with organization_id first');

-- 10. unique indexes include organization_id (R9)
select is_empty($$
  select i.indexrelid::regclass::text from pg_index i
  join tenant_tables t on t.oid = i.indrelid
  where i.indisunique and not i.indisprimary
    and not exists (select 1 from pg_attribute a
                    where a.attrelid = t.oid and a.attname = 'organization_id'
                      and a.attnum = any (i.indkey))
$$, '10. unique indexes are scoped per tenant');

-- 11. views must be security_invoker (R10)
select is_empty($$
  select c.relname from pg_class c
  join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public' and c.relkind = 'v'
    and not exists (select 1 from unnest(coalesce(c.reloptions, '{}'::text[])) o
                    where o in ('security_invoker=true','security_invoker=on'))
$$, '11. public views are security_invoker');

select * from finish();
rollback;