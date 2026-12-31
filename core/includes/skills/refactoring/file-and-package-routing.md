**A file over the file-length limit** — the repository linter reports it where the linter has a file-length rule; elsewhere a file over {{.FileMaxLines}} code lines is one, and `bash <this skill dir>/../../scripts/ldd-lint.sh file-length --root .` lists them, or names the linter rule that holds the limit:

| File pattern | Action |
|---|---|
| Multiple juicy types | Route to @code-designing — one API type per file; each juicy helper to rung 2 of R4 (juiciness per R1) |
| Single god type (>15 methods) | `reference.md` → god-object decomposition, then @code-designing for the composition |
| Several concerns under one honest name | Split the Container: the file name becomes a package, and each concern a file in it (R4, The size check) |
| Long functions, few types | Storify → extract functions (R3) |

<package_decomposition>
**Package-size zones** — source files per directory:

```
bash <this skill dir>/../../scripts/ldd-lint.sh package-size --root .
```

The gap linter counts the non-test, non-generated source files of each directory;
a `.ldd-lint.yaml` at the repository root sets other sizes, and the first line of
its output says which sizes applied.

Below {{.PackageWarnFiles}} files green — fine. {{.PackageWarnFiles}} or more yellow — design review
*before the next file lands*. {{.PackageMaxFiles}} or more red — **must decompose**. Either
zone: run the 3-step design review under "Package decomposition", printed with this
range (it is a *design* review — missing domain types are the
disease, file count the symptom). Invoke @code-designing to validate extracted types.
</package_decomposition>