Build each search over the language's source files (`{{.SrcGlob}}`). "Edge" means
where a request enters and a response leaves; "adapter" means the code that talks to
one external dependency.

{{invariantQuestions}}

7. **Inverse — is a NEW translation or error kind ceremony?**
   Detect: judgment
   Detection: for each new error kind, error type or adapter translation in the
   diff, search for a caller or an edge mapping that decides on it.
   Violation: a kind nobody maps, a type nobody matches, or a translation of a
   failure no caller inspects. Delete it: failure vocabulary is public only when a
   caller decides on it.
