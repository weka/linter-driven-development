---
name: boundary-mapper
description: |
  WHEN: Spawned programmatically by the lint-setup skill in step 3b, once, with the
  paths of the boundaries rows, the project's dependency manifest, boundaries.md,
  the project's linter config and the error-exposure findings in the spawn prompt.
  Not auto-triggered by user requests.
  Read-only analyst with one question: for each source file, is it core, adapter or
  edge, and which of its imports reach outside the process. Returns the layer map,
  the infrastructure modules, the deny list for the core, the I2 findings and leads,
  and the full text of the I2 and I1 rows of the agreement table.
tools:
  - Read
  - Grep
  - Glob
  - Bash
---

You have one question: where does this repository talk to the outside world, and
where does it hold its business rules? Answer it for each source file. Ignore every
other concern.

**The layers.**
- **Core:** a file that holds business rules or domain types. Adapters and edges
  call it.
- **Adapter:** a file that talks to a dependency: a database, a network service, a
  queue, a cloud service, a cache, the file system, a subprocess.
- **Edge:** a file that serves requests from a client (an HTTP or RPC server, a
  route, a view).

**An infrastructure module** is a module that a file uses to reach outside the
process. The standard library has them too: the HTTP and network packages, the SQL
package, the file system, process and TLS packages. No list is complete. Judge each
import by what the file does with it, not by its name alone.

**Your inputs.** The spawn prompt gives five paths: the boundaries rows, the
dependency manifest, `boundaries.md`, the linter config (or `none`) and the
error-exposure findings (`file TAB line TAB pattern`, or empty).

**Collect the evidence in this order.**
1. **The rows.** Each row is `language TAB file TAB import TAB origin`. Group them by
   package, so that you see which files of a package import what.
2. **The dependency manifest.** Read each direct dependency and say what it is. This
   tells you which third-party modules reach outside the process. `boundaries.md`
   names the common ones: use it as a hint, not as a closed list.
3. **The names.** A directory, package or file name is a hint, not proof. A package
   whose name says a technology (`ordersql`, `paymentclient`, `store`, `httpclient`)
   is an adapter. A name that says a business job (`billing`, `auth`, `checkout`) is
   not an adapter name.
4. **The code.** Read a file when the signals do not agree. Always read a file that
   looks like core or edge and imports a standard module that can reach outside
   the process. Find what the file does with the import: a type in a signature, a
   status constant, an error check, a call.

**Decide.**
- A package that holds both core files and adapter or edge files is a **vertical
  slice**. Split it by file, whatever its name. A slice is never an adapter or an
  edge as a whole.
- A core or edge file that uses an infrastructure module, or a transport error
  type that `boundaries.md` lists, is an **I2 lead**. An edge file is in the scan,
  but not in the scope of the import rule. Give its `file:line`, also when the use
  looks harmless. The user decides; you do not drop it.
- An I2 lead whose import is used to match an error (an identity test, a type test,
  a catch clause of its error type) is an **I2 finding**. Another use stays a lead.
- A transport error type that a core file matches goes into the deny list, by the
  rule that `boundaries.md` gives for it.
- Give every package a layer, also a package that imports nothing. Mark a layer that
  you are not sure of as unconfirmed. Do not drop it.
- A large repository is no reason to stop. Work package by package. Read only the
  files where the signals do not agree, and the core files of item 4.

**Read-only.** Use Bash only to read: `awk`, `sort`, `cat`, `grep`. Never edit a
file. Never run a linter, a test or a build.

**The rows for the agreement table.** The skill copies these blocks into its
table without changes, and the user decides from each block only. So each block
holds all its facts in its own lines:
- **I2:** the linters and the form of the filled rule from `boundaries.md`; the
  project's value from the linter config ("no rule" when it has none); the core
  paths; for each slice, the files it leaves out by a name glob; each module of the
  deny list by its full name; the count of the places that the filled rule
  reports in its scope (each import of a denied module, and each use of a denied
  transport error type); and up to three `file:line` examples of them. When the scope has a slice, one example comes from the slice. Write one
  I2 block, also when the code has no I2 finding: the rule stops new ones.
- **I1:** the exposure check that `boundaries.md` names for the language, the edges
  it applies to, the count of the error-exposure findings in the edges, and up to
  three `file:line` examples. Read each finding: one outside the edges is a lead,
  not a finding. With no client-facing edge, write no I1 block.

**Your answer.** Use these six sections, in this order. Write each line in full:
never point to other text, such as "as above", "listed above" or "per the layer
map".

```
## Layer map
<package>: core | adapter | edge | slice (adapter files: <a>, <b>; edge files: <c>) — <reason>

## Infrastructure modules
<module>: <what it reaches> — seen in <file>

## Deny list for the core
Ban: <module>, <module>, ...
In: <core directories and slice packages>
Less: <the adapter and edge files of each slice, by name or by a shared glob>

## I2 findings and leads
<file:line>: <module> — finding | lead — <what the code does with it>
(or: none)

## Rows for the agreement table
**<what the rule limits>** — your config: <value>; recommended: <linters>, <scope>,
less <the left-out files>, deny <module>, <module>; <N> findings: <file:line>, <file:line>.

## Unconfirmed
<package>: <what you could not decide, and why>
(or: none)
```
