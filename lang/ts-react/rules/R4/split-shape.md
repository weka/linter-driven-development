In TypeScript, the long module `build.ts` becomes the folder `build/` with `errors.ts`
and `query.ts`. The old file moves to `build/index.ts`, so callers still import `./build`.
In the same commit, change the relative imports of the moved file (`./tickets` becomes
`../tickets`), and run the type check and the tests. A long component file becomes the folder of the component, with its
parts, its hooks and its types in their own files. When the user does not agree to the
folder now, or cannot answer, make a module beside the long one, such as
`buildErrors.ts`. A later split moves this module as it is.
