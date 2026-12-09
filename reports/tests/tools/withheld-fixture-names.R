# The one naming rule of the withheld benchmark fixtures. A fixture is named
# by its family and its marks in registration order, hashed; the generator
# that writes a fixture and the loader the tests read it through both
# compute the name here, so a request for a coordinate finds exactly the file
# that carries it and cannot drift into another. `withheld_fixture_body()`
# is the canonical text, shared verbatim; both sides must source this file,
# never restate it.

withheld_mark_signature <- function(m) {
  keys <- if (length(m$keys))
    paste(sprintf("%s=%s", names(m$keys),
                  ifelse(is.na(m$keys), "∅", m$keys)), collapse = ",")
  else "-"
  # A whole-row or whole-figure mark carries no `part` element at all; the
  # generator's own mark builder defaults it to the empty string, so the
  # missing element signs as that same empty string.
  part <- if (is.null(m$part)) "" else m$part
  sprintf("%s|%s|%s", m$table, if (nzchar(part)) part else "-", keys)
}

withheld_fixture_body <- function(family, marks) {
  paste0(family, "|",
         paste(vapply(marks, withheld_mark_signature, character(1)),
               collapse = ";"), "\n")
}

# The coordinate's hash. The file name prefixes a human alias the generator
# chose; the loader resolves a coordinate by the hash alone, through
# `withheld_fixture_pattern()`, so the two sides never need to agree on the
# alias.
withheld_fixture_hash <- function(family, marks) {
  path <- tempfile()
  con <- file(path, "wb")
  writeBin(charToRaw(withheld_fixture_body(family, marks)), con)
  close(con)
  on.exit(unlink(path))
  substr(tools::md5sum(path)[[1]], 1, 12)
}

withheld_fixture_file <- function(family, marks, alias) {
  sprintf("withheld-%s-%s.json", alias, withheld_fixture_hash(family, marks))
}

withheld_fixture_pattern <- function(family, marks) {
  sprintf("^withheld-.+-%s\\.json$", withheld_fixture_hash(family, marks))
}
