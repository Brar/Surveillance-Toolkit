#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Gates that a table of a report's PDF stands on one page where it fits on one.

.DESCRIPTION
    LaTeX's longtable divides a table wherever a page ends. A piece of LaTeX that a filter puts into the
    preamble begins a new page before a table that fits on a page and not on the rest of the current one.
    LuaLaTeX sets the same tables with and without it here, each row writing its page to the log as the page
    goes out: tables that fit, among them one with wrapped lines, one with a foot, and one on a landscape
    page, stand on one page; tables far longer than a page keep every row, on the pages they had before. A
    small render holds the filter to its task, and a configuration check every report that repairs gt's
    footnotes to list it. The compiled tests skip where LuaLaTeX is absent, the render where Quarto is.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/ReportTablesWhole.Tests.ps1
#>

BeforeAll {
    Import-Module powershell-yaml -ErrorAction Stop

    $script:ReportsRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..' '..' 'reports')).Path
    $script:Piece = Join-Path $script:ReportsRoot 'filters' 'keep-tables-whole.tex'

    # A longtable as gt writes it, each row of which writes its page to the log.
    function script:Get-TableSource {
        param([string]$Name, [int]$Rows, [int]$Lines = 1, [switch]$Foot)

        $cell = @('line') * $Lines -join '\newline '
        @(
            '\begin{longtable}{>{\raggedright}m{0.3\linewidth}m{0.3\linewidth}}'
            "\caption{$Name}\tabularnewline\toprule A & B \\ \midrule\endhead"
            if ($Foot) { '\midrule foot & foot \\ \endfoot' }
            foreach ($row in 1..$Rows) { "\marked{$Name}{$row}r$row & $cell \\" }
            '\bottomrule'
            '\end{longtable}'
            'Notes.\par'
        )
    }

    # The tables, each beneath a text two thirds down a page of its own.
    $script:Tables = @(
        @{ Name = 'fits'; Rows = 30 }
        @{ Name = 'wraps'; Rows = 12; Lines = 3 }
        @{ Name = 'foot'; Rows = 30; Foot = $true }
        @{ Name = 'short'; Rows = 5 }
        @{ Name = 'long'; Rows = 150 }
        @{ Name = 'chunks'; Rows = 450 }
    )
    # The same table once more for each height of the text above it, in steps finer than the depth of a line
    # with descenders, from where the page has room for the table to where it has none.
    $script:Edge = 0..59 | ForEach-Object { [pscustomobject]@{ Name = "edge$_"; Height = 455 + $_ / 2 } }

    # The page of every row, by table, in the order in which the pages went out, and what the log complains of.
    function script:Get-RowPage {
        param([switch]$WithPiece)

        $source = @(
            '\documentclass[10pt]{scrartcl}'
            '\usepackage[margin=30mm,heightrounded,a4paper]{geometry}'
            '\usepackage{longtable,booktabs,array,calc,caption,pdflscape}'
            if ($WithPiece) { "\input{$($script:Piece -replace '\\', '/')}" }
            '\newcommand\marked[2]{\write-1{MARK #1 #2 PAGE \thepage.}}'
            '\begin{document}'
            foreach ($table in $script:Tables) {
                "\clearpage\vspace*{160mm}\noindent\marked{$($table.Name)}{0}Text.\par"
                Get-TableSource @table
            }
            '\begin{landscape}\vspace*{80mm}\noindent\marked{landscape}{0}Text.\par'
            Get-TableSource -Name landscape -Rows 15
            '\end{landscape}'
            '\clearpage\vspace*{140mm}\section{Heading\marked{heading}{0}}'
            Get-TableSource -Name heading -Rows 30
            foreach ($step in $script:Edge) {
                $height = $step.Height.ToString([cultureinfo]::InvariantCulture)
                "\clearpage\vspace*{${height}pt}\noindent\marked{$($step.Name)}{0}Text, by which a page goes deeper.\par"
                Get-TableSource -Name $step.Name -Rows 10
            }
            '\end{document}'
        ) -join "`n"
        $name = $WithPiece ? 'with' : 'without'
        [System.IO.File]::WriteAllText((Join-Path $TestDrive "$name.tex"), $source)
        Push-Location $TestDrive
        try {
            # The second run has the widths that the first one wrote down.
            foreach ($run in 1, 2) { $said = & lualatex -interaction=nonstopmode "$name.tex" 2>&1 | Out-String }
            $LASTEXITCODE | Should -Be 0 -Because $said
        } finally {
            Pop-Location
        }
        $log = [System.IO.File]::ReadAllText((Join-Path $TestDrive "$name.log"))
        $pages = @{}
        foreach ($mark in [regex]::Matches($log, 'MARK (\w+) (\d+) PAGE (\d+)\.')) {
            $table = $mark.Groups[1].Value
            if (-not $pages.ContainsKey($table)) { $pages[$table] = [System.Collections.Generic.List[object]]::new() }
            $pages[$table].Add([pscustomobject]@{ Row = [int]$mark.Groups[2].Value; Page = [int]$mark.Groups[3].Value })
        }
        [pscustomobject]@{ Pages = $pages; Complaints = @([regex]::Matches($log, '(?m)^Overfull \\vbox.*$').Value) }
    }

    $script:HasLatex = [bool](Get-Command lualatex -ErrorAction SilentlyContinue)
    if ($script:HasLatex) {
        $script:Without = Get-RowPage
        $script:With = Get-RowPage -WithPiece
    }
}

Describe 'A table in LaTeX' {
    BeforeEach {
        if (-not $script:HasLatex) { Set-ItResult -Skipped -Because 'LuaLaTeX is not installed' }
    }

    It 'stands on the page after its text where it fits on a page and not on the rest of one: <_>' -ForEach 'fits', 'wraps', 'foot', 'landscape' {
        $text, $rows = $script:Without.Pages[$_].Where({ $_.Row -eq 0 }, 'Split')
        @($rows.Page | Select-Object -Unique).Count | Should -Be 2 -Because 'the piece has nothing to do otherwise'
        $rows[0].Page | Should -Be $text[0].Page

        $text, $rows = $script:With.Pages[$_].Where({ $_.Row -eq 0 }, 'Split')
        $rows.Page | Select-Object -Unique | Should -Be ($text[0].Page + 1)
    }

    It 'is not divided where the page is short of room by less than the depth of a line' {
        $beneath = foreach ($step in $script:Edge) {
            $text, $rows = $script:With.Pages[$step.Name].Where({ $_.Row -eq 0 }, 'Split')
            $pages = @($rows.Page | Select-Object -Unique)
            $pages | Should -HaveCount 1 -Because "the text above the table is $($step.Height) pt high"
            $pages[0] -eq $text[0].Page
        }
        $beneath | Select-Object -Unique | Should -Be $true, $false -Because 'the steps go over the edge'
    }

    It 'stays beneath its text where the page has room for it' {
        $script:With.Pages.short.Page | Select-Object -Unique | Should -HaveCount 1
    }

    It 'keeps every row, once and in order: <Name>' -ForEach @(
        @{ Name = 'fits'; Rows = 30 }, @{ Name = 'wraps'; Rows = 12 }, @{ Name = 'foot'; Rows = 30 }
        @{ Name = 'landscape'; Rows = 15 }, @{ Name = 'long'; Rows = 150 }, @{ Name = 'chunks'; Rows = 450 }
    ) {
        $script:With.Pages[$Name].Row | Should -Be (0..$Rows)
    }

    It 'divides as before where it is longer than a page: <_>' -ForEach 'long', 'chunks' {
        $before, $after = foreach ($run in $script:Without, $script:With) {
            $first = $run.Pages[$_][0].Page
            , @($run.Pages[$_].Page.ForEach({ $_ - $first }))
        }
        $after[-1] | Should -BeGreaterOrEqual 2
        $after | Should -Be $before
    }

    It 'does not leave a heading behind that stands directly above it' {
        $script:With.Pages.heading[1].Page | Should -Be $script:With.Pages.heading[0].Page
    }

    It 'runs over no page' {
        $script:With.Complaints | Should -BeNullOrEmpty
    }
}

Describe 'The filter that keeps tables whole' {
    It 'puts the piece into the preamble of a PDF' {
        if (-not (Get-Command quarto -ErrorAction SilentlyContinue)) {
            Set-ItResult -Skipped -Because 'Quarto is not installed; only a render runs the filter'
            return
        }
        $filter = (Join-Path $script:ReportsRoot 'filters' 'keep-tables-whole.lua') -replace '\\', '/'
        $path = Join-Path $TestDrive 'small.md'
        [System.IO.File]::WriteAllText($path, "---`ntitle: Small`nfilters:`n  - `"$filter`"`n---`n`nText.`n")
        $said = & quarto render $path --to latex 2>&1 | Out-String
        $LASTEXITCODE | Should -Be 0 -Because $said
        $tex = [System.IO.File]::ReadAllText((Join-Path $TestDrive 'small.tex'))
        $preamble = $tex.Substring(0, $tex.IndexOf('\begin{document}'))
        $preamble | Should -Match ([regex]::Escape('\def\LT@start{\neoipc@keep@table@whole'))
    }

    It 'is named by every report that repairs gt''s footnotes' {
        $repairing = foreach ($file in Get-ChildItem -LiteralPath $script:ReportsRoot -Filter '_quarto.yml' -File -Recurse) {
            $filters = @((ConvertFrom-Yaml ([System.IO.File]::ReadAllText($file.FullName))).filters)
            if ($filters -contains '../filters/split-gt-footnote-block.lua') { @{ Report = $file.Directory.Name; Filters = $filters } }
        }
        $repairing.Report | Should -Be 'Partner-Report', 'Reference-Report'
        foreach ($one in $repairing) {
            $one.Filters | Should -Contain '../filters/keep-tables-whole.lua' -Because $one.Report
        }
    }
}
