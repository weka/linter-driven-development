- **The mechanics in Python.** Domain errors are subclasses only, each with a
  `public_message: ClassVar[str]`; an optional `kind: ClassVar` serves an exhaustive
  mapping, never a constructor argument. An adapter raises with `from err`, which
  keeps the traceback without exposing the driver to a caller's `except`. The edge
  registers one exception handler per class, with the base class mapped to a logged
  500; an `ExceptionGroup` falls to the 500; either the handler or the server logs,
  never both. FastAPI's 422 echoes the input, so a request with secret fields gets
  its own validation handler. ruff's `TRY400` and `TRY401` know a logger by name:
  the repository's logger object goes into `lint.logger-objects`.
