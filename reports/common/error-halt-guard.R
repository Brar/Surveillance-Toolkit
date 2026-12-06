# Stops a render on a chunk whose `error` is set to a value the reports never use. Quarto folds the report's
# `execute: error: false` once into the session's default chunk options; knitr then merges
# each chunk's own options over whatever that store holds when the chunk runs, so an
# `opts_chunk$restore()`, an `opts_template` entry reached through `opts.label`, or a set
# made in an earlier chunk can leave a later chunk an `error` that no longer halts. The
# static gate (scripts/Get-ReportChunkErrorSets.R) reads the forms it can from the source;
# this hook reads the value knitr actually uses, after every merge, so it catches each
# channel a static reader cannot. knitr runs an option hook on every chunk whose options
# carry the option's name (in `call_block`), passing the merged options and taking them
# back, so the hook sees the effective value however it was set.

# Whether the effective value of `error` keeps the render's halt. The hook sees `error` alone.
# R's `FALSE` is the value the reports set to halt on a chunk error, so it keeps the halt. A
# logical `TRUE` does not: knitr resolves a logical `error` together with the chunk's `include`
# (a failing chunk runs past the render when `include` is true and halts when it is false), so
# `TRUE` on its own cannot be confirmed to halt, and the hook aborts it. A number is evaluate's
# `stop_on_error`, measured on evaluate to halt only at `2` (0 runs the error past, 1 stops
# without signalling), so `2` keeps the halt and any other number does not. Anything else — a
# name the render resolved to a non-halt, a vector, `NA` — the hook cannot confirm keeps the
# halt, so it is read as an opt-out, the safe direction: stopping the render to look at one
# chunk is cheaper than publishing a report with a failed chunk.
error_keeps_halt <- function(error) {
  if (is.logical(error) && length(error) == 1L && !is.na(error)) {
    return(!error)
  }
  if (is.numeric(error) && length(error) == 1L && !is.na(error)) {
    return(error == 2)
  }
  FALSE
}

# Registers the option hook, from the first chunk every rendered document runs, so it
# stands in place before any later chunk can reach the option store by another way. The
# hook hands back the chunk options unchanged while a chunk's effective `error` is one the
# reports use — `FALSE`, or the number `2`, which evaluate takes as halting — and names the
# chunk and stops the render at any other value. The hook runs on a chunk whether or not it sets
# `include` or `eval` false, so a chunk that sets `error` alongside `include: false` is stopped
# too (there knitr halts on the failing chunk by itself), and one that sets it alongside
# `eval: false` is stopped even though its code never runs: such a setting is never wanted, and
# one look at a chunk no report carries now is cheaper than reasoning about which value lets an
# error through.
register_render_halt_guard <- function() {
  knitr::opts_hooks$set(error = function(options) {
    if (!error_keeps_halt(options$error)) {
      rlang::abort(sprintf(
        "render halt guard: chunk '%s' sets its effective `error` to %s, which is neither `FALSE` nor `2`; no report sets `error` this way, so the setting is the one to remove.",
        options$label, paste(deparse(options$error), collapse = "")))
    }
    options
  })
}
