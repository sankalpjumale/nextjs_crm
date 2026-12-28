import "server-only";
import { isAppError } from "@/lib/errors/app-errors";
import { redact } from "./redact";

const MAX_MESSAGE = 500
const MAX_STACK_LINES = 12
const MAX_DEPTH = 3

export function serializeError(error: unknown, depth = 0): Record<string, unknown> {
  if (typeof error !== "object" || error === null) {
    return { value: String(error).slice(0, MAX_MESSAGE) }
  }
  const e = error as Record<string, unknown>;
  const out: Record<string, unknown> = {
    name: typeof e.name === "string" ? e.name : "Error",
    message: typeof e.message === "string" ? e.message.slice(0, MAX_MESSAGE) : undefined
  }
  //postgREST errors carry `code` and `hint`. We deliberately do NOT copy `details`:
  //postgres puts row values there ("Key (email)=(a@b.com) already exists").
  if (typeof e.code === "string") out.code = e.code
  if (typeof e.hint === "string") out.hint = e.hint.slice(0, 200)
  if (typeof e.digest === "string") out.digest = e.digest; // Next.js render-error digest
  if (typeof e.stack === "string") {
    out.stack = e.stack.split("\n").slice(0, MAX_STACK_LINES).join("\n");
  }
  if (isAppError(error) && error.context) out.context = redact(error.context);
  if (e.cause !== undefined && depth < MAX_DEPTH) out.cause = serializeError(e.cause, depth + 1);
  return out
}