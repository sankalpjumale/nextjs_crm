import 'server-only';
import { requireTenantContext } from '@/server/auth/require-tenant-context';
import { createCurrentUserClient } from '@/server/supabase/current-user-client';
import type { TenantClient } from './types';

export type TenantDb = {
  //user-scoped client. RLS isolates the tenant
  db: TenantClient;
  userId: string;
  //for logging and cache keys ONLY. Never use it to build inserts or to "filter for security". RLS is the enforcement point (rule R4)
  orgId: string;
};

//first line of every page, layout and Server Action that touches tenant data.
//it runs the guard (redirects when signed out or without an org) and only then creates the client, so a client can't exist for an unauthenticated request
export async function getTenantDb(): Promise<TenantDb> {
  const { userId, orgId } = await requireTenantContext();
  // if createCurrentUserClient is synchronous, drop the `await`.
  const db = (await createCurrentUserClient()) as TenantClient;
  return { db, userId, orgId };
}