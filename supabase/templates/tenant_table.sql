-- HOW TO USE: pnpm db:new create_<table>, paste this in, replace {{table}},
-- add domain columns. Everything below happens in ONE migration.

create table public.{{table}} (
  id              uuid        primary key default gen_random_uuid(),
  organization_id text        not null default public.requesting_org_id(),

  -- domain columns go here, e.g. name text not null

  -- user references: plain text, NO foreign key (rule R6)
  created_by      text        default public.requesting_user_id(),
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),

  -- target for children's composite foreign keys; also a tenant-led index
  constraint {{table}}_org_id_id_key unique (organization_id, id)
);

-- Child tables reference parents like this (rule R8), never a plain FK:
--   company_id uuid,
--   foreign key (organization_id, company_id)
--     references public.companies (organization_id, id)
--     on delete set null (company_id)   -- column list: Postgres 15+

alter table public.{{table}} enable row level security;

create policy "{{table}}_select" on public.{{table}}
  for select to authenticated
  using (organization_id = (select public.requesting_org_id()));

create policy "{{table}}_insert" on public.{{table}}
  for insert to authenticated
  with check (organization_id = (select public.requesting_org_id()));

create policy "{{table}}_update" on public.{{table}}
  for update to authenticated
  using (organization_id = (select public.requesting_org_id()))
  with check (organization_id = (select public.requesting_org_id()));

create policy "{{table}}_delete" on public.{{table}}
  for delete to authenticated
  using (organization_id = (select public.requesting_org_id()));

-- Grants: start from nothing, add only what is needed.
revoke all on table public.{{table}} from public, anon, authenticated;
grant select, insert, update, delete on table public.{{table}} to authenticated;
grant select, insert, update, delete on table public.{{table}} to service_role;

-- Index rule (R9): every index supporting app queries LEADS with organization_id.
create index {{table}}_org_created_idx
  on public.{{table}} (organization_id, created_at desc);

create trigger {{table}}_set_updated_at
  before update on public.{{table}}
  for each row execute function public.set_updated_at();