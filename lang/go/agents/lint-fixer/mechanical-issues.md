mechanical issues you fix —
formatting, import ordering, unused vars/params, unchecked errors (`errcheck`),
error wrapping (`wrapcheck`: the style the package already uses, `fmt.Errorf("context: %w", err)`
when it uses none), `errorlint` on the package's own errors (`%w`, `errors.Is`,
`errors.As`), closing rows and bodies (`rowserrcheck`, `sqlclosecheck`, `bodyclose`), constant extraction
(`goconst` — mechanical ONLY when the repeated value is not an enum-shaped domain
concept; enum-shaped hits like `== "READY"` status strings escalate, see the table),
renames (`varnamelen`, `misspell`), simple style fixes (revive
`early-return`).
