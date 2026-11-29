-- supabase/migrations/<timestamp>_tenant_foundation.sql

-- 1. Shared trigger function used by every tenant table to keep updated_at honest.
--    security invoker + empty search_path: it only touches NEW, nothing else.
create or replace function public.set_updated_at()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

-- Postgres checks EXECUTE on a trigger function when the trigger is CREATED
-- (by the migration role), not each time it fires. So no app role needs a grant.
-- We still state the privileges on purpose: nobody can call it directly.
revoke all on function public.set_updated_at() from public, anon, authenticated;

-- 2. Defensive: the V6 mirror tables must be invisible to anon. If a legacy
--    default grant exists, this removes it; if not, it is a harmless no-op.
revoke all on table
  public.users,
  public.organizations,
  public.organization_memberships
from anon;