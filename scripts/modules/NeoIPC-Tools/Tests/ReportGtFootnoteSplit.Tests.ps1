#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Gates the reports' repair that lets gt's source note divide across pages.

.DESCRIPTION
    gt writes a footnoted longtable's source note as a minipage of the full
    text width, an unbreakable box: where the table ends near a page foot, the
    whole note block jumps to the next page and leaves the space under the
    table empty. The repository filter replaces that box's environment with a
    group of its own, which ends the paragraph inside it as the box did but
    lets LaTeX break the note between pages. A small render holds the repair
    on gt's note under a longtable, both as separate raw blocks and fenced
    whole, and holds the hand-written wider shapes — a narrower minipage, two
    note blocks in one, a note holding a minipage of its own, a note opening
    before the longtable closes, and a note under a plain table — untouched.
    A configuration check holds every report that lists the sibling footnote
    filter to list this one too. The render test stays local where Quarto is
    absent.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/ReportGtFootnoteSplit.Tests.ps1
#>

BeforeAll {
    Import-Module powershell-yaml -ErrorAction Stop

    $script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..' '..')).Path
    $script:ReportsRoot = Join-Path $script:RepoRoot 'reports'
    $script:FilterPath = Join-Path $script:ReportsRoot 'filters' 'split-gt-footnote-block.lua'
    $script:Utf8NoBom = [System.Text.UTF8Encoding]::new($false)

    # The LaTeX of a footnoted gt table as the reports' chunks hand it on.  The
    # verbatim chunk output reaches pandoc's reader as separate raw blocks per
    # LaTeX environment, the source-note minipage its own block directly after
    # the longtable.
    $script:GtFootnoteLatex = @(
        '```{=latex}'
        '\begin{longtable}{@{\extracolsep{\fill}}l|r@{}}'
        'Alpha & 11 \\'
        '\end{longtable}'
        '```'
        ''
        '```{=latex}'
        '\begin{minipage}{\linewidth}'
        '\vspace{.05em}'
        'A limit note.\\'
        '\end{minipage}'
        '```'
    ) -join "`n"

    # The same table fenced whole: one raw block holding the longtable and the
    # note, the shape an author's ```{=latex}` fence or an inline chunk hands
    # pandoc as one block.
    $script:GtWholeTableLatex = @(
        '```{=latex}'
        '\begin{longtable}{@{\extracolsep{\fill}}l|r@{}}'
        'Alpha & 11 \\'
        '\end{longtable}'
        ''
        '\begin{minipage}{\linewidth}'
        '\vspace{.05em}'
        'A limit note.\\'
        '\end{minipage}'
        '```'
    ) -join "`n"

    # A whole fenced block holding a longtable and two full-width note blocks
    # beside one another, the shape of hand-written LaTeX rather than of one gt
    # table.
    $script:TwoNotesWholeTableLatex = @(
        '```{=latex}'
        '\begin{longtable}{@{\extracolsep{\fill}}l|r@{}}'
        'Alpha & 11 \\'
        '\end{longtable}'
        ''
        '\begin{minipage}{\linewidth}'
        'One note.\\'
        '\end{minipage}'
        ''
        '\begin{minipage}{\linewidth}'
        'Another note.\\'
        '\end{minipage}'
        '```'
    ) -join "`n"

    # A whole fenced block whose full-width note block holds a minipage of its
    # own: one gt table's note never does, and the filter takes such hand-written
    # LaTeX for what it is.
    $script:NestedNoteWholeTableLatex = @(
        '```{=latex}'
        '\begin{longtable}{@{\extracolsep{\fill}}l|r@{}}'
        'Alpha & 11 \\'
        '\end{longtable}'
        ''
        '\begin{minipage}{\linewidth}'
        'A note that holds \begin{minipage}{0.5\linewidth}a narrow block\end{minipage} inside.'
        '\end{minipage}'
        '```'
    ) -join "`n"

    # A whole fenced block whose note block opens before the longtable, so a
    # repair keyed on the closed table ahead of it would tear the shape apart.
    $script:NoteBeforeTableWholeTableLatex = @(
        '```{=latex}'
        '\begin{minipage}{\linewidth}'
        'A limit note.\\'
        '\end{minipage}'
        ''
        '\begin{longtable}{@{\extracolsep{\fill}}l|r@{}}'
        'Alpha & 11 \\'
        '\end{longtable}'
        '```'
    ) -join "`n"

    # The same note as gt writes it without the longtable: the note's full-width
    # minipage stands inside a plain table float, where the float itself keeps
    # the note from dividing and the shape is not the one the reports leave on a
    # page's foot.
    $script:GtTabularNoteLatex = @(
        '```{=latex}'
        '\begin{table}'
        '\begin{tabular*}{\linewidth}{@{\extracolsep{\fill}}l|r}'
        'Alpha & 11 \\'
        '\end{tabular*}'
        '\begin{minipage}{\linewidth}'
        '\vspace{.05em}'
        'A limit note.\\'
        '\end{minipage}'
        '\end{table}'
        '```'
    ) -join "`n"

    function script:Invoke-LatexRender {
        param(
            [string]$Directory,
            [string]$Name,
            [string]$Body
        )

        $mdPath = Join-Path $Directory "$Name.md"
        $frontMatter = @(
            '---'
            'title: "Small"'
            'format: markdown'
            'execute:'
            '  enabled: false'
            '---'
        ) -join "`n"
        [System.IO.File]::WriteAllText($mdPath, $frontMatter + "`n`n" + $Body + "`n", $script:Utf8NoBom)

        $render = & quarto render $mdPath --to latex --lua-filter $script:FilterPath 2>&1 | Out-String
        $renderTail = ($render -split "`n" | Select-Object -Last 12) -join "`n"
        $LASTEXITCODE | Should -Be 0 -Because "the filter must accept a small LaTeX document; the last lines were:`n$renderTail"
        return [System.IO.File]::ReadAllText((Join-Path $Directory "$Name.tex"))
    }
}

Describe 'The source-note block filter' {
    BeforeAll {
        if (-not (Get-Command quarto -ErrorAction SilentlyContinue)) {
            $script:QuartoMissing = $true
        }
    }

    It 'takes gt''s note box open so the note can divide' {
        if ($script:QuartoMissing) {
            Set-ItResult -Skipped -Because 'Quarto is not installed; only the render itself shows the box'
            return
        }

        $scratch = Join-Path $TestDrive 'gt'
        New-Item -ItemType Directory -Path $scratch | Out-Null
        $tex = Invoke-LatexRender -Directory $scratch -Name 'note' -Body $script:GtFootnoteLatex

        $boxes = ([regex]::Matches($tex, [regex]::Escape('\begin{minipage}{\linewidth}'))).Count
        $boxes | Should -Be 0 -Because 'the note under a longtable must stop standing in a box that no page can break'
        $tex | Should -Match 'A limit note\.\\\\\r?\n\\par\}' `
            -Because 'a closing brace does not end an open paragraph, so the group must end the note with the `\par` the minipage used to execute'
        $tex | Should -Match 'A limit note\.' `
            -Because 'the note text must stand as it did, only outside the box'
    }

    It 'opens the box in a whole-table raw block too' {
        if ($script:QuartoMissing) {
            Set-ItResult -Skipped -Because 'the filter is only needed when a render happens'
            return
        }

        $scratch = Join-Path $TestDrive 'whole'
        New-Item -ItemType Directory -Path $scratch | Out-Null
        $tex = Invoke-LatexRender -Directory $scratch -Name 'whole' -Body $script:GtWholeTableLatex

        $boxes = ([regex]::Matches($tex, [regex]::Escape('\begin{minipage}{\linewidth}'))).Count
        $boxes | Should -Be 0 -Because 'one fenced raw block holding longtable and note must lose the box as well'
        $tex | Should -Match 'A limit note\.\\\\\r?\n\\par\}' `
            -Because 'the fenced shape must end the note paragraph too, the way `\end{minipage}` did'
        $tex | Should -Match 'A limit note\.' `
            -Because 'the note text must stand as it did, only outside the box'
    }

    It 'keeps the note text whole' {
        if ($script:QuartoMissing) {
            Set-ItResult -Skipped -Because 'the filter rewrites the block around the note only'
            return
        }

        $scratch = Join-Path $TestDrive 'text'
        New-Item -ItemType Directory -Path $scratch | Out-Null
        $tex = Invoke-LatexRender -Directory $scratch -Name 'note' -Body $script:GtFootnoteLatex

        $tex | Should -Match '\\vspace\{\.05em\}\r?\nA limit note\.\\' `
            -Because 'the filter may take the box apart but must leave every token of the note itself in order'
    }

    It 'leaves a block of two note blocks as it is' {
        if ($script:QuartoMissing) {
            Set-ItResult -Skipped -Because 'the filter is only needed when a render happens'
            return
        }

        $scratch = Join-Path $TestDrive 'twonotes'
        New-Item -ItemType Directory -Path $scratch | Out-Null
        $tex = Invoke-LatexRender -Directory $scratch -Name 'twonotes' -Body $script:TwoNotesWholeTableLatex

        $boxes = ([regex]::Matches($tex, [regex]::Escape('\begin{minipage}{\linewidth}'))).Count
        $boxes | Should -Be 2 -Because 'one gt note block never holds two full-width blocks, so this hand-written shape keeps both boxes rather than half of one'
    }

    It 'leaves a note block that holds another as it is' {
        if ($script:QuartoMissing) {
            Set-ItResult -Skipped -Because 'the filter is only needed when a render happens'
            return
        }

        $scratch = Join-Path $TestDrive 'nested'
        New-Item -ItemType Directory -Path $scratch | Out-Null
        $tex = Invoke-LatexRender -Directory $scratch -Name 'nested' -Body $script:NestedNoteWholeTableLatex

        $boxes = ([regex]::Matches($tex, [regex]::Escape('\begin{minipage}'))).Count
        $boxes | Should -Be 2 -Because 'a note block holding a minipage of its own is hand-written LaTeX, and taking the outer box apart would leave the inner one without its shape'
    }

    It 'leaves a note that opens before the longtable as it is' {
        if ($script:QuartoMissing) {
            Set-ItResult -Skipped -Because 'the filter is only needed when a render happens'
            return
        }

        $scratch = Join-Path $TestDrive 'before'
        New-Item -ItemType Directory -Path $scratch | Out-Null
        $tex = Invoke-LatexRender -Directory $scratch -Name 'before' -Body $script:NoteBeforeTableWholeTableLatex

        $boxes = ([regex]::Matches($tex, [regex]::Escape('\begin{minipage}{\linewidth}'))).Count
        $boxes | Should -Be 1 -Because 'a note that opens before the longtable is not gt''s source note after the table, and stays as written'
    }

    It 'leaves a narrower minipage as it is' {
        if ($script:QuartoMissing) {
            Set-ItResult -Skipped -Because 'the filter is only needed when a render happens'
            return
        }

        $scratch = Join-Path $TestDrive 'narrow'
        New-Item -ItemType Directory -Path $scratch | Out-Null
        $body = $script:GtFootnoteLatex.Replace('\begin{minipage}{\linewidth}', '\begin{minipage}{0.5\linewidth}')
        $tex = Invoke-LatexRender -Directory $scratch -Name 'narrow' -Body $body

        $boxes = ([regex]::Matches($tex, [regex]::Escape('\begin{minipage}{0.5\linewidth}'))).Count
        $boxes | Should -Be 1 -Because 'hand-written LaTeX, which a narrower minipage marks, must keep its box'
    }

    It 'leaves a note under a plain table as it is' {
        if ($script:QuartoMissing) {
            Set-ItResult -Skipped -Because 'the filter is only needed when a render happens'
            return
        }

        $scratch = Join-Path $TestDrive 'tabular'
        New-Item -ItemType Directory -Path $scratch | Out-Null
        $tex = Invoke-LatexRender -Directory $scratch -Name 'tabular' -Body $script:GtTabularNoteLatex

        $boxes = ([regex]::Matches($tex, [regex]::Escape('\begin{minipage}{\linewidth}'))).Count
        $boxes | Should -Be 1 -Because 'a note inside a plain table float stands in the float, not on the page, and its box leaves no empty space under the table'
    }

    It 'opens one box per footnoted table' {
        if ($script:QuartoMissing) {
            Set-ItResult -Skipped -Because 'the filter is only needed when a render happens'
            return
        }

        $scratch = Join-Path $TestDrive 'twice'
        New-Item -ItemType Directory -Path $scratch | Out-Null
        $body = $script:GtFootnoteLatex + "`n`n" + $script:GtFootnoteLatex
        $tex = Invoke-LatexRender -Directory $scratch -Name 'twice' -Body $body

        $boxes = ([regex]::Matches($tex, [regex]::Escape('\begin{minipage}{\linewidth}'))).Count
        $boxes | Should -Be 0 -Because 'both source-note blocks must lose the box, and neither twice'
        $notes = ([regex]::Matches($tex, 'A limit note\.')).Count
        $notes | Should -Be 2 -Because 'both notes must still stand'
    }
}

Describe 'The source-note block filter configuration' {
    It 'names the filter in every report that fixes the gt footnote block' {
        $configPaths = @(Get-ChildItem -LiteralPath $script:ReportsRoot -Filter '_quarto.yml' -File -Recurse)
        $configPaths.Count | Should -BeGreaterThan 0 -Because 'the reports live under reports/'

        foreach ($configPath in $configPaths) {
            $config = ConvertFrom-Yaml -ErrorAction Stop ([System.IO.File]::ReadAllText($configPath))
            if ($null -eq $config) { continue }

            if (@($config.filters) -contains '../filters/fix-gt-footnote-display-math.lua') {
                @($config.filters) | Should -Contain '../filters/split-gt-footnote-block.lua' `
                    -Because "$($configPath.Name) renders gt tables with footnotes, whose source-note block needs this filter"
            }
        }
    }
}
