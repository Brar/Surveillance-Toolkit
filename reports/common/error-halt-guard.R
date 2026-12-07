# Stops a render on any chunk whose error would reach the report's output. Quarto installs its
# own `error` output hook before the knit (`knit_hooks$error` in Quarto's rmd resources); this
# replaces it, from the first chunk every rendered document runs, with one that stops the render
# and names the chunk whenever knitr is about to typeset a failing chunk's error.
#
# Acting on the output hook is what makes the guard reach every channel an option hook cannot.
# Knitr calls the `error` output hook as it formats a failing chunk's error, just before the
# `include` option decides whether that output stands, so the guard looks at that outcome rather
# than at the `error` option's value, which a chunk reaches by routes no option hook sees: an
# alias copied onto `error` after the option hooks have run, an option hook registered after this
# one, or an `opts_chunk$restore()` back to knitr's default. Whatever the route, an error that would
# be typeset stops the render here. The guard errs towards halting: a chunk that sets a numeric
# `error` (evaluate's `stop_on_error`) with `include = false` still reaches the hook and is halted,
# though knitr would print nothing. A render with no failing chunk is never touched, because no
# error ever reaches the hook. A chunk that halts on
# its own — `error = FALSE`, the value the reports set — halts before the hook is reached, as
# before. The one way past the guard is code that removes the `error` output hook again; the
# static gate (scripts/Get-ReportChunkErrorSets.R) flags the forms it can read that do so — a
# `knit_hooks$set` or `$merge` taking an `error`, a `knit_hooks$restore()` (which resets every
# hook, this one among them), and a `knit_hooks$delete("error")` — followed through aliases and
# qualified forms, in a sourced helper as in a chunk, this file excepted as the installer. Forms
# no static reader exhausts are caught by the guard itself, which is the defence for the rest.

# Registers the guard, from the first chunk every rendered document runs, so the hook stands in
# place before any later chunk can reach the option store by another way.
register_render_halt_guard <- function() {
  knitr::knit_hooks$set(error = function(x, options) {
    rlang::abort(sprintf(
      "render halt guard: chunk '%s' raised an error that would be typeset into the report; no report lets a chunk error reach the output, so this is the failure to fix.",
      options$label))
  })
}
