```python
# ❌ the service catches the driver's error, and the route sends its text
except UniqueViolation as e:
    raise HTTPException(500, detail=str(e))

# ✅ the adapter raises a domain subclass; one app-level handler answers by class
except UniqueViolation as err:
    raise UserExists(email) from err      # public_message: ClassVar[str] = "User already exists"
```

> **In Python:** domain errors are subclasses, each with a class-level
> `public_message`; `str(e)` is for the log only. One exception handler per class is
> registered on the app, with the base class mapped to a logged 500; FastAPI's 422
> echoes the input, so a request with secret fields gets its own validation handler.
