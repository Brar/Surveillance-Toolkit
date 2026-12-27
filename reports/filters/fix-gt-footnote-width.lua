-- gt closes the LaTeX group around a longtable (`\endgroup`) before the
-- paragraph holding the block of source notes ends.  KOMA-Script's
-- `parskip=half`, which Pandoc's template applies to the reports' `scrartcl`
-- class, keeps the last line of a paragraph at least 1 em short, and gt's note
-- block is a box as wide as the line: the box paragraph therefore overfulls by
-- that em at the `\par` after `\endgroup`, once per table with notes.  The box
-- holds no glyphs, so the page does not change; the warning in the build log
-- does.  Zeroing `\parfillskip` takes effect only where that `\par` falls
-- inside the group carrying the setting, and gt's `\endgroup` restores the
-- document value first, so the repair wraps the block in a group of its own
-- and ends the paragraph inside it.
--
-- gt's footnoted table without the longtable stands under `\centering`, which
-- centers the box and overfulls nothing; the longtable check keeps this filter
-- off that form.
if not FORMAT:match("latex") then
  return {}
end

--- Whether a raw LaTeX block is LaTeX for which a longtable ends here.
--- @param el pandoc.RawBlock
--- @param needle string plain substring
--- @return boolean
local function block_holds(el, needle)
  return el.t == "RawBlock"
    and (el.format == "latex" or el.format == "tex")
    and el.text:find(needle, 1, true) ~= nil
end

--- How often a plain substring occurs in a string.
--- @param text string
--- @param needle string plain substring
--- @return number
local function count_of(text, needle)
  local count = 0
  local from = 1
  while true do
    local found = text:find(needle, from, true)
    if not found then
      return count
    end
    count = count + 1
    from = found + #needle
  end
end

--- End gt's source-note box paragraph inside a group of zero `\parfillskip`.
---
--- gt's chunk output reaches pandoc's reader as LaTeX verbatim, and the reader
--- hands on every LaTeX environment as a raw block of its own: the longtable
--- and the note minipage are separate blocks, the note block coming directly
--- after the one that ends the longtable.  Where one block holds the whole
--- table (a fenced chunk, an author's raw block), the closed longtable stands
--- in the same block before the note.  Shapes beyond gt's are hand-written
--- LaTeX and stay untouched: a note whose minipage is not of the full text
--- width, a block holding more than one note block or a minipage within the
--- note (which a wrap of the first close would tear apart), and a note that
--- opens before the longtable closes, whose box paragraph ends inside the
--- table's own group.
---
--- @param blocks pandoc.Blocks
--- @return pandoc.Blocks|nil the rewritten blocks, or nil where none are
function Blocks(blocks)
  local changed = false
  local rewritten = {}
  for i = 1, #blocks do
    local block = blocks[i]
    local note_open = "\\begin{minipage}{\\linewidth}"
    if block_holds(block, note_open)
      and count_of(block.text, note_open) == 1
      and count_of(block.text, "\\end{minipage}") == 1 then
      local note_start = block.text:find(note_open, 1, true)
      local longtable_end = block.text:find("\\end{longtable", 1, true)
      local repaired = false
      if longtable_end and note_start > longtable_end then
        repaired = true
      elseif block.text:find("\\begin{longtable", 1, true) == nil
        and i > 1 and block_holds(blocks[i - 1], "\\end{longtable") then
        repaired = true
      end
      if repaired then
        local text, count = block.text:gsub(
          "(\\begin%{minipage%}%{\\linewidth%}.-\\end%{minipage%})",
          "{\\setlength{\\parfillskip}{0pt}\n%1\n\\par}")
        if count == 1 then
          block = pandoc.RawBlock(block.format, text)
          changed = true
        end
      end
    end
    rewritten[i] = block
  end
  if not changed then
    return nil
  end
  return pandoc.Blocks(rewritten)
end
