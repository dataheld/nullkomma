---
name: nk-r-design
description: How to design, validate and document R functions in a nullkomma project; read before writing, refactoring or documenting R functions, and when jarl or jscpd report complexity, nesting or duplication.
---

# Designing R functions

Follow the [tidy design principles](https://design.tidyverse.org).
These points decide what they leave open.

Never add a dependency to follow this skill.
Use checkmate, cli, dplyr, purrr and rlang
only where `DESCRIPTION` already lists them in `Imports`;
otherwise use the fallback named after "else".
A `usethis::use_standalone()` file counts as the packages
in its `imports:` header:
rlang's `purrr` and `types-check` files both need rlang.

## Flatten branching

Deep nesting, long function bodies and repetition are smells;
jarl (`cyclomatic_complexity`, `unnecessary_nesting`) and jscpd report them.
Pick the fix by what the code branches on:

- type: S3 dispatch;
- a value: `rlang::arg_match()`, else `match.arg()`; then `switch()`;
- vectorised conditions: `dplyr::case_when()`, else `ifelse()`;
- invalid input: guard clauses at the top;
- elements: purrr with `\(x)` lambdas;
  else `usethis::use_standalone("r-lib/rlang", "purrr")`;
  else `vapply()` or `Map()`.

## Choose the toolkit

Neither vctrs nor rlang is a general functional programming toolkit:

- vctrs only to define vector classes,
  or for size- and type-stable primitives in packages;
- rlang for tidy eval, `arg_match()` and conditions.

## Validate and signal

- Validate arguments with checkmate: `assert_*()`,
  and its `check_*()`, `test_*()` and `expect_*()` flavours where they fit;
  else guard clauses that call `stop()`.
- Signal other conditions with `cli::cli_abort()` and `cli::cli_warn()`;
  else `stop()` and `warning()`.

## Document

- Say why a user needs the function; never narrate the implementation.
- Prefer structured roxygen tags
  (`@param`, `@returns`, `@family`, `@seealso`, `@examples`) over prose.
- Keep `@description` and `@details` terse, or omit them:
  roxygen2 copies the title into `\description`.

## Keep families consistent

Similar functions take the same argument names in the same order.
Share their docs with `@inheritParams`, `@inherit`, `@inheritDotParams`
and `@family`; see
[reusing documentation](https://roxygen2.r-lib.org/articles/reuse.html)
and [cross-references](https://roxygen2.r-lib.org/articles/index-crossref.html).
