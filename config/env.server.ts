import "server-only";
import { z } from "zod";

const serverSchema = z.object({
  NODE_env: z
    .enum(["development", "test", "production"])
    .default("development"),
  
  SUPABASE_SECRET_KEY: z
    .string()
    .startsWith("sb_secret_", {
      message: 'Must be a Supabase secret key (sb_secret_...)'
    }),
  
  CLERK_SECRET_KEY: z
    .string()
    .startsWith("sk_", { message: "Must be a Clerk secret key (sk_...)" }),
  
  //signing secret of clerk webhook endpoint, used to verify that /api/webhooks/clerk requests really come from clerk
  CLERK_WEBHOOK_SIGNING_SECRET: z.string().startsWith("whsec_", {
    message: "Must be the Signing Secret of the Clerk webhook endpoint (whsec_...)",
  }),

  LOG_LEVEL: z.enum(["debug", "info", "warn", "error", "silent"]).default("info"),
  // safe by default: error lab is OFF unless explicitly enabled 
  ENABLE_ERROR_LAB: z
    .enum(["true", "false"])
    .default("false")
    .transform((v) => v === "true")
})

//safe parse does not crash if invalid, it returns object for both success true or false
const parsed = serverSchema.safeParse({
  NODE_env: process.env.NODE_ENV,
  SUPABASE_SECRET_KEY: process.env.SUPABASE_SECRET_KEY,
  CLERK_SECRET_KEY: process.env.CLERK_SECRET_KEY,
  CLERK_WEBHOOK_SIGNING_SECRET: process.env.CLERK_WEBHOOK_SIGNING_SECRET,
});

if (!parsed.success) {
  const problems = parsed.error.issues
    .map((issue) => ` -${issue.path.join(".") || "(root)"}: ${issue.message}`)
    .join("\n")
  //throwing stop app from starting
  throw new Error(`Invalid server environment variables:\n${problems}`);
}

//instead of using process.env directly
export const serverEnv = parsed.data;
