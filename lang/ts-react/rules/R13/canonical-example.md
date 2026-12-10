### Before — the component renders the transport's message

```tsx
export function DeviceList() {
  const { data, error } = useQuery({ queryKey: ['devices'], queryFn: fetchDevices })
  if (error) {
    console.error(error) // logged here, and again by the query cache
    return <p role="alert">{(error as AxiosError).message}</p> // the server's text reaches the user
  }
  return <Table rows={data ?? []} />
}

async function fetchDevices(): Promise<Device[]> {
  const res = await http.get('/devices') // throws the raw AxiosError
  return res.data as Device[]
}
```

Three defects: the component asserts the transport's error type, so the view knows
the HTTP client (I2); the failure is logged twice (I4); and the user reads a message
the server wrote for no one in particular, while `AxiosError#toJSON` carries the
request headers (I1).

### After — the API client throws AppError; the view shows text from the kind table

```tsx
const ERROR_KINDS = ['invalid', 'not_found', 'unavailable', 'internal'] as const
type ErrorKind = (typeof ERROR_KINDS)[number]

export class AppError extends Error {
  constructor(readonly kind: ErrorKind, message: string, options: { cause: unknown }) {
    super(message, options) // cause is required: tsc enforces it
  }
}
// checks the shape, not the constructor: an AppError from a second bundle passes
export const isAppError = (e: unknown): e is AppError =>
  e instanceof Error && 'kind' in e && ERROR_KINDS.some((kind) => kind === e.kind)

async function fetchDevices(): Promise<Device[]> { // the adapter
  try {
    return DevicesSchema.parse((await http.get('/devices')).data)
  } catch (cause) {
    throw new AppError(kindOf(cause), 'GET /devices failed', { cause })
  }
}

export function DeviceList() {
  const { data, error } = useQuery({ queryKey: ['devices'], queryFn: fetchDevices })
  if (error) return <p role="alert">{messageFor(isAppError(error) ? error.kind : 'internal')}</p>
  return <Table rows={data ?? []} />
}

// one place logs: the query cache
new QueryClient({ queryCache: new QueryCache({ onError: (error) => report(error) }) })
```

`messageFor` is one exhaustive `switch (kind)`, closed by
`@typescript-eslint/switch-exhaustiveness-check`. `AppError` has no `toJSON`, and the
raw `AxiosError` never leaves the client module.
