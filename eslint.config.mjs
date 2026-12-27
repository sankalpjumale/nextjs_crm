// import { defineConfig, globalIgnores } from "eslint/config";
// import nextVitals from "eslint-config-next/core-web-vitals";
// import nextTs from "eslint-config-next/typescript";

// const eslintConfig = defineConfig([
//   ...nextVitals,
//   ...nextTs,

//   // Safety rule: the admin client bypasses Row Level Security
//   // Only system code (webhooks, admin/ folders) may import it because it can see all cutomer's data
//   {
//     files: ["**/*.{ts,tsx}"],
//     ignores: [
//       "server/supabase/**",
//       "**/admin/**",
//       "app/api/webhooks/**",
//     ],
//     rules: {
//       "no-restricted-imports": [
//         "error",
//         {
//           patterns: [
//             {
//               group: ["@/server/supabase/admin-client", "**/admin-client"],
//               message:
//                 "The admin client bypasses RLS. Only webhook/system code in an admin/ folder may use it.",
//             },
//           ],

//           paths: [
//             {
//               name: "@supabase/supabase-js",
//               importNames: ["createClient"],
//               message: "Create Supabase clients only in src/server/supabase/."
//             }
//           ]
//         },
//       ],
//     },
//   },


//   // Override default ignores of eslint-config-next.
//   globalIgnores([
//     // Default ignores of eslint-config-next:
//     ".next/**",
//     "out/**",
//     "build/**",
//     "next-env.d.ts",
//   ]),
// ]);

// export default eslintConfig;






import { defineConfig, globalIgnores } from "eslint/config";
import nextVitals from "eslint-config-next/core-web-vitals";
import nextTs from "eslint-config-next/typescript";

// Shared bans (defined once so the two blocks below cannot drift apart)
const adminClientPattern = {
  group: ["@/server/supabase/admin-client", "**/admin-client"],
  message:
    "The admin client bypasses RLS. Only webhook/system code in an admin/ folder may use it.",
};

const rawClientBan = {
  name: "@supabase/supabase-js",
  importNames: ["createClient"],
  message:
    "Create Supabase clients only in src/server/supabase/. Services receive a TenantClient.",
};

const serviceBans = [
  {
    name: "@/server/supabase/current-user-client",
    message:
      "Services receive a TenantClient parameter; they never create clients.",
  },
  {
    name: "@/server/tenant/tenant-db",
    message:
      "Call getTenantDb() in the page/action, then pass db into the service.",
  },
];

const eslintConfig = defineConfig([
  ...nextVitals,
  ...nextTs,

  // Safety rule 1: the admin client bypasses RLS, and raw clients are created
  // only in src/server/supabase/.
  {
    files: ["src/**/*.{ts,tsx}"],
    ignores: [
      "src/server/supabase/**",
      "src/**/admin/**",
      "src/app/api/webhooks/**",
    ],
    rules: {
      "no-restricted-imports": [
        "error",
        {
          patterns: [adminClientPattern],
          paths: [rawClientBan],
        },
      ],
    },
  },

  // Safety rule 2: services never create clients or call getTenantDb().
  // Repeats rule 1's bans because this entry REPLACES it for these files.
  {
    files: ["src/features/**/*.service.ts"],
    ignores: ["src/features/**/admin/**"],
    rules: {
      "no-restricted-imports": [
        "error",
        {
          patterns: [adminClientPattern],
          paths: [rawClientBan, ...serviceBans],
        },
      ],
    },
  },

  // Override default ignores of eslint-config-next.
  globalIgnores([".next/**", "out/**", "build/**", "next-env.d.ts"]),
]);

export default eslintConfig;