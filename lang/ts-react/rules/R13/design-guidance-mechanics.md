- **The mechanics in TypeScript + React.** The API client parses each response with a
  schema and throws one `AppError` with a `kind` union; `cause` is a required
  constructor argument, and no `toJSON()` is defined. Views narrow with an
  `isAppError` guard that checks the shape and the kind, not the constructor:
  `instanceof AppError` fails across bundles. Views show text from
  the app's kind-to-message table; server `detail` is shown only where the schema
  marks it public. Errors reach one logging place: the `QueryCache` or
  `MutationCache` `onError`, `throwOnError` to an error boundary, React 19's
  `onCaughtError` and `onUncaughtError`, and an `unhandledrejection` listener as the
  last resort. Expected outcomes in pure code may be a discriminated-union result;
  `queryFn` and `mutationFn` still throw.
