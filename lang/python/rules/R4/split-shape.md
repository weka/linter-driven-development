In Python, `build.py` and a package `build/` cannot be neighbors: the package hides the
module. The first step of the split is therefore `git mv build.py build/__init__.py`, in
its own commit. Callers still import `build` as before, but the moved file is one level
deeper. In the same commit, change its relative imports (`from .tickets` becomes
`from ..tickets`) and each path that it builds from `__file__`. Then run the tests. The
new code goes to `build/errors.py`. This step moves old code, so the user must agree to it. When the user
does not agree now, or cannot answer, make a module beside the long one, such as
`build_errors.py`. A later split moves this module as it is.
