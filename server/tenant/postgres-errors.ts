import type { PostgrestError } from '@supabase/supabase-js';

export const PG_ERROR = {
  //RLS WITH CHECK violation, or a missing table grant
  INSUFFICIENT_PRIVILEGE: '42501',
  NOT_NULL_VIOLATION: '23502',
  FOREIGN_KEY_VIOLATION: '23503',
  UNIQUE_VIOLATION: '23505',
  CHECK_VIOLATION: '23514',
} as const;

//PostgREST's own code for ".single() matched zero rows"
export const POSTGREST_NO_ROWS = 'PGRST116';

type PgCode = (typeof PG_ERROR)[keyof typeof PG_ERROR];

export function hasPgCode(
  error: Pick<PostgrestError, 'code'> | null | undefined,
  code: PgCode,
): boolean {
  return error?.code === code;
}