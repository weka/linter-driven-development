# Error boundaries — the lint-setup reference

<!-- residue-exempt: this reference names each language's infrastructure packages, error libraries and linter rules on purpose. -->

The lint-setup skill reads this file in step 3b. It lists, for the languages of this
plugin, what step 3b needs to know: which imports are infrastructure, which error
libraries, wrappers and loggers a house convention uses, how a client-facing edge
looks, the leak and exposure patterns, and each template rule filled in. The
templates are commented out in the recommended configs under
`<this skill dir>/../../setup/`: step 6 uncomments one only when the user agrees to
its row, with the repository's own paths.

## Python

### Infrastructure imports

A Python unit is a module file. `boundaries` marks an import `local` when it is
relative, or when its first name is a package or module under an import root of the
repository (the root, `src/`, a directory with a `pyproject.toml`, `setup.py` or
`setup.cfg`); `std` when the `python3` on PATH lists it in `sys.stdlib_module_names`;
`third-party` otherwise, and `unknown` when there is no `python3` to ask.
Infrastructure, by kind:

- **Database drivers and ORMs:** `sqlite3`, `psycopg`, `psycopg2`, `asyncpg`,
  `pymysql`, `MySQLdb`, `mysql.connector`, `sqlalchemy`, `sqlmodel`, `django.db`,
  `peewee`, `tortoise`, `pymongo`, `motor`, `cassandra`.
- **Caches and key-value stores:** `redis`, `aioredis`, `pymemcache`, `etcd3`.
- **HTTP and RPC clients:** `requests`, `httpx`, `aiohttp` (as a client), `urllib3`,
  `urllib.request`, `http.client`, `grpc`.
- **HTTP servers and frameworks:** `fastapi`, `starlette`, `flask`, `django.http`,
  `aiohttp.web`, `tornado`, `falcon`, `sanic`. Their modules belong to the edge.
- **Cloud SDKs:** `boto3`, `botocore` (its `ClientError`), `aioboto3`,
  `google.cloud`, `google.api_core` (its `exceptions`), `azure`.
- **Brokers and queues:** `kafka`, `confluent_kafka`, `aiokafka`, `pika`, `aio_pika`,
  `kombu`, `celery`, `nats`.

Not infrastructure: `dataclasses`, `enum`, `typing`, `logging`, `pydantic` (a
validation library: its `ValidationError` at the edge is the notification R13
describes), `attrs`, `decimal`, `uuid`.

### The house convention

- **Error libraries (`errors`):** a module of domain exception classes (`errors.py`,
  `exceptions.py`, `domain/errors.py`) with a base class and kinds; libraries are
  rare. Read the base class and its subclasses.
- **Wrappers (`wrap`):** `raise DomainError(...) from e` is the language's wrap;
  a repository helper that builds the domain error from a foreign one is the house
  wrapper. Name it, and whether it keeps the cause (`from e`).
- **Loggers (`logger`):** `logging` (`logger = logging.getLogger(__name__)`),
  `structlog` (`structlog.get_logger()`), `loguru` (`from loguru import logger`). A
  repository wrapper such as `app.log.logger` is the house logger.
- **Two styles:** `logging` beside `structlog` or `loguru`, or two exception base
  classes. Count the modules that use each.
- **The logger goes into ruff:** TRY400 and TRY401 recognise a logger by name, so a
  logger that is not `logging` or a name ruff knows is invisible to them. Set
  `lint.logger-objects`, the import path of each logger object, for example
  `logger-objects = ["app.log.logger"]`. Its row in step 5 is
  `ruff lint.logger-objects`.

### Client-facing edges

A module with route decorators (`@app.get`, `@router.post`, `@app.route`,
`@api_view`), a Django view module (`views.py` returning `HttpResponse` or
`JsonResponse`), an exception handler (`@app.exception_handler`), a module that
renders templates for a user, or a producer that publishes to a broker for another
service. A CLI module (`argparse`, `click`, `typer`) that prints to its operator is
not an edge.

### Leak patterns

- **I1:** `ldd-lint.sh error-exposure` reads the syntax tree (it needs `python3`): a
  caught error's text (`str(e)`, `repr(e)`, an f-string or a `%` format that holds
  `e`, `e.args`, `traceback.format_exc()`) that flows into `HTTPException`,
  `JSONResponse` and the other response classes, `abort`, `jsonify`, a template
  render, or a dict a route handler returns. A logging call is never a sink.
- **I2:** a module above the adapter that catches a driver or SDK error:
  `except IntegrityError`, `except psycopg.errors.UniqueViolation`,
  `except botocore.exceptions.ClientError`, `except requests.HTTPError`,
  `except redis.exceptions.ConnectionError`, or reads `e.response["Error"]["Code"]`.
  R13's question on I2 greps for the common ones.
- **I5:** `ldd-lint.sh error-text`.

### The boundary rule (I2): an import-linter contract

Prefer import-linter (`lint-imports`) over ruff's `TID251`: TID251 bans a module for
the whole configuration, so scoping it to the core needs a nested `ruff.toml` in each
core directory, while one `forbidden` contract scopes itself. Filled in, in
`pyproject.toml` (or `.importlinter`):

```toml
[tool.importlinter]
root_packages = ["shop"]
include_external_packages = true

[[tool.importlinter.contracts]]
name = "R13 I2: the core imports no infrastructure"
type = "forbidden"
source_modules = ["shop.domain", "shop.orders.model"]
forbidden_modules = ["sqlalchemy", "psycopg", "botocore", "requests"]
allow_indirect_imports = true
```

`include_external_packages = true` is what lets a contract name a third-party
package. `allow_indirect_imports = true` keeps the contract to direct imports: I2 is
about the core inspecting a foreign error, not about every path in the import graph.
A repository with layers named by directory can add a `layers` contract (edge above
adapter above core) beside it; propose it only when the layers of step 3b are clean
packages. The plan installs `import-linter` as a dev dependency only when the user
agrees to that line. Count it in step 4 with `lint-imports --no-cache` when it is
installed (without `--no-cache` it writes a cache directory into the repository);
else count the core rows of `boundaries` whose import the contract forbids, and say
that the count comes from the import map.

### The exposure rule (I1)

ruff has no rule for it: `ldd-lint.sh error-exposure` stays the check, and R13's
review question judges what it cannot see.
