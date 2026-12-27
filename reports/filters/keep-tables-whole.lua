-- Hands LaTeX the piece that keeps a table on one page where it fits on one;
-- keep-tables-whole.tex, beside this file, says how.
if not FORMAT:match("latex") then
  return {}
end

--- Put the piece into the document's preamble. The metadata stays as it is.
function Meta()
  quarto.doc.include_file("in-header", "keep-tables-whole.tex")
end
