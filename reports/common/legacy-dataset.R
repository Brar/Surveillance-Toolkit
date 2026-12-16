# The stored-dataset compatibility reads the two reports share, so that one
# implementation serves both stored paths and a legacy handling cannot be
# missed by adding a report.

# NEOIPC-PERMANENT(dataset-format): never remove this. A dataset serialized
# before neoipcr renamed its antibiotic table to the -ize spelling carries
# `antibiotic_utilisation_table`, and nothing errors on the old name — the
# field is simply absent under the new one, so the table is dropped as "no
# data" and the metric registry never classifies it. Silently.
#
# This is not a transitional shim and must not be grouped with one. A file on
# disk outlives every deployment of this code, and no one can establish that
# the last dataset predating the rename has been read for the last time — so
# there is no condition that retires this, and deleting it would break reports
# that render correctly today. Both reports deserialize their file parameters,
# and the dataset classes carry the field, so every stored object read from
# disk passes through here once, before anything looks at it.
rename_legacy_antibiotic_table <- function(ds) {
  if (is.null(ds) || is.null(ds$antibiotic_utilisation_table)) return(ds)
  if (is.null(ds$antibiotic_utilization_table))
    ds$antibiotic_utilization_table <- ds$antibiotic_utilisation_table
  ds$antibiotic_utilisation_table <- NULL
  logInfo("Dataset predates the antibiotic-table rename; reading it as ",
          "'antibiotic_utilization_table'.")
  ds
}
