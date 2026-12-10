> **In Go:** wrap with `fmt.Errorf("parse port %q: %w", name, err)`, or with the
> house wrapper the repository already uses; a sentinel `var ErrX = errors.New(...)`
> is exported only when a caller decides on it. Above an adapter, match only the
> domain's errors with `errors.Is` and `errors.As`.

**Review:** Is any error both logged and returned, or wrapped in a second style?
