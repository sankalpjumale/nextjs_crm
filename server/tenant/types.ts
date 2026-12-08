import type { SupabaseClient } from '@supabase/supabase-js';
import type { Database } from '@/types/database.types';


//a supabase client that runs as the signed-in user (RLS applies).
//brand makes it a different type from the admin client, so a service that asks for a TenantClient cannot be handed the admin client.
//brand exists only at compile time.

export type TenantClient = SupabaseClient<Database> & {
  readonly __tenantClientBrand: 'tenant-client';
};

type PublicTables = Database['public']['Tables'];
export type TableName = keyof PublicTables;

//columns database or token owns. App code must never write them
export type ServerOwnedColumn =
  | 'id'
  | 'organization_id'
  | 'created_by'
  | 'created_at'
  | 'updated_at';

export type TenantRow<T extends TableName> = PublicTables[T]['Row'];
export type TenantInsert<T extends TableName> = Omit<
  PublicTables[T]['Insert'],
  ServerOwnedColumn
>;
export type TenantUpdate<T extends TableName> = Omit<
  PublicTables[T]['Update'],
  ServerOwnedColumn
>;