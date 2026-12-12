# The sum identities of a rehearsal, passed to
# `Rscript scripts/Audit-WithheldRecoveries.R --identities <this file>`.
#
# An identity states an equation a reader can perform on printed figures:
# `total` equals the target figure plus the `components`, so the withheld
# target follows as `total - sum(components)`. Every component must stand
# PRINTED in the datasets handed to the audit: a coordinate a mark covers is
# not printed, and an identity with an unprintable component never fires —
# the reader cannot subtract a blank either. The edition names must be the
# `--edition` names of the run. A target names the one figure the sum
# recovers: its edition above all, since a sum over one edition's printed
# figures recovers that edition's withheld figure and no other edition's; its
# `part` names that figure's measure, never the empty part that would stand
# for every measure the coordinate holds. Counts live in the `total` column
# of their one-row or keyed summary table (the infections table keyed by
# `inf_type`), so a count's coordinate names the part `total`.
#
# The five published editions are the overall report and the reports of the
# birth-weight classes 500 to 999 g and 1000 to 1499 g and of the
# gestational-age ranges 24 to 27 and 28 to 31 completed weeks. Each division
# covers the overall edition's infants exactly once, but the class or range
# the reports do not publish, the rest, prints no figures of its own: what
# the withholding protects is that a reader cannot work the rest's figures
# out from the published editions. The only sum identities a reader of the
# five published editions can therefore run are the two rest-empty ones
# below, each with the check that the overall count less both published
# classes' counts is nought: the withheld class count follows as the overall
# count less the other class's, the equation closes exactly when the rest
# stands empty, and a disagreement refutes the identity it disagrees with.
# The target names the division's smaller class, where a small cell is the
# likelier to be withheld; the check itself is symmetric, and a run whose
# withheld count sits in the other class declares the mirrored identity.
#
# No other combination of the five editions closes, and that is itself the
# audit's finding. The gestational-age division admits no further identity
# for the same reason the birth-weight division does: the ranges below 24
# completed weeks and above 31 print nowhere. A case-mix figure divides
# along the other variable than its edition narrows by, so no printed bins
# of one edition sum to a figure of another. The two divisions combined are
# printed in no edition either, since each edition narrows its dataset by
# one variable alone. No engine test pins the class sums against the
# overall edition; this audit, not the engine, is what checks that the two
# published classes and the unpublished rest partition the overall
# edition's infants.

audit_identities <- list(
  list(
    name = "bw-rest-empty-n-patients",
    target = list(edition = "bw500-999", table = "n_patients", part = "total",
                  keys = character()),
    total = list(edition = "overall", table = "n_patients", part = "total",
                 keys = character()),
    components = list(
      list(edition = "bw1000-1499", table = "n_patients", part = "total",
           keys = character()))),
  list(
    name = "ga-rest-empty-n-patients",
    target = list(edition = "ga24-27", table = "n_patients", part = "total",
                  keys = character()),
    total = list(edition = "overall", table = "n_patients", part = "total",
                 keys = character()),
    components = list(
      list(edition = "ga28-31", table = "n_patients", part = "total",
           keys = character()))))
