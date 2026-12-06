# Source-side helper of the fixture generators in this directory. Reads the one
# pointer file reports/tests/fixtures/neoipcr-commit and refuses a source checkout
# that does not carry the commit it names, so the fixtures and the CI reports-test
# step (which installs the same commit) cannot drift from the tree they are built
# against. The generators source this by path; it defines one function and runs
# nothing.

require_fixture_commit <- function(neoipcr_src, pointer_file, fix_dir) {
  pointer_lines <- readLines(pointer_file)
  fixture_commit <- pointer_lines[!grepl("^#", pointer_lines)][1]
  have <- suppressWarnings(system2(
    "git", c("-C", neoipcr_src, "cat-file", "-e", paste0(fixture_commit, "^{commit}")),
    stdout = NULL, stderr = NULL))
  if (!identical(have, 0L)) {
    stop("the checkout ", neoipcr_src, " does not carry commit ", fixture_commit,
         " (named in ", fix_dir, "/neoipcr-commit); fetch it before regenerating.")
  }
  invisible(fixture_commit)
}
