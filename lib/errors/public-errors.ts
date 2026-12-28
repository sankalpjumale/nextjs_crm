import type { AppError, ErrorCode } from "@/lib/errors/app-errors";
import type { FieldErrors } from "./field-errors";
import type { Result } from "@/lib/result";

/**the ONLY error shape that crosses the network. Plain data, safe to show */
export type PublicError = {
  code: ErrorCode;
  message: string;
  fieldErrors?: FieldErrors;
  retryAfterSeconds?: number;
  requestId?: string;
};

export type ActionResult<T> = Result<T, PublicError>;

// allowlist: new fields added to AppError later do NOT leak unless added here
export function toPublicError(error: AppError, requestId?: string): PublicError {
  return {
    code: error.code,
    message: error.publicMessage,
    ...(error.fieldErrors ? { fieldErrors: error.fieldErrors } : {}),
    ...(error.retryAfterSeconds !== undefined
      ? { retryAfterSeconds: error.retryAfterSeconds }
      : {}),
    ...(requestId ? { requestId } : {}),
  }
}

/**used by the client when the request never produced a response (offline, server crashed). */
export const CLIENT_NETWORK_ERROR: PublicError = {
  code: "unexpected",
  message: "We couldn't reach the server. Check your connection and try again.",
}