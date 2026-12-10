> **In TypeScript:** `throw` an `Error` subclass with its cause attached,
> `throw new AppError('unavailable', 'device: malformed response', { cause })`,
> never a string. A `catch (error: unknown)` narrows with an `isAppError` guard; the
> one place a broad catch belongs is the boundary that renders the failure, an error
> boundary or the query layer's `onError`. A promise is awaited or returned, never
> dropped (`promise/catch-or-return`, `@typescript-eslint/no-floating-promises`);
> `console.error` and a rethrow in the same `catch` is handling it twice. A `catch`
> that returns `null` or `undefined` is an R2 finding, repaired by Separate Failure
> from Absence.

**Review:** Does any `catch` swallow the error, both `console.error` and rethrow, or throw without its `cause`?
