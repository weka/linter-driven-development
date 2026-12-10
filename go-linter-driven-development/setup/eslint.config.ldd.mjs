// Recommended ESLint flat-config fragment of the linter-driven-development
// plugins: every rule the plugin's routing table routes to one of the thirteen
// design rules, at the limits the rules name. Each rule line says which rule its
// failures feed. The lint-setup skill proposes it, and writes it only after the
// user agrees. The repository's owners can also copy it, or the parts they want,
// beside eslint.config.js and spread it before their own entries. Later entries
// win, so every limit the repository's config already sets stays the
// repository's:
//
//   import ldd from './eslint.config.ldd.mjs'
//   export default [...ldd, ...yourConfig]
//
// residue-exempt: an ESLint configuration names its plugins and rules on purpose.
// It needs eslint-plugin-sonarjs, eslint-plugin-react, eslint-plugin-react-hooks,
// eslint-plugin-promise, eslint-plugin-import and typescript-eslint; a repository
// that does not use one of them leaves its rules out. The @typescript-eslint rules
// below need type information: the repository's config sets typescript-eslint's
// parser with parserOptions.projectService for these files, or ESLint stops with
// an error. Limits a repository already sets stay the repository's: the linter is
// the authority for every threshold it holds. Rules this file leaves out (style,
// imports, formatting) are the repository's own choice, and so is
// no-restricted-syntax on import.meta.env outside the config module (R8): the
// config module's path is the repository's. A repository that sets its own
// no-restricted-syntax replaces the selectors below: copy them into its list. An
// error in String() or a template string is left to review: most of them are log
// lines or a wrapped cause, and neither crosses a trust boundary.
//
// Adopt it on an existing codebase with ESLint's bulk suppressions: run
// `npx eslint --suppress-all` once to record today's violations, so only new ones
// fail; `npx eslint --prune-suppressions` drops the entries that are fixed.

import importPlugin from 'eslint-plugin-import'
import promise from 'eslint-plugin-promise'
import react from 'eslint-plugin-react'
import reactHooks from 'eslint-plugin-react-hooks'
import sonarjs from 'eslint-plugin-sonarjs'
import tseslint from 'typescript-eslint'

export default [
  {
    files: ['**/*.{ts,tsx}'],
    plugins: {
      '@typescript-eslint': tseslint.plugin,
      import: importPlugin,
      promise,
      react,
      'react-hooks': reactHooks,
      sonarjs,
    },
    rules: {
      // R3 storifying
      'sonarjs/cognitive-complexity': ['error', 15],
      'sonarjs/cyclomatic-complexity': ['error', { threshold: 10 }],
      'sonarjs/expression-complexity': ['error', { max: 5 }],
      // R3's limits: more than 50 lines or more than 2 nesting levels
      'sonarjs/max-lines-per-function': ['error', { maximum: 50 }],
      'sonarjs/nested-control-flow': ['error', { maximumNestingLevel: 2 }],
      'sonarjs/no-nested-conditional': 'error',
      'sonarjs/no-nested-functions': 'error',
      'sonarjs/elseif-without-else': 'error',
      'react/no-unstable-nested-components': 'error',
      // R1 primitive obsession
      'max-params': ['error', 4],
      'sonarjs/no-duplicate-string': ['error', { threshold: 3 }],
      'sonarjs/max-union-size': ['error', { threshold: 4 }],
      'sonarjs/no-identical-functions': 'error',
      'react/no-array-index-key': 'error',
      'no-magic-numbers': ['error', {
        ignore: [-1, 0, 1, 2],
        ignoreArrayIndexes: true,
        ignoreDefaultValues: true,
        ignoreClassFieldInitialValues: true,
        detectObjects: false,
      }],
      // R2 self-validating types: parse at the boundary
      '@typescript-eslint/no-explicit-any': 'error',
      '@typescript-eslint/no-non-null-assertion': 'error',
      '@typescript-eslint/no-unsafe-argument': 'error',
      '@typescript-eslint/no-unsafe-assignment': 'error',
      '@typescript-eslint/no-unsafe-call': 'error',
      '@typescript-eslint/no-unsafe-member-access': 'error',
      '@typescript-eslint/no-unsafe-return': 'error',
      '@typescript-eslint/no-unnecessary-condition': 'error',
      // R5 vertical slice: one juicy module per file; counts code lines only
      'sonarjs/max-lines': ['error', { maximum: 450 }],
      'react/no-multi-comp': ['error', { ignoreStateless: false }],
      // R8 no globals
      'import/no-mutable-exports': 'error',
      // R10 concurrency safety
      'react-hooks/exhaustive-deps': 'error',
      'react-hooks/set-state-in-effect': 'error',
      '@typescript-eslint/no-floating-promises': 'error',
      '@typescript-eslint/no-misused-promises': 'error',
      'promise/catch-or-return': 'error',
      // R11 conditional dispatch
      '@typescript-eslint/switch-exhaustiveness-check': 'error',
      'sonarjs/no-nested-switch': 'error',
      'sonarjs/max-switch-cases': 'error',
      'sonarjs/no-small-switch': 'error',
      // R13 error invariants
      'preserve-caught-error': 'error', // I4 (handle once, log once)
      'no-useless-catch': 'error', // I4 (handle once, log once)
      'sonarjs/no-ignored-exceptions': 'error', // I4 (handle once, log once)
      // I1 (only an explicit public message crosses a trust boundary): no `error as AxiosError`
      '@typescript-eslint/consistent-type-assertions': ['error', { assertionStyle: 'never' }],
      // I1 (only an explicit public message crosses a trust boundary), I5 (inspect by identity, kind or behaviour, never by text)
      'no-restricted-syntax': ['error',
        {
          selector: "CallExpression[callee.property.name=/^(includes|startsWith|endsWith|match|indexOf|search)$/] > MemberExpression.callee > MemberExpression.object[property.name='message'][object.name=/^(e|err|error|ex|exc|exception|reason)$/]",
          message: 'Inspect an error by its kind or type, never by its message text (R13).',
        },
        {
          selector: "BinaryExpression[operator=/^[!=]==?$/] > MemberExpression[property.name='message'][object.name=/^(e|err|error|ex|exc|exception|reason)$/]",
          message: 'Inspect an error by its kind or type, never by its message text (R13).',
        },
        {
          selector: "CallExpression[callee.property.name='test'] > MemberExpression.arguments[property.name='message'][object.name=/^(e|err|error|ex|exc|exception|reason)$/]",
          message: 'Inspect an error by its kind or type, never by its message text (R13).',
        },
        {
          selector: "CallExpression[callee.object.name='JSON'][callee.property.name='stringify'] > Identifier.arguments[name=/^(e|err|error|ex|exc|exception|reason)$/]",
          message: 'Never serialize an error: it can carry the request and its credentials (R13).',
        },
      ],
      // R2 self-validating types: only Error values are thrown and rejected
      '@typescript-eslint/only-throw-error': 'error',
      'prefer-promise-reject-errors': 'off',
      '@typescript-eslint/prefer-promise-reject-errors': 'error',
      '@typescript-eslint/use-unknown-in-catch-callback-variable': 'error',
      // R12 mutation discipline
      'no-param-reassign': ['error', { props: true }],
      'sonarjs/prefer-read-only-props': 'error',
      'react/no-direct-mutation-state': 'error',
    },
  },
  // R13 templates, off until a repository has a layer map: lint-setup fills
  // the paths with the repository's own and writes them only after the user
  // agrees. One entry for every file but the API client directory. Not
  // import/no-restricted-paths, which zones local paths for feature layering.
  // {
  //   files: ['src/**/*.{ts,tsx}'],
  //   ignores: ['<api client dir>/**'],
  //   rules: {
  //     // I2: only the API client talks HTTP
  //     '@typescript-eslint/no-restricted-imports': ['error', { paths: [
  //       { name: 'axios', message: 'Only <api client dir> talks HTTP (R13).' },
  //     ] }],
  //     'no-restricted-syntax': ['error',
  //       // first, each selector of the entry above: this list replaces that one
  //       // I2: only the API client reads a parse failure; not importNames,
  //       // which also reports every import * as z from 'zod'
  //       { selector: "Identifier[name=/^Zod(Error|Issue)$/]", message: 'Only <api client dir> reads a parse failure (R13).' },
  //       // I1: an error's own text never reaches the user or a client
  //       { selector: ":matches(JSXExpressionContainer, JSXExpressionContainer > ChainExpression) > MemberExpression[property.name=/^(message|stack)$/][object.name=/^(e|err|error|ex|exc|exception|reason)$/]",
  //         message: 'Show a message written for the user, never an error\'s own text (R13).' },
  //       { selector: ":matches(CallExpression[callee.object.name=/^(res|reply|response|Response|NextResponse)$/], CallExpression[callee.object.callee.object.name=/^(res|reply|response)$/])[callee.property.name=/^(send|json|end|write)$/] MemberExpression[property.name=/^(message|stack)$/][object.name=/^(e|err|error|ex|exc|exception|reason)$/]",
  //         message: 'Answer with a public message and a correlation ID, never an error\'s own text (R13).' },
  //     ],
  //   },
  // },
  {
    // Tests are long and repeat literals by design.
    files: ['**/*.test.{ts,tsx}', '**/*.spec.{ts,tsx}'],
    rules: {
      'sonarjs/max-lines-per-function': 'off',
      'sonarjs/no-duplicate-string': 'off',
      'sonarjs/no-nested-functions': 'off',
      'max-params': 'off',
      'no-magic-numbers': 'off',
      'react/no-multi-comp': 'off',
      '@typescript-eslint/no-non-null-assertion': 'off',
      '@typescript-eslint/consistent-type-assertions': 'off',
    },
  },
]
