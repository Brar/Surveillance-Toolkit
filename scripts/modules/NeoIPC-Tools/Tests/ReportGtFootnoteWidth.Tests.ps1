#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Gates the reports' fix for the overfull box paragraph of gt's source note.

.DESCRIPTION
    KOMA-Script's `parskip=half`, which Pandoc's template applies to the
    reports' class, keeps the last line of a paragraph at least 1 em short. gt
    writes a footnoted longtable's source note as a minipage of the full text
    width, so the box paragraph holding it overfulls by that em once per
    footnoted table. A small render exercises the repository filter that ends
    that paragraph inside a group of zero `\parfillskip` and holds gt's note
    under a plain table and the hand-written wider shapes — a narrower
    minipage, two note blocks in one, a note holding a minipage of its own,
    and a note opening before the longtable closes — untouched. A
    configuration check holds every report that lists the sibling footnote
    filter to list this one too. The render test stays local where Quarto is
    absent.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/ReportGtFootnoteWidth.Tests.ps1
#>

BeforeAll {
    Import-Module powershell-yaml -ErrorAction Stop

    $script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..' '..')).Path
    $script:ReportsRoot = Join-Path $script:RepoRoot 'reports'
    $script:FilterPath = Join-Path $script:ReportsRoot 'filters' 'fix-gt-footnote-width.lua'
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

    # A whole fenced block whose note block opens before the longtable, so the
    # box paragraph ends inside the table's own group rather than after it.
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
    # minipage stands inside a plain table float, where `\centering` centers the
    # box and no overfull arises.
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

    $script:ParfillskipMarker = '\{\\setlength\{\\parfillskip\}\{0pt\}'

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

    It 'ends gt note block paragraph at zero parfillskip' {
        if ($script:QuartoMissing) {
            Set-ItResult -Skipped -Because 'Quarto is not installed; only the render itself shows the box paragraph'
            return
        }

        $scratch = Join-Path $TestDrive 'gt'
        New-Item -ItemType Directory -Path $scratch | Out-Null
        $tex = Invoke-LatexRender -Directory $scratch -Name 'note' -Body $script:GtFootnoteLatex

        $marked = ([regex]::Matches($tex, $script:ParfillskipMarker)).Count
        $marked | Should -Be 1 -Because 'one group of zero parfillskip must open the note block, not the table above it'
        $tex | Should -Match '\\end\{minipage\}\r?\n\\par\}' `
            -Because 'the paragraph must end inside that group, which is where its parfillskip still holds'
    }

    It 'ends the paragraph in a whole-table raw block too' {
        if ($script:QuartoMissing) {
            Set-ItResult -Skipped -Because 'the filter is only needed when a render happens'
            return
        }

        $scratch = Join-Path $TestDrive 'whole'
        New-Item -ItemType Directory -Path $scratch | Out-Null
        $tex = Invoke-LatexRender -Directory $scratch -Name 'whole' -Body $script:GtWholeTableLatex

        $marked = ([regex]::Matches($tex, $script:ParfillskipMarker)).Count
        $marked | Should -Be 1 -Because 'one fenced raw block holding longtable and note must be ended at zero parfillskip as well'
        $tex | Should -Match '\\end\{minipage\}\r?\n\\par\}' `
            -Because 'the paragraph must end inside that group, which is where its parfillskip still holds'
    }

    It 'leaves a block of two note blocks as it is' {
        if ($script:QuartoMissing) {
            Set-ItResult -Skipped -Because 'the filter is only needed when a render happens'
            return
        }

        $scratch = Join-Path $TestDrive 'twonotes'
        New-Item -ItemType Directory -Path $scratch | Out-Null
        $tex = Invoke-LatexRender -Directory $scratch -Name 'twonotes' -Body $script:TwoNotesWholeTableLatex

        $marked = ([regex]::Matches($tex, $script:ParfillskipMarker)).Count
        $marked | Should -Be 0 -Because 'one gt note block never holds two full-width blocks, so this hand-written shape stays untouched rather than half-wrapped'
    }

    It 'leaves a note block that holds another as it is' {
        if ($script:QuartoMissing) {
            Set-ItResult -Skipped -Because 'the filter is only needed when a render happens'
            return
        }

        $scratch = Join-Path $TestDrive 'nested'
        New-Item -ItemType Directory -Path $scratch | Out-Null
        $tex = Invoke-LatexRender -Directory $scratch -Name 'nested' -Body $script:NestedNoteWholeTableLatex

        $marked = ([regex]::Matches($tex, $script:ParfillskipMarker)).Count
        $marked | Should -Be 0 -Because 'a note block holding a minipage of its own is hand-written LaTeX, and wrapping the inner close would strand the outer one'
    }

    It 'leaves a note that opens before the longtable as it is' {
        if ($script:QuartoMissing) {
            Set-ItResult -Skipped -Because 'the filter is only needed when a render happens'
            return
        }

        $scratch = Join-Path $TestDrive 'before'
        New-Item -ItemType Directory -Path $scratch | Out-Null
        $tex = Invoke-LatexRender -Directory $scratch -Name 'before' -Body $script:NoteBeforeTableWholeTableLatex

        $marked = ([regex]::Matches($tex, $script:ParfillskipMarker)).Count
        $marked | Should -Be 0 -Because 'the box paragraph only overfulls after the longtable closes, so a note that opens before it must stay untouched'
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

        $marked = ([regex]::Matches($tex, $script:ParfillskipMarker)).Count
        $marked | Should -Be 0 -Because 'hand-written LaTeX, which a narrower minipage marks, must stay untouched'
    }

    It 'leaves a note under a plain table as it is' {
        if ($script:QuartoMissing) {
            Set-ItResult -Skipped -Because 'the filter is only needed when a render happens'
            return
        }

        $scratch = Join-Path $TestDrive 'tabular'
        New-Item -ItemType Directory -Path $scratch | Out-Null
        $tex = Invoke-LatexRender -Directory $scratch -Name 'tabular' -Body $script:GtTabularNoteLatex

        $marked = ([regex]::Matches($tex, $script:ParfillskipMarker)).Count
        $marked | Should -Be 0 -Because 'a note under a plain table is centered and overfulls nothing; the repair belongs to the longtable form alone'
    }

    It 'ends one paragraph per footnoted table' {
        if ($script:QuartoMissing) {
            Set-ItResult -Skipped -Because 'the filter is only needed when a render happens'
            return
        }

        $scratch = Join-Path $TestDrive 'twice'
        New-Item -ItemType Directory -Path $scratch | Out-Null
        $body = $script:GtFootnoteLatex + "`n`n" + $script:GtFootnoteLatex
        $tex = Invoke-LatexRender -Directory $scratch -Name 'twice' -Body $body

        $marked = ([regex]::Matches($tex, $script:ParfillskipMarker)).Count
        $marked | Should -Be 2 -Because 'both source-note blocks must be ended at zero parfillskip and neither twice'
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
                @($config.filters) | Should -Contain '../filters/fix-gt-footnote-width.lua' `
                    -Because "$($configPath.Name) renders gt tables with footnotes, whose source-note block needs this filter"
            }
        }
    }
}
