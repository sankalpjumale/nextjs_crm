import "server-only";
import { AsyncLocalStorage } from "node:async_hooks";

export type RequestContext = { requestId: string; userId?: string; orgId?: string };

//asyncLocalStorage = "thread-local storage" for async code. Anything awaited inside run() can read the same store, without passing it as an argument.
const storage = new AsyncLocalStorage<RequestContext>();

//inbound ids are untrusted. Accept only a conservative pattern so a caller can't inject newlines or huge strings into our logs.
const SAFE_ID = /^[A-Za-z0-9._-]{8,64}$/;

export function resolveRequestId(incoming?: string | null): string {
  if (incoming && SAFE_ID.test(incoming)) return incoming
  return crypto.randomUUID().replaceAll("-", "").slice(0, 16) // short enough to read aloud
}

export function runWithRequestContext<T>(ctx: RequestContext, fn: () => Promise<T>): Promise<T> {
  return storage.run({ ...ctx }, fn)
}

export function getRequestContext(): RequestContext | undefined {
  return storage.getStore()
}

/**called right after the guard succeeds, so every later log line carries who did it */
export function setRequestIdentity(identity: { userId: string; orgId?: string }): void {
  const store = storage.getStore()
  if (store) {
    store.userId = identity.userId
    store.orgId = identity.orgId
  }
}