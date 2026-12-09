### Before — the route catches everything and sends its text

```python
@router.get("/users/{user_id}")
def get_user(user_id: UUID, repo: UserRepo = Depends()) -> UserOut:
    try:
        return UserOut.from_domain(repo.get(user_id))
    except Exception as e:  # BLE001: the bug is swallowed with the failure
        logger.error("get user failed: %s", e)  # logged here, and again by the server
        raise HTTPException(500, detail=str(e))  # the driver's text reaches the client
```

```python
class UserService:
    def rename(self, user_id: UUID, name: str) -> None:
        try:
            self.repo.rename(user_id, name)
        except psycopg.Error as e:  # the service imports the driver
            if "duplicate key" in str(e):  # and branches on its text
                raise NameTaken(name)
            raise
```

Four defects: a broad catch at the route (H2), a log line beside a re-raise (I4), the
driver's message in the response (I1), and a service that imports the driver and
reads its text (I2, I5).

### After — the adapter raises domain subclasses; one handler per class at the app

```python
class UserError(Exception):
    public_message: ClassVar[str] = "The request failed"
    status: ClassVar[int] = 500

class UserNotFound(UserError):
    public_message: ClassVar[str] = "User not found"
    status: ClassVar[int] = 404

class NameTaken(UserError):
    public_message: ClassVar[str] = "That name is taken"
    status: ClassVar[int] = 409

class UserStoreUnavailable(UserError):
    public_message: ClassVar[str] = "Service unavailable, retry later"
    status: ClassVar[int] = 503

class PgUserRepo:  # the adapter
    def rename(self, user_id: UUID, name: str) -> None:
        try:
            self.conn.execute(RENAME, (name, user_id))
        except UniqueViolation as err:  # the driver's error code, not its text
            raise NameTaken(name) from err  # the cause chain keeps the traceback
        except OperationalError as err:  # the database is down or timed out
            raise UserStoreUnavailable("rename user") from err
        # any other driver error (a bad query, a broken foreign key) is a bug: no catch

@router.get("/users/{user_id}")
def get_user(user_id: UUID, repo: UserRepo = Depends()) -> UserOut:
    return UserOut.from_domain(repo.get(user_id))  # no try: the app's handlers decide

@app.exception_handler(UserError)
async def user_error(request: Request, exc: UserError) -> JSONResponse:
    ref = request.state.request_id
    logger.exception("request failed", extra={"ref": ref})  # the one log line
    return JSONResponse({"detail": exc.public_message, "ref": ref}, status_code=exc.status)
```

`str(exc)` goes to the log only; the client reads `public_message`, and a subclass
inherits its parent's `status` when it sets none. The adapter turns each expected
driver failure into a `UserError`. A driver error that correct code cannot cause,
such as a broken foreign key, is a bug: it passes the adapter and crashes. Starlette
resolves a handler by the class hierarchy, so `UserError` is the fallback for every
subclass without its own handler, and a bug falls to the app's 500 handler.
