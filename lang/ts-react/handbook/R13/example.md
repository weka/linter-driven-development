```tsx
// ❌ the component renders the transport's message
<p>{(error as AxiosError).message}</p>

// ✅ the API client throws AppError; the component shows text from the kind table
throw new AppError('unavailable', 'GET /devices failed', { cause })
<p>{isAppError(error) ? messageFor(error.kind) : messageFor('internal')}</p>
```

> **In TypeScript:** the API client parses each response with a schema and throws one
> `AppError` with a `kind` union; `cause` is a required constructor argument, and the
> raw `AxiosError` never leaves the client, because its `toJSON()` carries the request
> headers. Errors reach one place: the query cache's `onError` or an error boundary.
