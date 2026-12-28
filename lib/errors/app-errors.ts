import type { FieldErrors } from "./field-errors";

export const ERROR_CODES = [
  "validation",
  "unauthenticated",
  "forbidden",
  "not_found",
  "conflict",
  "rate_limited",
  "unexpected",
] as const;
export type ErrorCode = (typeof ERROR_CODES)[number]

export const HTTP_STATUS: Record<ErrorCode, number> = {
  validation: 422,
  unauthenticated: 401,
  forbidden: 403,
  not_found: 404,
  conflict: 409,
  rate_limited: 429,
  unexpected: 500,
}

const DEFAULT_PUBLIC_MESSAGES: Record<ErrorCode, string> = {
  validation: "Some of the information you entered is not valid.",
  unauthenticated: "Your session has expired. Please sign in again.",
  forbidden: "You don't have permission to do that.",
  not_found: "We couldn't find what you were looking for.",
  conflict: "That change conflicts with existing data.",
  rate_limited: "Too many requests. Please wait a moment and try again.",
  unexpected: "Something went wrong on our side. Please try again."
}

type AppErrorInit = {
  /**safe for end users. Never interpolate user input or database text into it */
  publicMessage?: string;
  fieldErrors?: FieldErrors;
  retryAfterSeconds?: number;
  /**the underlying error. Logged, never sent to the client */
  cause?: unknown;
  /**extra debugging facts (ids, constraint names). Logged (redacted), never sent */
  context?: Record<string, unknown>;
};

export class AppError extends Error {
  //brand: lets us recognise an AppError even if the class is bundled twice
  // (Next.js can compile server code in separate layers, which breaks `instanceof`)
  readonly isAppError = true as const;
  readonly code: ErrorCode;
  readonly publicMessage: string;
  readonly fieldErrors?: FieldErrors;
  readonly retryAfterSeconds?: number;
  readonly context?: Record<string, unknown>;

  constructor(code: ErrorCode, internalMessage: string, init: AppErrorInit = {}) {
    super(internalMessage, init.cause !== undefined ? { cause: init.cause } : undefined);
    this.name = "AppError";
    this.code = code;
    this.publicMessage = init.publicMessage ?? DEFAULT_PUBLIC_MESSAGES[code];
    this.fieldErrors = init.fieldErrors;
    this.retryAfterSeconds = init.retryAfterSeconds;
    this.context = init.context;
  }

  static validation(fieldErrors: FieldErrors, init: Omit<AppErrorInit, "fieldErrors"> = {}) {
    return new AppError("validation", "Validation failed", { ...init, fieldErrors })
  }
  static unauthenticated(init: AppErrorInit = {}) {
    return new AppError("unauthenticated", "Unauthenticated", init);
  }
  static forbidden(internalMessage: string, init: AppErrorInit = {}) {
    return new AppError("forbidden", internalMessage, init);
  }
  static notFound(entity: string, init: AppErrorInit = {}) {
    return new AppError("not_found", `${entity} not found`, {
      ...init,
      publicMessage: init.publicMessage ?? `${entity} not found.`,
    });
  }
  static conflict(internalMessage: string, init: AppErrorInit = {}) {
    return new AppError("conflict", internalMessage, init)
  }
  static rateLimited(retryAfterSeconds: number, init: AppErrorInit = {}) {
    return new AppError("rate_limited", "Rate limited", { ...init, retryAfterSeconds })
  }
  static unexpected(internalMessage: string, init: AppErrorInit = {}) {
    return new AppError("unexpected", internalMessage, init)
  }
}

export function isAppError(value: unknown): value is AppError {
  return (
    typeof value === "object" &&
    value !== null &&
    (value as { isAppError?: unknown }).isAppError === true
  )
}