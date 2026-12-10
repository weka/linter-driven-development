# Error boundaries — the lint-setup reference

<!-- residue-exempt: this reference names each language's infrastructure packages, error libraries and linter rules on purpose. -->

The lint-setup skill reads this file in step 3b. It lists, for the languages of this
plugin, what step 3b needs to know: which imports are infrastructure, which error
libraries, wrappers and loggers a house convention uses, how a client-facing edge
looks, the leak and exposure patterns, and each template rule filled in. The
templates are commented out in the recommended configs under
`<this skill dir>/../../setup/`: step 6 uncomments one only when the user agrees to
its row, with the repository's own paths.

{{include "skills/lint-setup/boundaries.md"}}
