-- Quarto resolves `now` only for its own document date and passes `date-meta`
-- to Pandoc unchanged, leaving the sentinel in generated HTML metadata.
-- This filter substitutes the render-time UTC value used as the archive date.

function Meta(meta)
  local value = meta["date-meta"]
  if value and pandoc.utils.stringify(value) == "now" then
    meta["date-meta"] = os.date("!%Y-%m-%dT%H:%M:%SZ")
    return meta
  end
end
