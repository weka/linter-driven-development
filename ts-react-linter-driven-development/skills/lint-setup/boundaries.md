# Error boundaries — the lint-setup reference

<!-- residue-exempt: this reference names each language's infrastructure packages, error libraries and linter rules on purpose. -->

The lint-setup skill reads this file in step 3b. It lists, for the languages of this
plugin, what step 3b needs to know: which imports are infrastructure, which error
libraries, wrappers and loggers a house convention uses, how a client-facing edge
looks, the leak and exposure patterns, and each template rule filled in. The
templates are commented out in the recommended configs under
`<this skill dir>/../../setup/`: step 6 uncomments one only when the user agrees to
its row, with the repository's own paths.

## TypeScript and React

### Infrastructure imports

A TypeScript unit is a file. `boundaries` marks a specifier `local` when it starts
with `.` or `/`, with `@/`, `~/` or `#`, or with a path alias of the root
`tsconfig.json`, `tsconfig.base.json` or `jsconfig.json`; `std` when it is a Node
built-in (`node:fs`, `path`); `third-party` otherwise. Infrastructure, by kind:

- **HTTP and RPC clients:** `axios`, `ky`, `ofetch`, `got`, `superagent`,
  `@connectrpc/connect`, `@grpc/grpc-js`, `graphql-request`, `@apollo/client`,
  `urql`, the generated client of an OpenAPI or tRPC schema (`@trpc/client`,
  `openapi-fetch`). `fetch` is a global: find it by its calls.
- **Data and query layers:** `@tanstack/react-query` and `swr` carry the client's
  error to the view; they are not infrastructure, but their `error` is where a raw
  message reaches the screen.
- **Validation at the boundary:** `zod`, `valibot`, `yup`, `io-ts`. Parsing is fine
  anywhere; their error types (`ZodError`, `ValiError`) belong to the API client
  that parses a response.
- **Server side (a back end in this repository):** `express`, `fastify`, `koa`,
  `next/server`, `@nestjs/common`, `pg`, `mysql2`, `mongodb`, `mongoose`, `prisma`
  (`@prisma/client`), `drizzle-orm`, `typeorm`, `ioredis`, `redis`, `@aws-sdk/*`,
  `@google-cloud/*`, `@azure/*`, `kafkajs`, `amqplib`.
- **Browser storage and SDKs:** `firebase`, `@supabase/supabase-js`, `idb`.

### The house convention

- **Error shape (`errors`):** a class hierarchy (`class ApiError extends Error` with
  a `kind`), a discriminated union result (`{ ok: false, error }`), or a library:
  `neverthrow`, `ts-results`, `effect`. Read the type the API client returns.
- **Wrappers (`wrap`):** `new DomainError(msg, { cause: err })` is the language's
  wrap; `preserve-caught-error` in the recommended config holds it. A repository
  helper (`toApiError(err)`) is the house wrapper.
- **Loggers (`logger`):** `pino`, `winston`, `loglevel`, `consola`, an error reporter
  (`@sentry/react`, `@datadog/browser-logs`), or a repository `logger` module.
- **Two styles:** two error shapes for the same role (the API client throws a class
  in one module and returns a result union in another) or two loggers. Count the
  files that use each. A result union in pure code beside thrown errors in
  `queryFn` and `mutationFn` is one convention, as R13 says: record it as one
  `errors` item, not as two styles.

### Client-facing edges

In a React application the user is the client, so the edges are the views that
render an error (`{error.message}` in JSX, a toast, an error boundary's fallback) and
the API client directory, where a failure arrives. In a back end: the route handlers
(`app.get`, `router.post`, `fastify.route`, a Next.js `route.ts`, a NestJS
controller) and the producers that publish for another service. A build script or a
CLI that prints to its operator is not an edge.

### Leak patterns

- **I1:** `ldd-lint.sh error-exposure` reports an error's `message` or `stack` in a
  JSX expression, in `res.send`, `res.json`, `res.status(…).json`, `reply.send`,
  `Response.json`, `NextResponse.json` or `new Response`, and in a Koa `ctx.body`. It
  also reports an error's `message` as the value of a conditional or a fallback
  (`err instanceof Error ? err.message : '…'`), which a view keeps in state and then
  shows. A `console` or logger call and a `throw` are left out. The `JSON.stringify(err)` selector of the
  recommended config already holds one more form.
- **I2:** a component or hook that imports the client library to inspect its error:
  `isAxiosError(err)`, `axios.isAxiosError`, `err instanceof AxiosError`,
  `err.response?.status` read in a view, `err instanceof ZodError` outside the API
  client, and `err instanceof ApiError` when the house API client's error class
  carries the raw transport facts (a status, a response body). A check of the domain
  error that the client makes (`isAppError`, which reads a `kind`) is not I2.
- **I5:** the `no-restricted-syntax` selectors of the recommended config.

### The template entry (I2 and I1)

One entry after the recommended ones in `eslint.config.js`, for every file but the
API client directory: `ignores` keeps both rules out of it, so the client is the one
place that reads a transport or a parser error. Not `import/no-restricted-paths`:
that rule zones the repository's own paths, and stays for feature layering. Filled
in, for an API client under `src/api/`:

```js
  {
    files: ['src/**/*.{ts,tsx}'],
    ignores: ['src/api/**'],
    rules: {
      // R13 I2: only the API client talks HTTP
      '@typescript-eslint/no-restricted-imports': ['error', {
        paths: [{ name: 'axios', message: 'Only src/api/ talks HTTP; it returns a domain error with a kind (R13).' }],
      }],
      'no-restricted-syntax': ['error',
        // first, each selector of the recommended entry (this entry replaces its list)
        // R13 I2: only the API client reads a parse failure
        { selector: "Identifier[name=/^Zod(Error|Issue)$/]",
          message: 'Only src/api/ reads a parse failure; it returns a domain error (R13).' },
        // R13 I1: an error's own text never reaches the user or a client
        { selector: ":matches(JSXExpressionContainer, JSXExpressionContainer > ChainExpression) > MemberExpression[property.name=/^(message|stack)$/][object.name=/^(e|err|error|ex|exc|exception|reason)$/]",
          message: 'Show a message written for the user, never an error\'s own text (R13).' },
        { selector: ":matches(CallExpression[callee.object.name=/^(res|reply|response|Response|NextResponse)$/], CallExpression[callee.object.callee.object.name=/^(res|reply|response)$/])[callee.property.name=/^(send|json|end|write)$/] MemberExpression[property.name=/^(message|stack)$/][object.name=/^(e|err|error|ex|exc|exception|reason)$/]",
          message: 'Answer with a public message and a correlation ID, never an error\'s own text (R13).' },
      ],
    },
  },
```

- The whole `axios` import is restricted, so `isAxiosError` and `AxiosError` are too;
  `allowTypeImports: true` lets a type-only import through when the team wants one.
  Put the repository's own client library in its place when it has one (a generated
  SDK, `ky`).
- **A house API client** (a module of the repository that calls `fetch` and throws
  its own error class, such as `ApiError`) is not restricted as an import: every
  hook and page imports it to make calls. A ban on the error class as an import
  also fires where code only builds the error (`throw new ApiError(...)`), which is
  not I2. Restrict the type test instead, with one more selector in the same entry:
  `{ selector: "BinaryExpression[operator='instanceof'][right.name='ApiError']",
  message: 'Only src/api/ reads a transport failure; it returns a domain error (R13).' }`.
  Add a selector of the same shape for each type guard the client exports for a
  raw transport error (`CallExpression[callee.name='isApiError']`). The test: a raw
  transport error carries the facts of the transport (a status, a response body); a
  domain error carries a `kind` of the app's own union. A guard for a domain error
  that the client makes (`isAppError`) stays allowed: views narrow on it, as R13's
  example does. When the house class is itself the domain error with a `kind`,
  restrict neither its type test nor its guard. The I2 count of the row is the count
  of these selectors.
- zod's error types are a selector, not `importNames: ['ZodError']`: an
  `importNames` entry also reports every `import * as z from 'zod'`, the common way to
  write schemas, which is not a finding.
- The second exposure selector also covers `Response.json` and `NextResponse.json`.
- A toast is the same leak: `toast.error(err.message)` shows an error's text to the
  user. It is the common form in a React application, and often the text is a public
  message the server wrote for this user. Propose its selector as its own row, with
  its count, only when step 3b finds the API client's errors are not public messages:
  `CallExpression[callee.object.name='toast'] MemberExpression[property.name=/^(message|stack)$/][object.name=/^(e|err|error|ex|exc|exception|reason)$/]`.
- A repository that sets its own `no-restricted-syntax` copies these selectors into
  its list, beside its own and the I5 selectors.

Count the entry in step 4 by adding it to the copy of run A.

### Vertical slices: the rule per file

In a feature-folder layout, one feature directory holds its components and hooks
beside its API module (`src/features/devices/DeviceList.tsx`,
`src/features/devices/api.ts`). A TypeScript unit is already a file, so the rows of
`boundaries` show which files import the client library. Count the base names of the
files that import it (`api.ts`, `*.api.ts`, `queries.ts`): a name that most feature
directories use is the convention. A file that imports the client library and has
no adapter name needs a decision. When it only talks to the API, it is an adapter:
the user renames it, or adds its name. When it holds business rules, it stays in the
core and its import is an I2 finding: the user moves the client code into an adapter
file. Never exclude a domain file to hide its import.

The entry then covers the feature files and ignores the adapter files by name:

```js
  {
    files: ['src/**/*.{ts,tsx}'],
    ignores: ['src/api/**', 'src/features/*/api.ts', 'src/features/*/*.api.ts'],
    rules: { /* the same rules as the entry above */ },
  },
```

- `ignores` in an entry with `files` takes the matched files out of that entry only;
  the recommended entries still apply to them.
- The record gets the names too: one `layers` item per name, such as
  `"adapter src/features/*/api.ts"`, so the doctor does not report the API files as
  drift.
