# Error boundaries — the lint-setup reference

<!-- residue-exempt: this reference names each language's infrastructure packages, error libraries and linter rules on purpose. -->

The lint-setup skill reads this file in step 3b. It lists, for the languages of this
plugin, what step 3b needs to know: which imports are infrastructure, which error
libraries, wrappers and loggers a house convention uses, how a client-facing edge
looks, the leak and exposure patterns, and each template rule filled in. The
templates are commented out in the recommended configs under
`<this skill dir>/../../setup/`: step 6 uncomments one only when the user agrees to
its row, with the repository's own paths.

## Go

### Infrastructure imports

A Go unit is a package directory. `boundaries` marks an import `std` when its first
path element has no dot, `local` when it is under a `module` path of a `go.mod` of
the repository, and `third-party` otherwise. Infrastructure, by kind:

- **Database drivers and ORMs:** `database/sql`, `github.com/jackc/pgx` (and
  `pgconn`, `pgxpool`), `github.com/lib/pq`, `github.com/go-sql-driver/mysql`,
  `github.com/mattn/go-sqlite3`, `modernc.org/sqlite`, `gorm.io/gorm`,
  `github.com/jmoiron/sqlx`, `entgo.io/ent`, `github.com/uptrace/bun`,
  `go.mongodb.org/mongo-driver`, `github.com/gocql/gocql`.
- **Caches and key-value stores:** `github.com/redis/go-redis`,
  `github.com/go-redis/redis`, `github.com/bradfitz/gomemcache`,
  `go.etcd.io/etcd/client`.
- **HTTP and RPC:** `net/http` (as a client or a server), `github.com/go-resty/resty`,
  `github.com/hashicorp/go-retryablehttp`, `google.golang.org/grpc` (and
  `grpc/status`, `grpc/codes`), `connectrpc.com/connect`, `github.com/gin-gonic/gin`,
  `github.com/labstack/echo`, `github.com/gofiber/fiber`, `github.com/go-chi/chi`,
  `github.com/gorilla/mux`.
- **Cloud SDKs:** `github.com/aws/aws-sdk-go-v2` and `github.com/aws/aws-sdk-go`
  (`smithy-go` for its error types), `cloud.google.com/go`,
  `google.golang.org/api`, `github.com/Azure/azure-sdk-for-go`.
- **Brokers and queues:** `github.com/segmentio/kafka-go`,
  `github.com/IBM/sarama`, `github.com/confluentinc/confluent-kafka-go`,
  `github.com/nats-io/nats.go`, `github.com/rabbitmq/amqp091-go`,
  `github.com/streadway/amqp`.

**Transport error types in a package that is not infrastructure.** The package is
safe in the core, but its error type is the failure of an I/O call. A core package
that matches one of these types inspects an infrastructure error (I2), so read its
rows in step 3b too:

- `net/url`: `*url.Error`, the error of every `net/http` client call. `url.Parse`
  and `*url.URL` are not I/O.
- `net`: `*net.OpError` and `*net.DNSError`.
- `io/fs` and `os`: `*fs.PathError`, `fs.ErrNotExist` and `fs.ErrPermission`, when
  the file system is the store of an adapter.

Not infrastructure: `context`, `errors`, `fmt`, `time`, the error libraries below,
the logger, and domain libraries (decimal, uuid, validation). `context.Canceled` and
`context.DeadlineExceeded` are the standard signals R13 lets pass through.

### The house convention

- **Error libraries (`errors`):** the standard `errors` with `fmt.Errorf("…: %w")`,
  `github.com/cockroachdb/errors`, `github.com/pkg/errors` (archived; still common),
  `github.com/samber/oops`, `github.com/go-errors/errors`, `emperror.dev/errors`.
  A repository's own `errs` or `apperr` package with a kind type counts as its error
  package.
- **Wrappers (`wrap`):** `fmt.Errorf` with `%w`; `errors.Wrap` and `errors.Wrapf`
  (`cockroachdb/errors`, `pkg/errors`); `oops.Wrap`, `oops.Wrapf` and the
  `oops.With…().Wrap…` builder; a repository helper (`errs.Wrap(err, op)`).
- **Loggers (`logger`):** `log/slog`, `go.uber.org/zap`, `github.com/rs/zerolog`,
  `github.com/sirupsen/logrus`, `log`.
- **Two styles:** `pkg/errors` beside `cockroachdb/errors`, or `logrus` beside
  `slog`, is the common pair. Count the files that import each.
- **The wrapper goes into golangci-lint:** `linters.settings.wrapcheck.extra-ignore-sigs`,
  one signature per wrapper, for example `.Wrap(`, `.Wrapf(`, `oops.`, `errs.Wrap(`.
  Never `ignore-sigs`: it replaces the defaults, and then `fmt.Errorf` fires
  everywhere. Its row in step 5 is `wrapcheck extra-ignore-sigs`.

### Client-facing edges

A package that registers handlers (`http.HandleFunc`, `mux.Handle`, `r.GET`, `e.POST`,
`app.Get`), implements a generated gRPC server interface (`Unimplemented…Server`), or
publishes to a broker for another service. A `cmd/` package whose `main` prints to its
operator is not an edge.

### Leak patterns

- **I1:** `ldd-lint.sh error-exposure` reports `http.Error(w, err.Error(), …)`,
  `status.Error(codes.X, err.Error())` and `status.Errorf(codes.X, "…%v", err)`, a
  gin, echo or fiber body built from `err.Error()`, a map or struct field named
  `error`, `message`, `detail` or `reason` set to `err.Error()`, and a write of
  `err.Error()` or `err` to the response writer. A log call is left out.
- **I2:** a core or edge package that imports a driver or SDK error type to match
  it: `errors.As(err, &pgErr)` with `*pgconn.PgError`, `errors.Is(err, sql.ErrNoRows)`,
  `errors.Is(err, redis.Nil)`, `status.Code(err)` outside the gRPC adapter, an
  `*smithy.GenericAPIError` or `*types.NoSuchKey` check above the S3 adapter, and
  `errors.As(err, &urlErr)` with `*url.Error` to read `Timeout()` above the HTTP
  client.
- **I5:** `ldd-lint.sh error-text`, and `errorlint` in the recommended config.

### The boundary rules (I2): depguard and forbidigo

Two linters hold I2, in one row of step 5:

- `depguard` bans a whole I/O package (a driver, an HTTP client or server, a cloud
  SDK) in the core packages of step 3b. Its deny list is the infrastructure imports
  found there and the ones of the list above that the repository uses.
- `forbidigo` bans only the transport error types of the list above. A depguard
  deny on `net/url` also bans `url.Parse`, so depguard cannot hold these types.

Filled in:

```yaml
linters:
  enable:
    - depguard          # R13 I2: the core imports no infrastructure
    - forbidigo         # R13 I2: the core matches no transport error type
  settings:
    depguard:
      rules:
        core-no-infrastructure:
          list-mode: lax
          files:
            - "**/internal/domain/**"
            - "**/internal/order/**"
            - "!$test"
          deny:
            - pkg: "database/sql"
              desc: "R13 I2: the adapter classifies database failures; the core sees domain errors"
            - pkg: "github.com/jackc/pgx"
              desc: "R13 I2: the adapter classifies database failures; the core sees domain errors"
    forbidigo:
      analyze-types: true
      forbid:
        - pattern: ^url\.Error$
          pkg: ^net/url$
          msg: "R13 I2: the adapter classifies transport failures; the core sees domain errors"
  exclusions:
    rules:
      # forbidigo has no files key: this rule keeps its R13 findings to the core.
      - path-except: "(^|/)internal/(domain|order)/"
        linters: [forbidigo]
        text: "R13 I2"
```

- `deny.pkg` matches a prefix, so `github.com/jackc/pgx` covers `pgconn`.
- `analyze-types: true` and `pkg` make forbidigo match the type, also under an
  import alias. `url.Parse` and `*url.URL` do not match.
- The exclusion names the text `R13 I2`, so the other `forbid` patterns of the
  project still apply in every path.
- When the project already sets forbidigo, add the patterns to its `forbid` list. If
  the project does not set `analyze-types`, add it, and check in run A that the
  project's own patterns give the same count as in run B.

Count both in step 4: add the filled rules to the copy of run A. The I2 count of the
row is the sum of the two linters.

### Vertical slices: the rule per file

In a vertical slice, one feature package holds its domain files beside its store and
handler files (`internal/worker/service.go`, `internal/worker/store.go`,
`internal/worker/handler.go`). The rule then names files, not packages: the core is
every file of the slice packages, less the adapter and edge files by their names.

- **Find the name convention.** Run `ldd-lint.sh boundaries` and keep the
  rows whose import is infrastructure. Count the base names of the files that hold
  them: `store*.go`, `repository*.go`, `*_store.go`, `handler*.go`. A name that most
  slice packages use is the convention.
- **A file that imports infrastructure and has no adapter or edge name needs a
  decision.** Read it. When it only talks to the dependency, it is an adapter: the
  user renames it to the convention, or adds its name to the exclusions. When it
  holds business rules, it stays in the core and its import is an I2 finding: the
  user moves the infrastructure code into an adapter file. Never exclude a
  domain file to hide its import.
- **`database/sql/driver` is not the driver.** A domain value type implements
  `driver.Valuer` or `sql.Scanner` to be stored, and inspects no error. Deny
  `database/sql$`: the `$` stops the prefix match, so `database/sql/driver` stays
  allowed.

Filled in, for slice packages under `internal/`:

```yaml
    depguard:
      rules:
        core-no-infrastructure:
          list-mode: lax
          files:
            - "**/internal/**/*.go"
            - "!**/store*.go"
            - "!**/handler*.go"
            - "!$test"
          deny:
            - pkg: "database/sql$"
              desc: "R13 I2: the store files classify database failures; the domain files see domain errors"
            - pkg: "github.com/jackc/pgx"
              desc: "R13 I2: the store files classify database failures; the domain files see domain errors"
  exclusions:
    rules:
      - path-except: "(^|/)internal/"
        linters: [forbidigo]
        text: "R13 I2"
      # forbidigo has no files key: a second rule keeps the adapter and edge files out
      - path: "(^|/)(store|handler)[^/]*\\.go$"
        linters: [forbidigo]
        text: "R13 I2"
```

- A `!` glob in `files` takes the files that match it out of the rule. Each adapter
  and edge name of the convention gets one `!` line.
- An adapter package with its own name (`jobsql`, `reflectiondriver`) is not a slice:
  give it its own `!**/internal/<path>/**` line, or leave its directory out of the
  positive globs. Also add its directory to the forbidigo `path` exclusion, for
  example `"(^|/)(store|handler)[^/]*\\.go$|(^|/)internal/jobsql/"`, so both linters
  check the same files.
- The record gets the names too: one `layers` item per name, such as
  `"adapter internal/**/store*.go"` and `"edge internal/**/handler*.go"`, so the
  doctor does not report the store files as drift. The `infrastructure` item is
  `"database/sql$"`, as in the deny list.

### The exposure rule (I1)

golangci-lint has no rule for it: `ldd-lint.sh error-exposure` stays the check, and
R13's review question judges what it cannot see. The row in step 5 shows its count
and examples, with the choice `recommended` meaning "the review and the script hold
it".
