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
  `grpc`, and in the standard library `urllib.request`, `urllib.error` (the errors of
  `urllib.request`) and `http.client`. `urllib.parse` is not I/O. Ban these three
  standard-library modules with ruff `TID251`. Never put them in an import-linter
  contract: import-linter rejects them.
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
  render, a call with a status keyword or a named status argument (a house helper
  such as `write_json(HTTPStatus.SERVICE_UNAVAILABLE, {"error": str(e)})`), or a dict
  a route handler returns. A logging call is never a sink.
- **I2:** a module above the adapter that catches a driver or SDK error:
  `except IntegrityError`, `except psycopg.errors.UniqueViolation`,
  `except botocore.exceptions.ClientError`, `except requests.HTTPError`,
  `except redis.exceptions.ConnectionError`, or reads `e.response["Error"]["Code"]`.
  R13's question on I2 greps for the common ones.
- **I5:** `ldd-lint.sh error-text`.

### The boundary rules (I2): import-linter and ruff TID251

Two tools hold I2, in one row of step 5. Each infrastructure module goes to one of
them:

- An import-linter `forbidden` contract bans the top-level packages: `sqlalchemy`,
  `psycopg`, `botocore`, `requests`. One contract scopes itself to the core modules.
- ruff `TID251` (`banned-api`) bans the standard-library modules: `urllib.request`,
  `urllib.error`, `http.client`. import-linter cannot name them: it accepts only the
  top-level name of a package outside the project ("subpackages of external packages
  are not valid"), and a ban on `urllib` also bans `urllib.parse`.

Each name in `forbidden_modules` is a top-level name with no dot. A dotted name
outside the project stops `lint-imports` with an error, and the contract then
checks nothing.

The contract, filled in, in `pyproject.toml` (or `.importlinter`):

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

- `include_external_packages = true` lets the contract name a third-party package.
- `allow_indirect_imports = true` keeps the contract to direct imports. I2 is about
  the core that inspects a foreign error, not about every path in the import graph.
- A repository with layers named by directory can add a `layers` contract (edge
  above adapter above core) beside it. Propose it only when the layers of step 3b are
  clean packages.
- The plan installs `import-linter` as a dev dependency only when the user agrees to
  that line.

TID251 bans a module for a whole configuration, so it goes in a nested `ruff.toml` in
each core directory. A nested file replaces the root configuration for its directory,
so it must extend the root. Filled in, as `shop/domain/ruff.toml`:

```toml
extend = "../../pyproject.toml"

[lint]
extend-select = ["TID251"]

[lint.flake8-tidy-imports.banned-api]
"urllib.error".msg = "R13 I2: the adapter classifies transport failures; the core sees domain errors"
"urllib.request".msg = "R13 I2: the core does no I/O"
"http.client".msg = "R13 I2: the core does no I/O"
```

TID251 flags `import urllib.error`, `from urllib import error`, and each use such as
`isinstance(e, urllib.error.URLError)`. It does not flag `urllib.parse`.

Count both in step 4, with no file in the repository:

- the contract: `lint-imports --no-cache` with a temporary configuration, when
  import-linter is installed (without `--no-cache` it writes a cache directory into
  the repository). Else count the core rows of `boundaries` whose import the contract
  forbids, and say that the count comes from the import map.
- TID251: `ruff check <core dirs> --no-cache --select TID251 --config
  'lint.flake8-tidy-imports.banned-api."urllib.error".msg = "R13 I2"'`, one
  `--config` per module. `--no-cache` also keeps a cached result of an earlier run
  out of the count.

### Vertical slices: the rule per module

In a vertical slice, one feature package holds its domain modules beside its store
and view modules (`shop/orders/service.py`, `shop/orders/store.py`,
`shop/orders/views.py`). A Python unit is already a file, so the rows of
`boundaries` show which modules import the driver. Count the base names of the
modules that import infrastructure (`store*.py`, `repository.py`, `views.py`): a
name that most slice packages use is the convention. A module that imports
infrastructure and has no adapter or edge name needs a decision. When it only talks
to the dependency, it is an adapter: the user renames it, or adds its name. When it
holds business rules, it stays in the core and its import is an I2 finding: the user
moves the infrastructure code into an adapter module. Never exclude a domain module
to hide its import.

The contract names the slice packages and ignores the adapter and edge modules. `*` in
`ignore_imports` matches one module name, so each adapter name gets one line:

```toml
[[tool.importlinter.contracts]]
name = "R13 I2: the core imports no infrastructure"
type = "forbidden"
source_modules = ["shop.orders", "shop.billing"]
forbidden_modules = ["sqlalchemy", "psycopg"]
allow_indirect_imports = true
unmatched_ignore_imports_alerting = "none"
ignore_imports = [
    "shop.*.store -> sqlalchemy",
    "shop.*.store_read -> sqlalchemy",
    "shop.*.store -> psycopg",
    "shop.*.views -> sqlalchemy",
    "shop.*.views -> psycopg",
]
```

`unmatched_ignore_imports_alerting = "none"` keeps a line that matches no import
from stopping `lint-imports` with an error: a slice whose store does not import
psycopg needs no line of its own.

For TID251, one `ruff.toml` in the parent directory of the slices takes the adapter
and edge modules out with `per-file-ignores`, as `shop/ruff.toml`:

```toml
extend = "../pyproject.toml"

[lint]
extend-select = ["TID251"]

[lint.flake8-tidy-imports.banned-api]
"urllib.error".msg = "R13 I2: the adapter classifies transport failures; the core sees domain errors"

[lint.extend-per-file-ignores]
"**/store*.py" = ["TID251"]
"**/views.py" = ["TID251"]
```

- A ban on a package (`"sqlalchemy"`) in TID251 also flags its submodules
  (`from sqlalchemy.orm import Session`). Use it for a third-party package when
  import-linter is not installed.
- `extend-per-file-ignores` adds to the root configuration's per-file ignores. A
  nested `per-file-ignores` replaces them, and the root's ignores for test files
  then stop in that directory.
- The ignore turns off every TID251 ban in the adapter modules, also a ban of the
  project's own. Say so in the row when the project bans other modules.
- The record gets the names too: one `layers` item per name, such as
  `"adapter shop/**/store*.py"`, so the doctor does not report the store modules as
  drift.

### The exposure rule (I1)

ruff has no rule for it: `ldd-lint.sh error-exposure` stays the check, and R13's
review question judges what it cannot see.
