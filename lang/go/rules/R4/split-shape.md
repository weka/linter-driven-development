In Go, a long file in a package of its own subject splits into more files of that
package: `build/build.go` gives `build/errors.go` and `build/query.go`. In a package of
a wider subject, the long file becomes a nested package. When the user does not agree to
the package now, or cannot answer, make a new file beside the long one, such as
`build_errors.go`. A later split moves this file as it is.
