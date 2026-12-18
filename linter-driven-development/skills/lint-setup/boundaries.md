# Error boundaries — the lint-setup reference

<!-- residue-exempt: this reference names each language's infrastructure packages, error libraries and linter rules on purpose. -->

The lint-setup skill reads this file in step 3b. It lists, for the languages of this
plugin, what step 3b needs to know: which imports are infrastructure, which error
libraries, wrappers and loggers a house convention uses, how a client-facing edge
looks, the leak and exposure patterns, and each template rule filled in. The
templates are commented out in the recommended configs under
`<this skill dir>/../../setup/`: step 6 uncomments one only when the user agrees to
its row, with the repository's own paths.

## Any language

This plugin carries the recommended configs of golangci-lint, ruff and ESLint, so it
can propose their template rules for Go, Python and TypeScript when no plugin
written for that language is installed (a plugin that is installed runs its own
setup, step 2). For every other language, step 3b works from detection: read the
imports and judge them, and fill no template.

### Infrastructure imports

`boundaries` reads the imports of Go, Python, JavaScript and TypeScript files; exit 2
names each other language, and you read that language's imports yourself (`use`,
`import`, `#include`, `require`). Classify an import as infrastructure by what the
package does, not by its name:

- it opens a connection to something outside the process: a database, a cache, a
  broker, a remote service (a driver, an ORM, an HTTP or RPC client, a cloud SDK);
- or it serves requests from outside the process (an HTTP or RPC server, a web
  framework): its modules are edges.

For example: a Rust crate `sqlx`, `reqwest` or `aws-sdk-s3`; a Java package
`java.sql`, `org.springframework.web` or `software.amazon.awssdk`; a C# namespace
`System.Data.SqlClient` or `System.Net.Http`; a Ruby gem `pg`, `faraday` or
`aws-sdk`. In Go, Python and TypeScript, the same kinds: `database/sql` and
`github.com/jackc/pgx`; `sqlalchemy`, `requests` and `botocore`; `axios` and
`@prisma/client`. When you cannot tell from the package's own description, say so
in the table and ask.

### The house convention

Find the error type the code returns or raises across a layer (a base error class, an
error enum, a result type), the call that adds context to a foreign error (a wrap, a
`from e`, a `cause:`), and the logger the edges use. Two of one part (two error
bases, two loggers) is the case where the user picks one. The wrapper goes where the
language's linter learns it: golangci-lint `wrapcheck.extra-ignore-sigs` (never
`ignore-sigs`), ruff `lint.logger-objects` for the Python logger; a language with
no such setting has no row for it.

### Client-facing edges

A unit that answers a request from outside the process (a route, a handler, a
controller), renders text a user reads, or publishes a message another service
reads. A command-line tool that prints to its own operator, and a worker with no
client, have none.

### Leak patterns

- **I1:** `ldd-lint.sh error-exposure` checks Go, Python, JavaScript and TypeScript;
  exit 2 names each other language. There, read each edge for a response, a status
  or a rendered text built from an error's default text (its message, its string
  form, its serialized form), and leave out the log lines.
- **I2:** a check on a driver's or SDK's error type in a unit that is not an adapter,
  also when the type lives in a package that is not I/O itself (Go's `*url.Error`,
  the error of every HTTP client call) or in the repository's own API client.
- **I5:** `ldd-lint.sh error-text` checks Go and Python; ESLint's selectors hold
  TypeScript.

### The template rules

For Go, Python and TypeScript, the boundary rules are:

- Go: golangci-lint `depguard` scoped to the core packages for whole I/O packages,
  and `forbidigo` with `analyze-types` for the transport error types (`url.Error`);
- Python: an import-linter `forbidden` contract scoped to the core modules for the
  top-level packages, and ruff `TID251` in a nested `ruff.toml` per core directory
  for the standard-library modules (`urllib.request`, `urllib.error`,
  `http.client`), which import-linter cannot name;
- TypeScript: for every file but the API client directory,
  `@typescript-eslint/no-restricted-imports` for the HTTP client library, with
  `no-restricted-syntax` selectors for the validator's error types, for an
  `instanceof` test of a house client's error class, and for an error's text in a
  view or a response.

In a vertical slice, one feature package holds its domain, adapter and edge files.
The rule then names files: the slice packages, less the adapter and edge files by
their names (`store*.go`, `store*.py`, `api.ts`). Go: depguard `files` with a `!`
glob per name, and an exclusion `path:` rule for forbidigo. Python: import-linter
`ignore_imports` per adapter module, and ruff `extend-per-file-ignores` for TID251.
TypeScript: ESLint `ignores` in the entry. A file that imports infrastructure and has
no adapter or edge name is a finding.

The
commented templates in the recommended configs under
`<this skill dir>/../../setup/` show each with placeholders: fill them with the
paths of step 3b. For another language, propose the import-ban rule of its own
linter only when the research reference (`research.md`) finds one, with the URL it
fetched; else R13's review holds I2.
