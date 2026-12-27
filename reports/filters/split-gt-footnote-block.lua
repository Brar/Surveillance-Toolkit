-- gt writes a footnoted longtable's source note as a minipage of the full text
-- width.  A minipage is a box: it cannot divide across pages, so where the
-- table ends near a page foot the whole note block jumps to the next page and
-- leaves the space under the table empty.  This filter takes the box apart:
-- the note's paragraphs stand in a group of braces instead, ordinary vertical
-- material LaTeX can break between pages where a full-width box never could.
-- A closing brace does not end an open paragraph, so the group ends the note's
-- last paragraph with the explicit `\par` `\end{minipage}` used to execute;
-- without it, whatever follows the table would continue the note's paragraph.
-- Widow and orphan penalties, left at their document values, keep a lone line
-- of the note from standing at a page's foot or head.
--
-- Zeroing `\parfillskip` needs no separate repair here: the empty overfull
-- box of one em that KOMA-Script's `parskip=half` gave the boxed note came
-- from the box filling the line with the last one; a paragraph of ordinary
-- text never fills its last line that way.
--
-- gt's footnoted table without the longtable stands under `\centering` inside
-- a float, where the note cannot reach a page's foot on its own; the longtable
-- check keeps this filter off that form.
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

--- Stand gt's source note outside its unbreakable box.
---
--- gt's chunk output reaches pandoc's reader as LaTeX verbatim, and the reader
--- hands on every LaTeX environment as a raw block of its own: the longtable
--- and the note minipage are separate blocks, the note block coming directly
--- after the one that ends the longtable.  Where one block holds the whole
--- table (a fenced chunk, an author's raw block), the closed longtable stands
--- in the same block before the note.  Shapes beyond gt's are hand-written
--- LaTeX and stay untouched: a note whose minipage is not of the full text
--- width, a block holding more than one note block or a minipage within the
--- note (which an unwrapping of the first close would tear apart), and a note
--- that opens before the longtable closes, which is not the source note gt
--- puts under its table.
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
        local text = block.text
          :gsub("\\begin%{minipage%}%{\\linewidth%}", "{")
          :gsub("\\end%{minipage%}", "\\par}")
        block = pandoc.RawBlock(block.format, text)
        changed = true
      end
    end
    rewritten[i] = block
  end
  if not changed then
    return nil
  end
  return pandoc.Blocks(rewritten)
end
