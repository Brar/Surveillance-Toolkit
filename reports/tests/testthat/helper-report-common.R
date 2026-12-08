# Sources the reports' shared helper files so the tests exercise the same
# code the renders do. Besides the functions they hold, sourcing installs
# the landscape chunk hook of `infectious-agent-rows.R`; it passes through
# every chunk that does not set its option. `logging.R` itself stays out —
# its `logger` setup is render machinery — so the tests carry a quiet
# `logDebug` under the name the render
# provides, and a helper that logs more than that would fail here unseen.

report_common <- "../../common"
if (!dir.exists(report_common)) {
  # testthat sources helpers from the test directory's working directory;
  # running the suite from the repository root is the documented way.
  report_common <- "reports/common"
}

# Writes fixture files with LF regardless of platform: R's writeLines ends each line with the native
# newline, which is CRLF on Windows, and the repository keeps its text files LF on every platform. The
# reader strips the newline with readLines, so CRLF would not change what it parses; the fixture is
# still written LF so it matches the bytes of a real rendered report and honours the LF-on-every-platform
# policy the repository pins for its text files. `x` is the lines, `path` the file, mirroring
# writeLines(x, path).
write_lf <- function(x, path) {
  con <- file(path, open = "wb")
  on.exit(close(con))
  writeBin(charToRaw(paste0(paste(x, collapse = "\n"), "\n")), con)
}

logDebug <- function(...) invisible(NULL)

source(file.path(report_common, "infectious-agent-rows.R"), local = TRUE)
source(file.path(report_common, "..", "Partner-Report", "metric-states.R"),
     local = TRUE)
