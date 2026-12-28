// Map of field path -> messages. Nested paths use dots ("address.city"). "_form" = not tied to a field
export type FieldErrors = Record<string, string[]>;

type IssueLike = { path: ReadonlyArray<PropertyKey>; message: string };

//we read `issues` (Zod's stable surface) rather than helper functions that zod has deprecated. Dot paths match what React Hook Form uses in V11
export function issuesToFieldErrors(issues: ReadonlyArray<IssueLike>): FieldErrors {
  const out: FieldErrors = {}
  for (const issue of issues) {
      const key = issue.path.length > 0 ? issue.path.map(String).join(".") : "_form";
      (out[key] ??= []).push(issue.message)
  }
  return out;
}