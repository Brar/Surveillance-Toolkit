# The engine's own `withheld_is_withheld()` answers the shared case table of
# `helper-withheld-rule.R`, so the reports' matcher cannot drift from the rule
# it restates. The reports' helper suite does not install neoipcr and this
# branch's CI does not either, so this file skips where the package is
# absent — the cases then stand answered by `test-withheld-matcher.R` alone,
# and a run with neoipcr installed (the pinned commit dce4e0b, in a library
# named by R_LIBS) is what vouches the restatement against the engine.

test_that("the engine answers the shared rule's cases as the table gives them", {
  skip_if_not_installed("neoipcr")
  # An engine of another version answers from its own rule, not the one the
  # table restates: it vouches nothing, and a run must read as not run.
  if (!identical(packageVersion("neoipcr"), package_version("0.0.0.9006"))) {
    skip(paste0("the case table restates the matcher at neoipcr 0.0.0.9006 ",
                "(commit dce4e0b); the installed engine is ",
                packageVersion("neoipcr")))
  }
  matcher <- getFromNamespace("withheld_is_withheld", "neoipcr")
  for (case in withheld_rule_cases()) {
    index <- withheld_rule_case_index(case)
    expect_equal(
      matcher(index, case$table, part = case$part, keys = case$keys),
      case$expect,
      info = case$label)
  }
})
